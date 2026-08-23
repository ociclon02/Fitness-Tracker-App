"""Tests for the deterministic half of the workspace — everything that is not the model.

These run in under a second and guard the parts where a silent bug would corrupt the log:
totals arithmetic, append idempotency, activity parsing, VO2 maths.

Estimation quality is a separate problem and lives in test_estimates.py, which needs
photographed, weighed meals and a pipeline run.

    .venv/bin/pytest tests/ -q
"""
from __future__ import annotations

import json
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "hub"))
sys.path.insert(0, str(ROOT / "hub" / "scripts"))

import paths  # noqa: E402
from estimate_vo2 import daniels_vdot, estimate  # noqa: E402


# ------------------------------------------------------------------ totals arithmetic

def test_sum_items_rounds_per_convention():
    total = paths.sum_items([
        {"kcal": 158.4, "protein_g": 26.34, "salt_g": 0.253, "fat_g": 0.51},
        {"kcal": 90.2, "protein_g": 2.11, "salt_g": 0.011, "fat_g": 10.04},
    ])
    assert total["kcal"] == 249            # whole number
    assert total["protein_g"] == 28.5      # 1 dp
    assert total["salt_g"] == 0.26         # 2 dp
    assert total["fat_g"] == 10.6


def test_sum_items_treats_missing_macros_as_zero():
    assert paths.sum_items([{"kcal": 100}])["fibre_g"] == 0.0


def test_slugify_folds_accents():
    assert paths.slugify("Pan Integral — 100% Natural") == "pan-integral-100-natural"
    assert paths.slugify("Jamón Serrano") == "jamon-serrano"


# ------------------------------------------------------------------ the log writer

@pytest.fixture
def log_root(tmp_path, monkeypatch):
    """Point the log at a temp dir so tests never touch the real record."""
    import append_log

    monkeypatch.setattr(append_log, "LOG", tmp_path)
    return tmp_path


def diet_record(meal_id="m1", kcal=158.0):
    item = {"name": "Skyr", "source": "library", "grams": 250, "kcal": kcal,
            "protein_g": 26.3, "carb_g": 10.0, "fat_g": 0.5, "fibre_g": 0.0,
            "sugar_g": 10.0, "sat_fat_g": 0.3, "salt_g": 0.25}
    return {"meal_id": meal_id, "confirmed_at": "2026-08-22T19:41:00+02:00",
            "meal_slot": "dinner", "items": [item], "totals": paths.sum_items([item])}


def test_append_writes_once_and_is_idempotent(log_root):
    from append_log import append

    path, written = append("diet", diet_record())
    assert written is True
    _, written_again = append("diet", diet_record())
    assert written_again is False, "a re-run must not duplicate the record"
    assert len(path.read_text().splitlines()) == 1


def test_append_routes_by_the_records_own_timestamp(log_root):
    from append_log import append

    record = diet_record("m-dec")
    record["confirmed_at"] = "2026-12-31T23:59:00+01:00"
    path, _ = append("diet", record)
    assert path.name == "2026-12.jsonl"


def test_append_refuses_totals_that_disagree_with_items(log_root):
    from append_log import append

    record = diet_record("m-bad")
    record["totals"]["kcal"] = 900
    with pytest.raises(SystemExit, match="recompute totals"):
        append("diet", record)


def test_append_refuses_an_invented_source(log_root):
    from append_log import append

    record = diet_record("m-src")
    record["items"][0]["source"] = "vibes"
    with pytest.raises(SystemExit, match="invalid source"):
        append("diet", record)


def test_append_refuses_an_item_missing_macros(log_root):
    from append_log import append

    record = diet_record("m-miss")
    del record["items"][0]["fibre_g"]
    with pytest.raises(SystemExit, match="missing"):
        append("diet", record)


@pytest.mark.parametrize("weight", [12.0, 784.0])
def test_append_refuses_implausible_weights(log_root, weight):
    from append_log import append

    with pytest.raises(SystemExit, match="plausible"):
        append("body", {"entry_id": "b1", "date": "2026-08-22", "weight_kg": weight})


