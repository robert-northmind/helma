import json

from gpi_service import powerlog


def _write(path, *events):
    path.write_text("".join(json.dumps({"ev": e}) + "\n" for e in events))


def test_first_boot(tmp_path):
    path, prev = powerlog.open_log(tmp_path)
    assert path.name == "0001.jsonl"
    assert prev == "none"


def test_clean_and_cut(tmp_path):
    _write(tmp_path / "0001.jsonl", "start", "sample", "stop")
    path, prev = powerlog.open_log(tmp_path)
    assert (path.name, prev) == ("0002.jsonl", "clean")

    _write(tmp_path / "0002.jsonl", "start", "sample")
    (tmp_path / "0002.jsonl").open("a").write('{"ev": "sam')  # cut mid-line
    path, prev = powerlog.open_log(tmp_path)
    assert (path.name, prev) == ("0003.jsonl", "cut")


def test_keeps_newest(tmp_path, monkeypatch):
    monkeypatch.setattr(powerlog, "KEEP", 3)
    for n in range(1, 5):
        _write(tmp_path / f"{n:04d}.jsonl", "start", "stop")
    path, _ = powerlog.open_log(tmp_path)
    assert path.name == "0005.jsonl"
    assert sorted(p.name for p in tmp_path.glob("*.jsonl")) == ["0003.jsonl", "0004.jsonl"]


def test_log_lines(tmp_path):
    log = powerlog.Log(tmp_path / "0001.jsonl")
    log.write("start", {"t": 1.0, "uv": 0})
    assert json.loads((tmp_path / "0001.jsonl").read_text()) == {"ev": "start", "t": 1.0, "uv": 0}
