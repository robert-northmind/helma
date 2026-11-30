import asyncio

import pytest

from gpi_service import power_sounds
from gpi_service.power_sounds import PowerSounds
from gpi_service.store import Store


class FakeSpeech:
    def __init__(self):
        self.said = []

    async def say(self, clips, language):
        self.said.append((clips, language))


@pytest.fixture
def env(tmp_path):
    store = Store(tmp_path / "gpi.db")
    speech = FakeSpeech()
    card = tmp_path / "Headphones"
    card.touch()

    def sounds(boot="b1", off=False):
        async def switched_off():
            return off

        return PowerSounds(store, speech, switched_off, boot, card)

    yield sounds, speech, store, card
    store.close()


async def test_start_sound_once_for_each_boot(env):
    sounds, speech, store, _ = env
    store.set_setting("language", "sv")
    await sounds().on()
    await sounds().on()  # a deploy or a crash
    assert speech.said == [(["power_on"], "sv")]
    await sounds(boot="b2").on()
    assert len(speech.said) == 2
    await sounds(boot="").on()  # the Mac
    await sounds(boot="b3", off=True).on()  # switched off again already
    assert len(speech.said) == 2


async def test_start_sound_waits_for_the_card(env, monkeypatch):
    sounds, speech, _, card = env
    card.unlink()
    task = asyncio.create_task(sounds().on())
    await asyncio.sleep(0.05)
    assert speech.said == []
    card.touch()
    await asyncio.wait_for(task, 5)
    assert len(speech.said) == 1
    card.unlink()
    monkeypatch.setattr(power_sounds, "CARD_TIMEOUT", 0.01)
    await sounds(boot="b2").on()  # no card: gives up
    assert len(speech.said) == 1


async def test_off_sound_only_when_switched_off(env):
    sounds, speech, _, _ = env
    await sounds(off=False).off()  # a deploy, restart or reboot
    assert speech.said == []
    await sounds(off=True).off()
    assert speech.said == [(["power_off"], "en")]


async def test_off_sound_never_holds_up_the_shutdown(env, monkeypatch):
    sounds, speech, _, _ = env
    monkeypatch.setattr(power_sounds, "OFF_TIMEOUT", 0.05)

    async def stuck(clips, language):
        await asyncio.sleep(30)

    speech.say = stuck
    await asyncio.wait_for(sounds(off=True).off(), 2)

    async def broken(clips, language):
        raise RuntimeError

    speech.say = broken
    await sounds(off=True).off()