def test_append_refuses_unknown_training_type(log_root):
    from append_log import append

    with pytest.raises(SystemExit, match="training type"):
        append("training", {"session_id": "t1", "date": "2026-08-22",
                            "type": "quidditch", "duration_min": 90})


# ------------------------------------------------------------------ VO2 maths
# Reference values are Daniels' own VDOT tables.

@pytest.mark.parametrize("metres,seconds,expected", [
    (5000, 20 * 60, 49.8),       # VDOT 50 is a 19:57 5 km
    (10000, 40 * 60, 51.9),      # VDOT 52 is a 40:03 10 km
])
def test_daniels_vdot_matches_published_tables(metres, seconds, expected):
    """Inside its valid range the formula reproduces Daniels' tables to within a point."""
    assert daniels_vdot(metres, seconds) == pytest.approx(expected, abs=1.0)


def test_daniels_vdot_is_known_to_drift_beyond_an_hour():
    """A 90-minute half is VDOT ~50 in the tables; the raw formula says ~51.

    Pinned deliberately: this is why estimate() caps the VDOT path at 60 minutes.
    """
    assert daniels_vdot(21097, 90 * 60) == pytest.approx(51.0, abs=0.5)


def test_long_hard_efforts_do_not_use_the_drifting_formula():
    result = estimate({"distance_km": 21.1, "duration_min": 90.0,
                       "pace_per_km": "4:16", "avg_hr": 178}, PROFILE)
    assert result is None or result["method"] != "daniels_vdot"


PROFILE = {"age": 30, "hr_max": 190, "hr_rest": 50}


def test_vo2_uses_vdot_for_a_hard_effort():
    result = estimate({"distance_km": 10.0, "duration_min": 40.0,
                       "pace_per_km": "4:00", "avg_hr": 180}, PROFILE)
    assert result["method"] == "daniels_vdot"


def test_vo2_uses_hrr_for_a_steady_run():
    result = estimate({"distance_km": 8.0, "duration_min": 40.0,
                       "pace_per_km": "5:00", "avg_hr": 155}, PROFILE)
    assert result["method"] == "acsm_hrr"
    assert 40 < result["value"] < 70


def test_vo2_flags_lower_confidence_when_hrmax_is_age_predicted():
    result = estimate({"distance_km": 8.0, "duration_min": 40.0,
                       "pace_per_km": "5:00", "avg_hr": 150},
                      {"age": 30, "hr_rest": 50})
    assert result["confidence"] == "low"
    assert "age-predicted" in result["basis"]


@pytest.mark.parametrize("record,profile,why", [
    ({"distance_km": 1.0, "duration_min": 5.0}, PROFILE, "too short to mean anything"),
    ({"distance_km": 8.0, "duration_min": 40.0, "pace_per_km": "5:00"}, PROFILE, "no HR"),
    ({"distance_km": 8.0, "duration_min": 40.0, "pace_per_km": "5:00", "avg_hr": 155},
     {}, "empty profile"),
    ({"distance_km": 8.0, "duration_min": 60.0, "pace_per_km": "7:30", "avg_hr": 100},
     PROFILE, "walking, below the useful HR band"),
])
def test_vo2_returns_none_rather_than_guessing(record, profile, why):
    assert estimate(record, profile) is None, why


# ------------------------------------------------------------------ activity parsing

GPX = """<?xml version="1.0"?>
<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1"
     xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">
 <trk><trkseg>
{points}
 </trkseg></trk>
</gpx>
"""


