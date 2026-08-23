"""Shared paths and small helpers for the fitness workspace.

Everything is resolved relative to the workspace root (the parent of hub/) so the
scripts work no matter which directory they are invoked from.
"""
from __future__ import annotations

import json
import os
import re
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

CONFIG = ROOT / "_config"
REFERENCES = ROOT / "references"
FOODS = REFERENCES / "foods"
PRODUCTS = FOODS / "products"
RECIPES = FOODS / "recipes"
INDEX_FILE = FOODS / "INDEX.md"

STAGES = ROOT / "stages"
DATA = ROOT / "data"
INBOX = DATA / "inbox"
OUTBOX = DATA / "outbox"
CONFIRMED = INBOX / "_confirmed"
FAILED = INBOX / "_failed"
PRODUCT_SHOTS = INBOX / "_products"
LOG = DATA / "log"
MEDIA = DATA / "media"
CORRECTIONS = LOG / "corrections.jsonl"

DOMAINS = ("diet", "training", "body")

# The eight macro fields, in the order they are reported everywhere.
MACROS = (
    "kcal",
    "protein_g",
    "carb_g",
    "fat_g",
    "fibre_g",
    "sugar_g",
    "sat_fat_g",
    "salt_g",
)


def ensure_dirs() -> None:
    """Create every runtime directory. Safe to call repeatedly."""
    for d in (INBOX, OUTBOX, CONFIRMED, FAILED, PRODUCT_SHOTS, MEDIA, PRODUCTS, RECIPES):
        d.mkdir(parents=True, exist_ok=True)
    for domain in DOMAINS:
        (LOG / domain).mkdir(parents=True, exist_ok=True)


def slugify(text: str) -> str:
    """Filesystem-safe slug. Keeps accented characters readable by folding them."""
    folded = (
        text.lower()
        .replace("á", "a").replace("é", "e").replace("í", "i")
        .replace("ó", "o").replace("ú", "u").replace("ü", "u").replace("ñ", "n")
    )
    return re.sub(r"-+", "-", re.sub(r"[^a-z0-9]+", "-", folded)).strip("-")


def read_json(path: Path) -> dict:
    return json.loads(Path(path).read_text(encoding="utf-8"))


def write_json(path: Path, obj: dict) -> None:
    """Write atomically, so a crash mid-write never leaves a half-parsed file behind."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, path)


def _half_up(value: float, places: int) -> float:
    """Round half away from zero, the way a nutrition label does.

    Python's round() is banker's rounding, so round(28.45, 1) is 28.4, not 28.5. The
    difference is physiologically meaningless but it makes totals unpredictable and
    tests flaky, so the arithmetic is pinned here instead.
    """
    quantum = Decimal(1).scaleb(-places)
    exact = value if isinstance(value, Decimal) else Decimal(str(value))
    result = exact.quantize(quantum, rounding=ROUND_HALF_UP)
    return int(result) if places == 0 else float(result)


def round_macros(values: dict) -> dict:
    """Apply the rounding rules from _config/conventions.md."""
    out = dict(values)
    for key, value in values.items():
        if value is None:
            continue
        if key == "kcal":
            out[key] = _half_up(value, 0)
        elif key == "salt_g":
            out[key] = _half_up(value, 2)
        elif key.endswith("_g"):
            out[key] = _half_up(value, 1)
    return out


def sum_items(items: list[dict]) -> dict:
    """Totals are always recomputed from items, never carried forward.

    Accumulated as Decimal, not float. Summing 0.51 + 10.04 in binary floating point
    gives 10.549999999999999, which then rounds down to 10.5 — so the rounding rule
    would be applied to a number that is already wrong. Adding exactly first and
    rounding once at the end is the only way the totals match hand arithmetic.
    """
    totals = {}
    for macro in MACROS:
        total = Decimal(0)
        for item in items:
            value = item.get(macro)
            if value is not None:
                total += Decimal(str(value))
        totals[macro] = total
    return round_macros(totals)


def load_profile() -> dict:
    """Read the YAML frontmatter from _config/profile.md.

    Returns {} if the file is missing or unparseable. Callers must handle null values:
    an unfilled profile is a normal state, not an error, and guessing a default person
    is worse than declining to answer.
    """
    import yaml

    path = CONFIG / "profile.md"
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8")
    if not text.startswith("---"):
        return {}
    body = text.partition("---")[2].partition("\n---")[0]
    try:
        data = yaml.safe_load(body)
    except yaml.YAMLError:
        return {}
    return data if isinstance(data, dict) else {}
