#!/usr/bin/env python3
"""The only writer to data/log/. Everything else goes through here.

Guarantees, in order of importance:
  * Append-only. A record is never rewritten or deleted by this script.
  * Idempotent. Committing the same id twice writes one line. The pipeline can be
    re-run after a crash without corrupting the log.
  * Atomic. An exclusive lock plus a single write() of one line means concurrent
    callers cannot interleave a half-written record.
  * Validated. A record missing required fields is refused, loudly, before it lands.

Usage:
    python3 hub/scripts/append_log.py diet     record.json
    python3 hub/scripts/append_log.py training record.json
    python3 hub/scripts/append_log.py body     -            # record on stdin
"""
from __future__ import annotations

import fcntl
import json
import sys
from datetime import datetime, date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from paths import DOMAINS, LOG, MACROS, sum_items  # noqa: E402

# (id field, timestamp field, other required fields)
SPEC = {
    "diet": ("meal_id", "confirmed_at", ("items", "totals", "meal_slot")),
    "training": ("session_id", "date", ("type", "duration_min")),
    "body": ("entry_id", "date", ("weight_kg",)),
}
TRAINING_TYPES = {"gym", "run", "football"}


def month_file(domain: str, stamp: str) -> Path:
    """Route a record to data/log/<domain>/YYYY-MM.jsonl by its own timestamp."""
    try:
        when = datetime.fromisoformat(stamp)
    except ValueError:
        raise SystemExit(f"unparseable timestamp: {stamp!r} (want ISO 8601)")
    return LOG / domain / f"{when:%Y-%m}.jsonl"


def validate(domain: str, record: dict) -> None:
    id_field, ts_field, required = SPEC[domain]
    for field in (id_field, ts_field, *required):
        if record.get(field) in (None, "", [], {}):
            raise SystemExit(f"record is missing required field {field!r}")

    if domain == "diet":
        for i, item in enumerate(record["items"]):
            if item.get("source") not in ("library", "label", "estimate"):
                raise SystemExit(f"item {i} ({item.get('name')}): invalid source "
                                 f"{item.get('source')!r}")
            missing = [m for m in MACROS if m not in item]
            if missing:
                raise SystemExit(f"item {i} ({item.get('name')}): missing {missing}")
        # Totals must equal the items. A mismatch means something rescaled grams and
        # forgot to re-sum, which would silently corrupt every daily figure downstream.
        expected = sum_items(record["items"])
        for macro in MACROS:
            got, want = float(record["totals"].get(macro, 0)), float(expected[macro])
            if abs(got - want) > max(1.0, want * 0.01):
                raise SystemExit(
                    f"totals.{macro} is {got} but items sum to {want} — recompute totals"
                )
    elif domain == "training":
        if record["type"] not in TRAINING_TYPES:
            raise SystemExit(f"training type must be one of {sorted(TRAINING_TYPES)}")
    elif domain == "body":
        weight = float(record["weight_kg"])
        if not 30 <= weight <= 300:
            raise SystemExit(f"weight_kg {weight} is outside a plausible range")


def already_logged(path: Path, id_field: str, record_id: str) -> bool:
    if not path.exists():
        return False
    needle = json.dumps(record_id)
    for line in path.read_text(encoding="utf-8").splitlines():
        # Cheap substring pre-filter, then confirm properly.
        if needle in line:
            try:
                if json.loads(line).get(id_field) == record_id:
                    return True
            except json.JSONDecodeError:
                continue
    return False


def append(domain: str, record: dict) -> tuple[Path, bool]:
    """Returns (path, written). written=False means it was already there."""
    if domain not in DOMAINS:
        raise SystemExit(f"unknown domain {domain!r}; expected one of {list(DOMAINS)}")
    validate(domain, record)

    id_field, ts_field, _ = SPEC[domain]
    record.setdefault("logged_at", datetime.now().astimezone().isoformat(timespec="seconds"))
    path = month_file(domain, record[ts_field])
    path.parent.mkdir(parents=True, exist_ok=True)

    line = json.dumps(record, ensure_ascii=False, sort_keys=True) + "\n"
    with open(path, "a+", encoding="utf-8") as fh:
        fcntl.flock(fh, fcntl.LOCK_EX)
        try:
            if already_logged(path, id_field, record[id_field]):
                return path, False
            fh.write(line)
            fh.flush()
        finally:
            fcntl.flock(fh, fcntl.LOCK_UN)
    return path, True


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(__doc__)
        return 2
    domain, source = argv
    raw = sys.stdin.read() if source == "-" else Path(source).read_text(encoding="utf-8")
    record = json.loads(raw)

    path, written = append(domain, record)
    id_field = SPEC[domain][0]
    if written:
        print(f"appended {record[id_field]} -> {path.relative_to(LOG.parent.parent)}")
    else:
        print(f"{record[id_field]} already logged in {path.name}; nothing written")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