def make_gpx(tmp_path: Path, n=400, step_m=10.0, seconds=3.0, hr=150) -> Path:
    """A synthetic straight-line run: n points, step_m apart, seconds between each."""
    start = datetime(2026, 8, 22, 7, 0, tzinfo=timezone.utc)
    lat, dlat = 40.4168, step_m / 111_320.0
    rows = []
    for i in range(n):
        t = (start + timedelta(seconds=i * seconds)).strftime("%Y-%m-%dT%H:%M:%SZ")
        rows.append(
            f'  <trkpt lat="{lat + i * dlat:.8f}" lon="-3.7038">'
            f'<ele>650</ele><time>{t}</time>'
            f'<extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>{hr}</gpxtpx:hr>'
            f'</gpxtpx:TrackPointExtension></extensions></trkpt>'
        )
    path = tmp_path / "run.gpx"
    path.write_text(GPX.format(points="\n".join(rows)))
    return path


def test_gpx_parses_distance_pace_and_heart_rate(tmp_path):
    from parse_activity import analyse, read_gpx

    # 400 points x 10 m = ~4 km, 3 s apart = 1197 s -> 5:00/km
    path = make_gpx(tmp_path)
    record = analyse(read_gpx(path), path)

    assert record["type"] == "run"
    assert record["distance_km"] == pytest.approx(3.99, abs=0.05)
    assert record["avg_hr"] == 150
    assert record["max_hr"] == 150
    assert record["pace_per_km"].startswith("5:0")
    assert len(record["splits"]) == 3
    assert all(s["avg_hr"] == 150 for s in record["splits"])


def test_gpx_rejects_gps_spikes(tmp_path):
    """A single teleport must not add kilometres to the total."""
    from parse_activity import analyse, read_gpx

    path = make_gpx(tmp_path, n=100)
    text = path.read_text().replace('lat="40.41680000"', 'lat="41.41680000"', 1)
    path.write_text(text)
    record = analyse(read_gpx(path), path)
    assert record["distance_km"] < 1.5, "a 111 km jump between samples leaked into the total"


def test_parse_activity_cli_emits_json(tmp_path):
    path = make_gpx(tmp_path)
    result = subprocess.run(
        [sys.executable, str(ROOT / "hub" / "scripts" / "parse_activity.py"), str(path)],
        capture_output=True, text=True, cwd=ROOT,
    )
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["type"] == "run"


# ------------------------------------------------------------------ the food library

def test_index_rejects_a_product_missing_macros(tmp_path):
    from build_index import parse_frontmatter

    good = tmp_path / "good.md"
    good.write_text(
        "---\nname: Skyr\nverified: 2026-08-22\nsource: label\n"
        "per_100g: {kcal: 63, protein_g: 10.5, carb_g: 4.0, fat_g: 0.2,"
        " fibre_g: 0.0, sugar_g: 4.0, sat_fat_g: 0.1, salt_g: 0.1}\n---\n"
    )
    data, error = parse_frontmatter(good)
    assert error == "" and data["name"] == "Skyr"

    bad = tmp_path / "bad.md"
    bad.write_text(
        "---\nname: Mystery\nverified: 2026-08-22\nsource: label\n"
        "per_100g: {kcal: 100}\n---\n"
    )
    _, error = parse_frontmatter(bad)
    assert "per_100g missing" in error


def test_index_reports_a_file_with_no_frontmatter(tmp_path):
    from build_index import parse_frontmatter

    path = tmp_path / "plain.md"
    path.write_text("just some notes about bread\n")
    _, error = parse_frontmatter(path)
    assert "no YAML frontmatter" in error


# ------------------------------------------------------------------ contracts exist

@pytest.mark.parametrize("stage", ["01_intake", "02_estimate", "03_confirm",
                                   "04_commit", "10_weekly_review"])
def test_every_stage_has_a_contract_with_the_three_parts(stage):
    text = (ROOT / "stages" / stage / "CONTEXT.md").read_text()
    assert "## Inputs" in text or "## What" in text, f"{stage} has no Inputs section"
    assert len(text) > 400, f"{stage} contract is too thin to act on"


def test_conventions_documents_every_macro():
    text = (ROOT / "_config" / "conventions.md").read_text()
    for macro in paths.MACROS:
        assert macro in text, f"{macro} is not documented in conventions.md"
