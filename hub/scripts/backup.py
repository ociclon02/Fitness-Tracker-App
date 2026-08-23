#!/usr/bin/env python3
"""Nightly backup of everything that cannot be regenerated.

What matters here is the log and the food library — years of meals and a library of
labels built up one packet at a time. Photos are backed up separately and less often
because they are bulky and, once a meal is estimated, no longer load-bearing.

Keeps 14 daily and 12 monthly archives. Writes outside the workspace so that deleting
the project folder does not take the history with it.

Usage:  python3 hub/scripts/backup.py [--with-photos] [--dest DIR]
"""
from __future__ import annotations

import shutil
import sys
import tarfile
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from paths import CONFIG, LOG, MEDIA, REFERENCES, ROOT  # noqa: E402

DEFAULT_DEST = Path.home() / "fitness-backups"
KEEP_DAILY = 14
KEEP_MONTHLY = 12


def prune(dest: Path) -> list[str]:
    removed = []
    daily = sorted(dest.glob("fitness-????-??-??.tar.gz"))
    monthly = sorted(dest.glob("fitness-????-??-monthly.tar.gz"))
    for old in daily[:-KEEP_DAILY] + monthly[:-KEEP_MONTHLY]:
        old.unlink()
        removed.append(old.name)
    return removed


def main(argv: list[str]) -> int:
    dest = Path(argv[argv.index("--dest") + 1]) if "--dest" in argv else DEFAULT_DEST
    dest.mkdir(parents=True, exist_ok=True)
    today = date.today()

    is_monthly = today.day == 1
    name = f"fitness-{today:%Y-%m}-monthly.tar.gz" if is_monthly else f"fitness-{today}.tar.gz"
    archive = dest / name

    sources = [LOG, REFERENCES, CONFIG, ROOT / "stages", ROOT / "CLAUDE.md", ROOT / "CONTEXT.md"]
    if "--with-photos" in argv:
        sources.append(MEDIA)

    with tarfile.open(archive, "w:gz") as tar:
        for src in sources:
            if src.exists():
                tar.add(src, arcname=src.relative_to(ROOT))

    size_mb = archive.stat().st_size / 1e6
    print(f"backed up -> {archive} ({size_mb:.1f} MB)")

    free_gb = shutil.disk_usage(dest).free / 1e9
    if free_gb < 2:
        print(f"! only {free_gb:.1f} GB free on the backup volume", file=sys.stderr)

    for removed in prune(dest):
        print(f"  pruned {removed}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
