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
    kind TEXT NOT NULL CHECK (kind IN ('album', 'audiobook')),
    source TEXT NOT NULL DEFAULT 'local',  -- 'local'; later 'spotify'
    uri TEXT,                              -- source-specific, e.g. a Spotify URI
    sort INTEGER NOT NULL DEFAULT 0,
    has_cover INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS tracks (
    item_id TEXT NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    idx INTEGER NOT NULL,
    file TEXT NOT NULL,                    -- path relative to MPD's music_directory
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
    "volume_cap": "70",
    "screen_sleep_s": "120",  # 0: never
}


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


class Store:
    def __init__(self, path: Path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.db = sqlite3.connect(path, isolation_level=None)
        self.db.execute("PRAGMA foreign_keys = ON")
        self.db.execute("PRAGMA synchronous = FULL")
        self.db.executescript(SCHEMA)

    def close(self):
        self.db.close()

    # Library

    def replace_local_items(self, items: list[tuple[Item, list[Track]]]):
        """Swap in a fresh scan of local items; other sources stay."""
        with self.db:
            self.db.execute("BEGIN")
            keep = [i.id for i, _ in items]
            self.db.execute(
                f"DELETE FROM items WHERE source = 'local' AND id NOT IN ({','.join('?' * len(keep))})",
                keep,
            )
            for sort, (item, tracks) in enumerate(items):
                self.db.execute(
                    """INSERT INTO items (id, title, kind, source, sort, has_cover)
                       VALUES (?, ?, ?, 'local', ?, ?)
                       ON CONFLICT (id) DO UPDATE SET title = excluded.title,
                         kind = excluded.kind, sort = excluded.sort, has_cover = excluded.has_cover""",
                    (item.id, item.title, item.kind, sort, int(item.has_cover)),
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
            """SELECT i.id, i.title, i.kind, i.source, COUNT(t.idx), i.has_cover
               FROM items i LEFT JOIN tracks t ON t.item_id = i.id
               GROUP BY i.id ORDER BY i.sort, i.title"""
        )
        return [Item(r[0], r[1], r[2], r[3], r[4], bool(r[5])) for r in rows]

    def item(self, item_id: str) -> Item | None:
        return next((i for i in self.items() if i.id == item_id), None)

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
