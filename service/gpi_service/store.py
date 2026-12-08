"""SQLite store: library index, resume positions, settings.

SQLite's journal makes each commit atomic, so a power cut leaves either the
old or the new state. `synchronous=FULL` makes a commit durable before it
returns.
"""

import sqlite3
import time
from dataclasses import dataclass
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS items (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('album', 'audiobook', 'playlist')),
    source TEXT NOT NULL DEFAULT 'local',  -- 'local' | 'spotify' (SOURCES)
    uri TEXT,                              -- spotify: the album's or playlist's URI
    sort INTEGER NOT NULL DEFAULT 0,
    has_cover INTEGER NOT NULL DEFAULT 0,
    series TEXT                            -- groups items of one kind ("Cleo"), or NULL
);
CREATE TABLE IF NOT EXISTS tracks (
    item_id TEXT NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    idx INTEGER NOT NULL,
    file TEXT NOT NULL,                    -- path relative to MPD's music_directory;
                                           -- spotify: the track's URI
    title TEXT NOT NULL,
    duration REAL NOT NULL DEFAULT 0,
    PRIMARY KEY (item_id, idx)
);
CREATE TABLE IF NOT EXISTS resume (
    item_id TEXT PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
    track INTEGER NOT NULL,
    position REAL NOT NULL,
    updated_at REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
"""

DEFAULTS = {
    "volume_cap": "70",  # the loudest through the speaker
    "volume_cap_headphones": "50",  # and through headphones on the jack
    "volume_output": "speaker",  # which of the two applies; VOLUME_OUTPUTS
    "volume_cap_bluetooth": "50",  # while Bluetooth headphones or a speaker play
    "screen_sleep_s": "120",  # 0: never
    "upload_token": "",  # set on first use (upload.py)
    "upload_code": "",
    "theme": "pocket",  # the UI's look; THEMES in api.py
    "language": "en",  # the UI's and the upload page's; LANGUAGES below
    "timezone": "",  # the clock's IANA zone; "": the system's (timezone.py)
    "setup_done": "",  # "1": the first-start setup was finished; "0": begun (api.py)
    "parent_pin": "",  # salted hash; "": none yet (parent_pin.py)
    "parent_pin_fails": "0",  # wrong PINs in a row
    "wifi_enabled": "1",  # "0": Wi-Fi off (wifi.py)
    "bluetooth_enabled": "0",  # "1": Bluetooth on (bluetooth.py)
    "bluetooth_last": "",  # BlueZ's path of the device connected last, tried again at start
    "power_on_boot": "",  # the boot whose start sound has played (power_sounds.py)
    "learn_progress": "",  # the learning games' progress, JSON kept as is; "": none yet
    # The listening timer (listen_timer.py).
    "timer": "",  # "<boot id> <monotonic deadline> <mode>" while one runs
    "timer_locked": "",  # "1": locked until the parent PIN
    "timer_minutes": "20",  # the length picked last
    "timer_mode": "alarm",  # and its mode; MODES in listen_timer.py
}

LANGUAGES = ("en", "sv", "de")  # English, Swedish, German
SOURCES = ("local", "spotify")  # local: files played by MPD; spotify: see spotify.py


# The case switches between its speaker and the headphone jack by itself and
# tells nobody, so a parent says which one is in use (Parent mode → Max
# volume). Bluetooth applies by itself while the sound goes there
# (Store.audio_route). Setting key of each one's cap:
VOLUME_OUTPUTS = {
    "speaker": "volume_cap",
    "headphones": "volume_cap_headphones",
    "bluetooth": "volume_cap_bluetooth",
}
CASE_OUTPUTS = ("speaker", "headphones")  # what a parent picks between


def volume_output(store: "Store") -> str:
    """The output whose cap applies now."""
    if store.audio_route == "bluetooth":
        return "bluetooth"
    output = store.setting("volume_output")
    return output if output in CASE_OUTPUTS else "speaker"


def volume_cap(store: "Store", output: str | None = None) -> int:
    """The loudest the players go, 0 to 100, through [output] (default: the
    one in use); its default when unreadable."""
    key = VOLUME_OUTPUTS[output or volume_output(store)]
    try:
        return min(100, max(0, int(float(store.setting(key)))))
    except (ValueError, OverflowError):
        return int(DEFAULTS[key])


def current_language(store: "Store") -> str:
    """The language setting, English when unknown."""
    language = store.setting("language")
    return language if language in LANGUAGES else LANGUAGES[0]


@dataclass(frozen=True)
class Track:
    file: str
    title: str
    duration: float


@dataclass(frozen=True)
class Item:
    id: str
    title: str
    kind: str
    source: str
    track_count: int
    has_cover: bool
    series: str | None = None
    uri: str | None = None


class Store:
    # Where the sound goes now: "speaker" (the case's speaker or jack) or
    # "bluetooth". Not saved: set by audio.py while the service runs.
    audio_route = "speaker"

    def __init__(self, path: Path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.db = sqlite3.connect(path, isolation_level=None)
        self.db.execute("PRAGMA foreign_keys = ON")
        self.db.execute("PRAGMA synchronous = FULL")
        self._migrate()
        self.db.executescript(SCHEMA)

    def _migrate(self):
        """Bring older databases up to SCHEMA. The items table is only an
        index of the folders (rebuilt by every scan), but resume points
        refer to it, so it's migrated, not dropped."""
        row = self.db.execute("SELECT sql FROM sqlite_master WHERE name = 'items'").fetchone()
        if row is None:
            return
        columns = [r[1] for r in self.db.execute("PRAGMA table_info(items)")]
        if "series" not in columns:
            self.db.execute("ALTER TABLE items ADD COLUMN series TEXT")
            columns.append("series")
        if "'playlist'" not in row[0]:
            # Older CHECK allowed only album and audiobook. SQLite can't
            # change a CHECK: copy the table. The new one is renamed, not the
            # old one: renaming would also repoint the other tables' foreign
            # keys.
            cols = ", ".join(columns)
            self.db.execute("PRAGMA foreign_keys = OFF")
            with self.db:
                self.db.execute("BEGIN")
                self.db.execute(SCHEMA.split(";")[0].replace("IF NOT EXISTS items", "items_new"))
                self.db.execute(f"INSERT INTO items_new ({cols}) SELECT {cols} FROM items")
                self.db.execute("DROP TABLE items")
                self.db.execute("ALTER TABLE items_new RENAME TO items")
            self.db.execute("PRAGMA foreign_keys = ON")

    def close(self):
        self.db.close()

    # Library

    def replace_items(self, items: list[tuple[Item, list[Track]]]):
        """Swap in a fresh scan of the library folders."""
        with self.db:
            self.db.execute("BEGIN")
            keep = [i.id for i, _ in items]
            self.db.execute(
                f"DELETE FROM items WHERE id NOT IN ({','.join('?' * len(keep))})",
                keep,
            )
            for sort, (item, tracks) in enumerate(items):
                self.db.execute(
                    """INSERT INTO items (id, title, kind, source, uri, sort, has_cover, series)
                       VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                       ON CONFLICT (id) DO UPDATE SET title = excluded.title,
                         kind = excluded.kind, source = excluded.source, uri = excluded.uri,
                         sort = excluded.sort, has_cover = excluded.has_cover,
                         series = excluded.series""",
                    (item.id, item.title, item.kind, item.source, item.uri, sort, int(item.has_cover), item.series),
                )
                self.db.execute("DELETE FROM tracks WHERE item_id = ?", (item.id,))
                self.db.executemany(
                    "INSERT INTO tracks (item_id, idx, file, title, duration) VALUES (?, ?, ?, ?, ?)",
                    [(item.id, n, t.file, t.title, t.duration) for n, t in enumerate(tracks)],
                )
                # Drop a resume point that no longer fits the item.
                self.db.execute(
                    "DELETE FROM resume WHERE item_id = ? AND track >= ?", (item.id, len(tracks))
                )

    def items(self) -> list[Item]:
        rows = self.db.execute(
            """SELECT i.id, i.title, i.kind, i.source, COUNT(t.idx), i.has_cover, i.series, i.uri
               FROM items i LEFT JOIN tracks t ON t.item_id = i.id
               GROUP BY i.id ORDER BY i.sort, i.title"""
        )
        return [Item(r[0], r[1], r[2], r[3], r[4], bool(r[5]), r[6], r[7]) for r in rows]

    def item(self, item_id: str) -> Item | None:
        return next((i for i in self.items() if i.id == item_id), None)

    def item_by_uri(self, uri: str) -> Item | None:
        return next((i for i in self.items() if i.uri == uri), None)

    def tracks(self, item_id: str) -> list[Track]:
        rows = self.db.execute(
            "SELECT file, title, duration FROM tracks WHERE item_id = ? ORDER BY idx", (item_id,)
        )
        return [Track(*r) for r in rows]

    # Resume

    def resume(self, item_id: str) -> tuple[int, float]:
        row = self.db.execute(
            "SELECT track, position FROM resume WHERE item_id = ?", (item_id,)
        ).fetchone()
        return (row[0], row[1]) if row else (0, 0.0)

    def resume_row(self, item_id: str) -> tuple[int, float, float] | None:
        """(track, position, updated_at), to move a resume point as is."""
        return self.db.execute(
            "SELECT track, position, updated_at FROM resume WHERE item_id = ?", (item_id,)
        ).fetchone()

    def put_resume(self, item_id: str, row: tuple[int, float, float] | None):
        """Set (or with None, drop) a resume point without touching when
        the item last played. The item must be in the index."""
        if row is None:
            self.db.execute("DELETE FROM resume WHERE item_id = ?", (item_id,))
            return
        self.db.execute(
            """INSERT INTO resume (item_id, track, position, updated_at) VALUES (?, ?, ?, ?)
               ON CONFLICT (item_id) DO UPDATE SET track = excluded.track,
                 position = excluded.position, updated_at = excluded.updated_at""",
            (item_id, *row),
        )

    def played_at(self) -> dict[str, float]:
        """When each item last played (paused, or saved its position)."""
        return dict(self.db.execute("SELECT item_id, updated_at FROM resume"))

    def last_played(self) -> str | None:
        row = self.db.execute(
            "SELECT r.item_id FROM resume r JOIN items i ON i.id = r.item_id "
            "ORDER BY r.updated_at DESC LIMIT 1"
        ).fetchone()
        return row[0] if row else None

    def save_resume(self, item_id: str, track: int, position: float):
        self.db.execute(
            """INSERT INTO resume (item_id, track, position, updated_at) VALUES (?, ?, ?, ?)
               ON CONFLICT (item_id) DO UPDATE SET track = excluded.track,
                 position = excluded.position, updated_at = excluded.updated_at""",
            (item_id, track, position, time.time()),
        )

    # Settings

    def setting(self, key: str) -> str:
        row = self.db.execute("SELECT value FROM settings WHERE key = ?", (key,)).fetchone()
        return row[0] if row else DEFAULTS[key]

    def set_setting(self, key: str, value: str):
        self.db.execute(
            "INSERT INTO settings (key, value) VALUES (?, ?) "
            "ON CONFLICT (key) DO UPDATE SET value = excluded.value",
            (key, value),
        )
