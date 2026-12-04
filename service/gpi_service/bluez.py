"""BlueZ over the system bus (dbus-fast), as little of it as bluetooth.py
needs: its objects, their changes, setting a property, calling a method,
and an agent for pairing.

Kept thin so that bluetooth.py can be tested with a fake (tests/
test_bluetooth.py). dbus-fast is imported only here and only on the device
(Debian's python3-dbus-fast), so the service still runs without it.

Object paths of devices hold their address (/org/bluez/hci0/dev_AA_BB_...),
and errors from BlueZ can too: nothing here logs a path or an error text.
"""

import asyncio
import logging
from typing import Any, Protocol

log = logging.getLogger(__name__)
# Its messages can hold object paths, and with them device addresses.
logging.getLogger("dbus_fast").setLevel(logging.WARNING)

SERVICE = "org.bluez"
AGENT_PATH = "/gpi/agent"
OBJECT_MANAGER = "org.freedesktop.DBus.ObjectManager"
PROPERTIES = "org.freedesktop.DBus.Properties"

# D-Bus types of what bluetooth.py sets and passes.
_PROPERTY_TYPES = {"Powered": "b", "Alias": "s", "Trusted": "b", "Pairable": "b", "Discoverable": "b"}
_FILTER_TYPES = {"Transport": "s", "DuplicateData": "b", "Discoverable": "b"}
_SIGNATURES = {"ConnectProfile": "s", "RemoveDevice": "o", "SetDiscoveryFilter": "a{sv}", "RegisterAgent": "os", "RequestDefaultAgent": "o"}
# How long a call may take; BlueZ ends a pairing or connect by itself before.
CALL_TIMEOUT_S = 60


class BluezError(Exception):
    """A call failed: `name` is BlueZ's error name
    ("org.bluez.Error.AuthenticationFailed"), `text` its message
    ("br-connection-page-timeout"). Neither is logged as is: the text can
    name a device."""

    def __init__(self, name: str, text: str = ""):
        super().__init__(name)
        self.name = name
        self.text = text


class Unavailable(Exception):
    """No system bus, or no BlueZ on it."""


class Listener(Protocol):
    """What the bus tells bluetooth.py."""

    def bluez_added(self, path: str, interfaces: dict[str, dict[str, Any]]): ...
    def bluez_removed(self, path: str, interfaces: list[str]): ...
    def bluez_changed(self, path: str, interface: str, changed: dict[str, Any], invalidated: list[str]): ...
    def bluez_restarted(self, present: bool): ...
    def may_pair(self, device: str) -> bool: ...


def _plain(value):
    """dbus-fast's Variants unpacked, also inside lists and dicts."""
    from dbus_fast import Variant

    if isinstance(value, Variant):
        return _plain(value.value)
    if isinstance(value, dict):
        return {k: _plain(v) for k, v in value.items()}
    if isinstance(value, list):
        return [_plain(v) for v in value]
    return value


