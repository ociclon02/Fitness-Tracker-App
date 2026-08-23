#!/usr/bin/env python3
"""Estimate VO2max from a run.

The Garmin already reports a VO2max and, when it gives one, that number wins — it has
years of your data behind it. This exists so there is still a continuous series on runs
where the watch stays quiet (short runs, treadmill, no HR strap), and so the trend has
no holes in it.

Two methods, chosen by what the run actually was:

  submaximal  A steady run below threshold. Compute the oxygen cost of the pace with the
              ACSM running equation, then divide by the fraction of heart-rate reserve
              used. Needs HRmax and resting HR. Roughly +/- 3 mL/kg/min, and only valid
              for a steady effort — intervals break the assumption badly.

  vdot        A hard, sustained effort between 10 and 60 minutes. Daniels' VDOT, derived
              from distance and time alone, no heart rate needed. More accurate than the
              submaximal method, but only when he actually raced.

              The 60-minute ceiling is not arbitrary. The Daniels-Gilbert formula is a
              curve fit to middle-distance racing and drifts high beyond about an hour:
              a 90-minute half marathon comes out at VDOT 51 where the published tables
              say 50. Daniels' own tables apply further corrections at those durations
              that the raw formula does not carry. Rather than half-implement them, long
              efforts fall through to the submaximal method or return None.

Returns None rather than a number when the data cannot support either. A missing point in
the series is honest; a fabricated one quietly corrupts the trend.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from paths import load_profile  # noqa: E402


def acsm_vo2(speed_m_per_min: float, grade: float = 0.0) -> float:
    """ACSM running equation, mL O2 per kg per min. Valid above ~134 m/min (8:00/km)."""
    return 0.2 * speed_m_per_min + 0.9 * speed_m_per_min * grade + 3.5


def daniels_vdot(distance_m: float, seconds: float) -> float:
    """Daniels & Gilbert. Oxygen cost of the pace, over the fraction of max it represents."""
    minutes = seconds / 60.0
    velocity = distance_m / minutes  # m/min
    vo2 = -4.60 + 0.182258 * velocity + 0.000104 * velocity**2
    fraction = 0.8 + 0.1894393 * math.exp(-0.012778 * minutes) \
        + 0.2989558 * math.exp(-0.1932605 * minutes)
    return vo2 / fraction


def parse_pace(pace: str | None) -> float | None:
    """'4:35' -> seconds per km."""
    if not pace or ":" not in pace:
        return None
    minutes, _, seconds = pace.partition(":")
    try:
        return int(minutes) * 60 + int(seconds)
    except ValueError:
        return None


def estimate(record: dict, profile: dict | None = None) -> dict | None:
    """Given a parsed run record, return {value, method, confidence, basis} or None."""
    profile = profile if profile is not None else load_profile()

    distance_km = float(record.get("distance_km") or 0)
    duration_min = float(record.get("duration_min") or 0)
    if distance_km < 1.5 or duration_min < 8:
        return None  # too short for either method to mean anything

    hr_max = profile.get("hr_max")
    hr_rest = profile.get("hr_rest")
    age = profile.get("age")
    avg_hr = record.get("avg_hr")

    # --- vdot: a hard effort, judged by heart rate if we have it
    hard_effort = False
    if avg_hr and hr_max:
        hard_effort = avg_hr >= 0.92 * hr_max
    if hard_effort and 10 <= duration_min <= 60:
        value = daniels_vdot(distance_km * 1000, duration_min * 60)
        return {
            "value": round(value, 1),
            "method": "daniels_vdot",
            "confidence": "medium",
            "basis": f"{distance_km:.2f} km in {duration_min:.1f} min at "
                     f"{avg_hr} bpm ({avg_hr / hr_max:.0%} of max)",
            "caveat": "Daniels-Gilbert; accurate for 10-60 min efforts.",
        }

    # --- submaximal: needs a heart rate and something to compare it against
    if not avg_hr:
        return None

    predicted = False
    if not hr_max:
        if not age:
            return None
        hr_max = 208 - 0.7 * age  # Tanaka; better than the old 220-age
        predicted = True
    if not hr_rest:
        return None

    reserve_fraction = (avg_hr - hr_rest) / (hr_max - hr_rest)
    # Below 60% the relationship is too flat to extrapolate; above 90% it is not submaximal.
    if not 0.60 <= reserve_fraction <= 0.90:
        return None

    pace_s = parse_pace(record.get("pace_per_km"))
    if not pace_s:
        return None
    speed_m_per_min = 1000.0 / (pace_s / 60.0)
    if speed_m_per_min < 120:
        return None  # walking; the equation does not apply

    vo2_at_pace = acsm_vo2(speed_m_per_min)
    # %HRR maps onto %VO2 reserve; VO2 reserve is measured above a 3.5 resting baseline.
    value = (vo2_at_pace - 3.5) / reserve_fraction + 3.5

    if not 20 <= value <= 85:
        return None  # outside human range for a recreational runner: the inputs are wrong

    return {
        "value": round(value, 1),
        "method": "acsm_hrr",
        "confidence": "low" if predicted else "medium",
        "basis": f"{record.get('pace_per_km')}/km at {avg_hr} bpm, "
                 f"{reserve_fraction:.0%} of heart-rate reserve"
                 + (" (HRmax age-predicted)" if predicted else ""),
    }


if __name__ == "__main__":
    import json

    if len(sys.argv) != 2:
        print(__doc__)
        raise SystemExit(2)
    src = json.loads(Path(sys.argv[1]).read_text() if sys.argv[1] != "-" else sys.stdin.read())
    print(json.dumps(estimate(src), indent=2))
