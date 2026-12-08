"""The time zone of the clock in the status bar.

A card written from the image knows no time zone, and the root filesystem is
read-only, so the system's zone stays what the image has. The zone a parent
picks is a setting instead: the service works out its offset from UTC and
sends it with the status, and the UI adds it to the clock. With none picked
the UI shows the system's local time, as a device set up by hand has it.

A first guess comes from the country of the Wi-Fi in use (the regulatory
domain the access point announces), else from the language. Nothing is
looked up online.
"""

import asyncio
import logging
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from .store import Store, current_language

log = logging.getLogger(__name__)

# What the picker lists: cities enough to find one's own time anywhere. Any
# IANA zone can be stored; a guess that isn't here is listed as well.
ZONES = (
    "Pacific/Honolulu",
    "America/Anchorage",
    "America/Los_Angeles",
    "America/Vancouver",
    "America/Denver",
    "America/Phoenix",
    "America/Chicago",
    "America/Mexico_City",
    "America/New_York",
    "America/Toronto",
    "America/Bogota",
    "America/Halifax",
    "America/St_Johns",
    "America/Sao_Paulo",
    "America/Argentina/Buenos_Aires",
    "Atlantic/Reykjavik",
    "Europe/London",
    "Europe/Dublin",
    "Europe/Lisbon",
    "Europe/Amsterdam",
    "Europe/Berlin",
    "Europe/Copenhagen",
    "Europe/Madrid",
    "Europe/Oslo",
    "Europe/Paris",
    "Europe/Rome",
    "Europe/Stockholm",
    "Europe/Vienna",
    "Europe/Warsaw",
    "Europe/Zurich",
    "Africa/Lagos",
    "Europe/Athens",
    "Europe/Helsinki",
    "Europe/Kyiv",
    "Africa/Cairo",
    "Africa/Johannesburg",
    "Europe/Istanbul",
    "Africa/Nairobi",
    "Asia/Dubai",
    "Asia/Karachi",
    "Asia/Kolkata",
    "Asia/Dhaka",
    "Asia/Bangkok",
    "Asia/Shanghai",
    "Asia/Hong_Kong",
    "Asia/Singapore",
    "Australia/Perth",
    "Asia/Seoul",
    "Asia/Tokyo",
    "Australia/Adelaide",
    "Australia/Sydney",
    "Pacific/Auckland",
)

_BY_LANGUAGE = {"en": "Europe/London", "sv": "Europe/Stockholm", "de": "Europe/Berlin"}
# One country a row, its main zone first. (zone1970.tab shares rows between
# countries: Germany is first met under Zurich, for an exclave.)
_COUNTRIES = Path("/usr/share/zoneinfo/zone.tab")
_IW = ("/usr/sbin/iw", "iw")


def valid(zone: object) -> bool:
    """Whether [zone] names a time zone this system knows."""
    if not isinstance(zone, str) or not zone or zone.startswith(("/", ".")):
        return False
    try:
        ZoneInfo(zone)
    except (KeyError, ValueError, OSError):
        return False
    return True


def stored(store: Store) -> str | None:
    """The zone picked, or None while none is (or it's gone from tzdata)."""
    zone = store.setting("timezone")
    return zone if valid(zone) else None


def offset_minutes(zone: str, now: datetime | None = None) -> int:
    """How far [zone] is ahead of UTC now, daylight saving included."""
    at = now.astimezone(ZoneInfo(zone)) if now else datetime.now(ZoneInfo(zone))
    return round(at.utcoffset().total_seconds() / 60)


def city(zone: str) -> str:
    """"Europe/Berlin" → "Berlin", "America/St_Johns" → "St Johns"."""
    return zone.rpartition("/")[2].replace("_", " ")


def zone_of_country(code: str, table: Path = _COUNTRIES) -> str | None:
    """The first zone tzdata lists for a country ("DE" → Europe/Berlin)."""
    try:
        lines = table.read_text().splitlines()
    except OSError:
        return None
    for line in lines:
        fields = line.split("\t")
        if not line.startswith("#") and len(fields) >= 3 and fields[0] == code:
            return fields[2] if valid(fields[2]) else None
    return None


async def wifi_country() -> str | None:
    """The country the Wi-Fi in use announces ("DE"), None when unknown."""
    for iw in _IW:
        try:
            proc = await asyncio.create_subprocess_exec(
                iw, "reg", "get", stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL
            )
            out, _ = await proc.communicate()
        except OSError:
            continue
        for line in out.decode(errors="replace").splitlines():
            # "country DE: DFS-ETSI"; "country 00:" is no country.
            word = line.strip().removeprefix("country ").partition(":")[0]
            if line.strip().startswith("country ") and len(word) == 2 and word.isalpha():
                return word.upper()
        return None
    return None


async def guess(store: Store, country=wifi_country) -> str:
    """The zone to offer first."""
    code = await country()
    return (code and zone_of_country(code)) or _BY_LANGUAGE[current_language(store)]


def choices(first: str | None = None, now: datetime | None = None) -> list[dict]:
    """The picker's zones, west to east, each with its offset now."""
    zones = set(ZONES) | ({first} if first else set())
    rows = [{"id": z, "city": city(z), "offset": offset_minutes(z, now)} for z in zones if valid(z)]
    return sorted(rows, key=lambda r: (r["offset"], r["city"]))
