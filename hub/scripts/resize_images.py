#!/usr/bin/env python3
"""Downscale meal photos and strip location metadata.

1568 px on the long edge is the point past which extra resolution buys no accuracy in
image understanding but does cost tokens and time. Phone photos arrive at 3-4x that.

EXIF is dropped entirely rather than filtered, because the only field worth keeping is
the timestamp and the app already sends that in meal.json. Dropping it all means a photo
of your lunch never carries your home address.

Idempotent: a file already at or below the target with no EXIF is left alone.

Usage:  python3 hub/scripts/resize_images.py data/inbox/meal_<id> [...]
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageOps

MAX_EDGE = 1568
QUALITY = 85
SUFFIXES = {".jpg", ".jpeg", ".png", ".webp", ".heic"}


def process(path: Path) -> str:
    try:
        with Image.open(path) as img:
            # Honour the EXIF orientation flag before we discard EXIF, or portrait
            # photos come out sideways.
            img = ImageOps.exif_transpose(img)
            width, height = img.size
            longest = max(width, height)
            needs_resize = longest > MAX_EDGE

            if needs_resize:
                scale = MAX_EDGE / longest
                img = img.resize(
                    (max(1, round(width * scale)), max(1, round(height * scale))),
                    Image.LANCZOS,
                )

            if img.mode not in ("RGB", "L"):
                img = img.convert("RGB")

            target = path.with_suffix(".jpg")
            # save() without an exif= argument writes no EXIF at all.
            img.save(target, "JPEG", quality=QUALITY, optimize=True)

        if target != path:
            path.unlink()
            return f"{path.name} -> {target.name} ({img.size[0]}x{img.size[1]})"
        return (
            f"{path.name} resized to {img.size[0]}x{img.size[1]}"
            if needs_resize
            else f"{path.name} already {width}x{height}, EXIF stripped"
        )
    except Exception as exc:  # a bad photo must not take the whole meal down
        return f"! {path.name}: {exc}"


def main(argv: list[str]) -> int:
    if not argv:
        print(__doc__)
        return 2

    failures = 0
    for arg in argv:
        target = Path(arg)
        files = (
            sorted(f for f in target.iterdir() if f.suffix.lower() in SUFFIXES)
            if target.is_dir()
            else [target]
        )
        if not files:
            print(f"{target}: no images")
            continue
        for f in files:
            result = process(f)
            print("  " + result)
            failures += result.startswith("!")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