class SystemBus:
    """BlueZ on the system bus."""

    def __init__(self):
        self._bus = None
        self._listener: Listener | None = None
        self._owner: str | None = None  # BlueZ's unique name while it runs

    async def start(self, listener: Listener):
        """Connects and follows BlueZ (also across its restarts). Raises
        Unavailable without a system bus."""
        try:
            from dbus_fast import BusType
            from dbus_fast.aio import MessageBus
        except ImportError as err:
            raise Unavailable("no dbus-fast") from err
        self._listener = listener
        try:
            self._bus = await MessageBus(bus_type=BusType.SYSTEM).connect()
        except Exception as err:  # dbus-fast raises several kinds
            raise Unavailable(type(err).__name__) from err
        self._bus.export(AGENT_PATH, _agent(listener))
        self._bus.add_message_handler(self._on_message)
        for rule in (
            f"type='signal',sender='{SERVICE}',interface='{OBJECT_MANAGER}'",
            f"type='signal',sender='{SERVICE}',interface='{PROPERTIES}',member='PropertiesChanged'",
            f"type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0='{SERVICE}'",
        ):
            await self._call_bus("AddMatch", "s", [rule])
        self._owner = await self._name_owner()
        if self._owner is not None:
            await self._register_agent()

    @property
    def present(self) -> bool:
        return self._owner is not None

    async def objects(self) -> dict[str, dict[str, dict[str, Any]]]:
        """Everything BlueZ has: {path: {interface: {property: value}}}."""
        reply = await self._call("/", OBJECT_MANAGER, "GetManagedObjects")
        return _plain(reply[0]) if reply else {}

    async def set_property(self, path: str, interface: str, name: str, value):
        from dbus_fast import Variant

        await self._call(path, PROPERTIES, "Set", "ssv", [interface, name, Variant(_PROPERTY_TYPES[name], value)])

    async def call(self, path: str, interface: str, method: str, *args):
        from dbus_fast import Variant

        signature = _SIGNATURES.get(method, "")
        if method == "SetDiscoveryFilter":
            args = ({k: Variant(_FILTER_TYPES[k], v) for k, v in args[0].items()},)
        return await self._call(path, interface, method, signature, list(args))

    async def _call(self, path: str, interface: str, method: str, signature: str = "", body: list | None = None):
        from dbus_fast import Message, MessageType

        if self._bus is None:
            raise Unavailable("not connected")
        msg = Message(
            destination=SERVICE, path=path, interface=interface, member=method, signature=signature, body=body or []
        )
        try:
            reply = await asyncio.wait_for(self._bus.call(msg), CALL_TIMEOUT_S)
        except EOFError as err:  # the bus connection is gone
            raise Unavailable("bus closed") from err
        if reply is None:
            return []
        if reply.message_type == MessageType.ERROR:
            text = reply.body[0] if reply.body and isinstance(reply.body[0], str) else ""
            raise BluezError(reply.error_name or "", text)
        return reply.body

    async def _call_bus(self, method: str, signature: str, body: list):
        from dbus_fast import Message, MessageType

        reply = await self._bus.call(
            Message(
                destination="org.freedesktop.DBus",
                path="/org/freedesktop/DBus",
                interface="org.freedesktop.DBus",
                member=method,
                signature=signature,
                body=body,
            )
        )
        if reply is None or reply.message_type == MessageType.ERROR:
            return None
        return reply.body

    async def _name_owner(self) -> str | None:
        body = await self._call_bus("GetNameOwner", "s", [SERVICE])
        return body[0] if body else None

    async def _register_agent(self):
        """Pairing without a PIN (headphones and speakers can't show one);
        see _agent."""
        try:
            await self._call("/org/bluez", "org.bluez.AgentManager1", "RegisterAgent", "os", [AGENT_PATH, "NoInputNoOutput"])
            await self._call("/org/bluez", "org.bluez.AgentManager1", "RequestDefaultAgent", "o", [AGENT_PATH])
        except BluezError as err:
            if not err.name.endswith("AlreadyExists"):
                log.warning("bluetooth: agent not registered (%s)", err.name)

    def _on_message(self, msg):
        from dbus_fast import MessageType

        if msg.message_type != MessageType.SIGNAL or self._listener is None:
            return None
        listener = self._listener
        try:
            if msg.member == "NameOwnerChanged":
                service, _, new = msg.body
                if service != SERVICE:
                    return None
                self._owner = new or None
                if new:
                    asyncio.get_running_loop().create_task(self._restarted())
                else:
                    listener.bluez_restarted(False)
            elif msg.sender != self._owner:
                pass
            elif msg.member == "InterfacesAdded":
                path, interfaces = msg.body
                listener.bluez_added(path, _plain(interfaces))
            elif msg.member == "InterfacesRemoved":
                path, interfaces = msg.body
                listener.bluez_removed(path, list(interfaces))
            elif msg.member == "PropertiesChanged":
                interface, changed, invalidated = msg.body
                listener.bluez_changed(msg.path, interface, _plain(changed), list(invalidated))
        except Exception as err:  # a bad signal mustn't stop the bus
            # Only its type: its text can hold an object path (an address).
            log.error("bluetooth: signal %s not handled: %s", msg.member, type(err).__name__)
        return None

    async def _restarted(self):
        await self._register_agent()
        self._listener.bluez_restarted(True)


def _agent(listener: Listener):
    """BlueZ's Agent1: asked during pairing. Says yes only to the pairing
    this service started (listener.may_pair), so nothing nearby can pair
    with the GPi on its own. No string annotations module-wide: dbus-fast
    reads the D-Bus types from them."""
    from dbus_fast import DBusError
    from dbus_fast.service import ServiceInterface, method

    def check(device):
        if not listener.may_pair(device):
            raise DBusError("org.bluez.Error.Rejected", "not pairing")

    class Agent(ServiceInterface):
        def __init__(self):
            super().__init__("org.bluez.Agent1")

        @method()
        def Release(self):
            pass

        @method()
        def RequestPinCode(self, device: "o") -> "s":  # noqa: F821
            check(device)
            return "0000"  # old headsets that still ask

        @method()
        def DisplayPinCode(self, device: "o", pincode: "s"):  # noqa: F821
            check(device)

        @method()
        def RequestPasskey(self, device: "o") -> "u":  # noqa: F821
            check(device)
            return 0

        @method()
        def DisplayPasskey(self, device: "o", passkey: "u", entered: "q"):  # noqa: F821
            pass

        @method()
        def RequestConfirmation(self, device: "o", passkey: "u"):  # noqa: F821
            check(device)

        @method()
        def RequestAuthorization(self, device: "o"):  # noqa: F821
            check(device)

        @method()
        def AuthorizeService(self, device: "o", uuid: "s"):  # noqa: F821
            # Trusted devices (the paired ones) never get here.
            check(device)

        @method()
        def Cancel(self):
            pass

    return Agent()
