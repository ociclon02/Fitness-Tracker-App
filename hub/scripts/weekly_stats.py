#!/usr/bin/env python3
"""Aggregate a week of logs into JSON for the weekly review.

Exists so stage 10 does not add up JSONL lines by hand. Arithmetic is not what a language
model should be doing when a script can do it exactly, and a review built on a slightly
wrong weekly average is worse than no review.

Usage:
    python3 hub/scripts/weekly_stats.py                 # the last 7 days
    python3 hub/scripts/weekly_stats.py --week 2026-34
    python3 hub/scripts/weekly_stats.py --days 28
"""
from __future__ import annotations

import json
import statistics
import sys
from collections import defaultdict
from datetime import date, datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from paths import CORRECTIONS, LOG, MACROS  # noqa: E402


def read_records(domain: str, start: date, end: date) -> list[dict]:
    """Read every record in the window, spanning month files as needed."""
    records, month = [], start.replace(day=1)
    while month <= end:
        path = LOG / domain / f"{month:%Y-%m}.jsonl"
        if path.exists():
            for line in path.read_text(encoding="utf-8").splitlines():
                if not line.strip():
                    continue
                try:
                    records.append(json.loads(line))
                except json.JSONDecodeError:
                    continue
        month = (month.replace(day=28) + timedelta(days=4)).replace(day=1)

    def day_of(r: dict) -> date | None:
        stamp = r.get("confirmed_at") or r.get("date") or r.get("started_at")
        if not stamp:
            return None
        try:
            return datetime.fromisoformat(stamp).date()
        except ValueError:
            return None

    return [r for r in records if (d := day_of(r)) and start <= d <= end]


def diet_stats(records: list[dict], start: date, end: date) -> dict:
    by_day: dict[str, dict] = defaultdict(lambda: {m: 0.0 for m in MACROS})
    meals_per_day: dict[str, int] = defaultdict(int)
    sources = defaultdict(int)
    edited = 0

    for r in records:
        day = datetime.fromisoformat(r["confirmed_at"]).date().isoformat()
        for macro in MACROS:
            by_day[day][macro] += float(r.get("totals", {}).get(macro) or 0)
        meals_per_day[day] += 1
        edited += bool(r.get("edited"))
        for item in r.get("items", []):
            sources[item.get("source", "unknown")] += 1

    all_days = [(start + timedelta(days=i)).isoformat() for i in range((end - start).days + 1)]
    logged = [d for d in all_days if d in by_day]
    kcals = [by_day[d]["kcal"] for d in logged]

    return {
        "days_in_window": len(all_days),
        "days_logged": len(logged),
        "days_unlogged": [d for d in all_days if d not in by_day],
        "meals_logged": len(records),
        "meals_edited": edited,
        "edit_rate": round(edited / len(records), 2) if records else None,
        "item_sources": dict(sources),
        "per_day": {d: {m: round(v, 1) for m, v in by_day[d].items()} for d in logged},
        "mean": {m: round(statistics.mean([by_day[d][m] for d in logged]), 1)
                 for m in MACROS} if logged else None,
        "kcal_stdev": round(statistics.stdev(kcals), 1) if len(kcals) > 1 else None,
        "kcal_min": round(min(kcals), 1) if kcals else None,
        "kcal_max": round(max(kcals), 1) if kcals else None,
    }


def body_stats(records: list[dict], start: date, end: date) -> dict:
    weights = sorted(
        ((datetime.fromisoformat(r["date"]).date(), float(r["weight_kg"])) for r in records),
        key=lambda x: x[0],
    )
    if not weights:
        return {"entries": 0}

    # Exponentially-weighted trend, alpha 0.25 over ~a week. Daily weight swings 1-2 kg on
    # water alone; the raw last reading is not a fact about body composition.
    trend, alpha = weights[0][1], 0.25
    series = []
    for _, w in weights:
        trend = alpha * w + (1 - alpha) * trend
        series.append(round(trend, 2))

    span_days = (weights[-1][0] - weights[0][0]).days or 1
    rate = (series[-1] - series[0]) / span_days * 7

    fats = [float(r["body_fat_pct"]) for r in records if r.get("body_fat_pct") is not None]
    return {
        "entries": len(weights),
        "first": weights[0][1],
        "last": weights[-1][1],
        "trend_kg": series[-1],
        "rate_kg_per_week": round(rate, 2),
        "span_days": span_days,
        "body_fat_pct_mean": round(statistics.mean(fats), 1) if fats else None,
    }


