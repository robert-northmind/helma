from datetime import UTC, datetime

from gpi_service import timezone
from gpi_service.store import Store


def test_offset_follows_daylight_saving():
    assert timezone.offset_minutes("Europe/Berlin", datetime(2026, 1, 15, 12, tzinfo=UTC)) == 60
    assert timezone.offset_minutes("Europe/Berlin", datetime(2026, 7, 15, 12, tzinfo=UTC)) == 120
    assert timezone.offset_minutes("Asia/Kolkata", datetime(2026, 7, 15, 12, tzinfo=UTC)) == 330


def test_city():
    assert timezone.city("Europe/Berlin") == "Berlin"
    assert timezone.city("America/Argentina/Buenos_Aires") == "Buenos Aires"


def test_zone_of_country(tmp_path):
    table = tmp_path / "zone.tab"
    table.write_text(
        "# code\tcoordinates\tTZ\tcomments\n"
        "DE\t+5230+01322\tEurope/Berlin\tmost of Germany\n"
        "DE\t+4742+00841\tEurope/Busingen\tBusingen\n"
        "US\t+404251-0740023\tAmerica/New_York\tEastern\n"
    )
    assert timezone.zone_of_country("DE", table) == "Europe/Berlin"
    assert timezone.zone_of_country("US", table) == "America/New_York"
    assert timezone.zone_of_country("XX", table) is None
    assert timezone.zone_of_country("DE", tmp_path / "missing") is None


def test_the_systems_table_puts_germany_in_berlin():
    if timezone._COUNTRIES.exists():
        assert timezone.zone_of_country("DE") == "Europe/Berlin"
        assert timezone.zone_of_country("SE") == "Europe/Stockholm"


async def test_guess_falls_back_to_the_language(tmp_path):
    store = Store(tmp_path / "gpi.db")

    async def nowhere():
        return None

    assert await timezone.guess(store, nowhere) == "Europe/London"
    store.set_setting("language", "sv")
    assert await timezone.guess(store, nowhere) == "Europe/Stockholm"
    store.close()


def test_choices_list_a_guess_from_outside_the_list():
    rows = timezone.choices("Asia/Kathmandu", datetime(2026, 1, 15, 12, tzinfo=UTC))
    assert {"id": "Asia/Kathmandu", "city": "Kathmandu", "offset": 345} in rows
    assert all(timezone.valid(r["id"]) for r in rows)