def training_stats(records: list[dict]) -> dict:
    by_type = defaultdict(list)
    for r in records:
        by_type[r.get("type", "unknown")].append(r)

    runs = by_type.get("run", [])
    vo2s = [r["vo2max_estimated"]["value"] for r in runs
            if isinstance(r.get("vo2max_estimated"), dict)]

    gym_volume = defaultdict(float)
    prs = []
    for session in by_type.get("gym", []):
        for ex in session.get("exercises", []):
            for s in ex.get("sets", []):
                gym_volume[ex.get("name", "?")] += float(s.get("weight_kg") or 0) * int(s.get("reps") or 0)
            if ex.get("pr"):
                prs.append({"exercise": ex.get("name"), "note": ex["pr"]})

    return {
        "sessions": {k: len(v) for k, v in by_type.items()},
        "total_sessions": len(records),
        "run_km": round(sum(float(r.get("distance_km") or 0) for r in runs), 2),
        "run_minutes": round(sum(float(r.get("duration_min") or 0) for r in runs), 1),
        "run_avg_hr": round(statistics.mean(
            [r["avg_hr"] for r in runs if r.get("avg_hr")])) if any(
            r.get("avg_hr") for r in runs) else None,
        "vo2max_estimates": vo2s,
        "gym_volume_kg": {k: round(v) for k, v in sorted(
            gym_volume.items(), key=lambda x: -x[1])},
        "gym_total_volume_kg": round(sum(gym_volume.values())),
        "personal_records": prs,
        "football_minutes": round(sum(
            float(r.get("duration_min") or 0) for r in by_type.get("football", []))),
    }


def correction_patterns(start: date, end: date) -> dict:
    """Which estimation rules keep being wrong, and in which direction."""
    if not CORRECTIONS.exists():
        return {"total": 0, "recurring": []}
    rows = []
    for line in CORRECTIONS.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        try:
            rows.append(json.loads(line))
        except json.JSONDecodeError:
            continue

    by_rule = defaultdict(list)
    for row in rows:
        by_rule[row.get("rule", "unattributed")].append(float(row.get("delta_pct") or 0))

    recurring = [
        {"rule": rule,
         "occurrences": len(deltas),
         "mean_delta_pct": round(statistics.mean(deltas), 1),
         "direction": "overestimating" if statistics.mean(deltas) < 0 else "underestimating"}
        for rule, deltas in by_rule.items() if len(deltas) >= 3
    ]
    return {"total": len(rows), "recurring": sorted(recurring, key=lambda r: -r["occurrences"])}


def main(argv: list[str]) -> int:
    days = 7
    if "--days" in argv:
        days = int(argv[argv.index("--days") + 1])

    if "--week" in argv:
        year, week = argv[argv.index("--week") + 1].split("-")
        start = date.fromisocalendar(int(year), int(week), 1)
        end = start + timedelta(days=6)
    else:
        end = date.today()
        start = end - timedelta(days=days - 1)

    out = {
        "window": {"start": start.isoformat(), "end": end.isoformat(),
                   "iso_week": f"{start.isocalendar().year}-{start.isocalendar().week:02d}"},
        "diet": diet_stats(read_records("diet", start, end), start, end),
        "body": body_stats(read_records("body", start, end), start, end),
        "training": training_stats(read_records("training", start, end)),
        "corrections": correction_patterns(start, end),
    }
    print(json.dumps(out, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
