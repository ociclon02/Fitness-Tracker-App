#!/usr/bin/env python3
"""Parse a Garmin export (.fit, .tcx, .gpx) into a training log record.

Parsing happens here rather than on the phone because the good libraries are Python
and a watch file is fiddly: FIT is a binary format, TCX and GPX put heart rate in
vendor extension namespaces, and every device disagrees about pauses.

Produces per-kilometre splits and a heart-rate summary, and derives VO2max where
there is enough signal (see estimate_vo2.py).

Usage:
    python3 hub/scripts/parse_activity.py run.fit          # print the record
    python3 hub/scripts/parse_activity.py run.fit --log    # and append it to the log
"""
from __future__ import annotations

import json
import math
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from paths import MEDIA  # noqa: E402

EARTH_R = 6371000.0


def haversine(a: tuple[float, float], b: tuple[float, float]) -> float:
    lat1, lon1, lat2, lon2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    dlat, dlon = lat2 - lat1, lon2 - lon1
    h = math.sin(dlat / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin(dlon / 2) ** 2
    return 2 * EARTH_R * math.asin(math.sqrt(h))


# ------------------------------------------------------------------ format readers
# Each returns a list of trackpoints: {t: datetime, lat, lon, ele, hr, dist}

def read_gpx(path: Path) -> list[dict]:
    import gpxpy

    with open(path, encoding="utf-8") as fh:
        gpx = gpxpy.parse(fh)
    points = []
    for track in gpx.tracks:
        for segment in track.segments:
            for p in segment.points:
                hr = None
                for ext in p.extensions:
                    # Garmin nests hr as TrackPointExtension/hr, namespaced.
                    for node in ext.iter():
                        if node.tag.rsplit("}", 1)[-1].lower() == "hr" and node.text:
                            hr = int(float(node.text))
                points.append({"t": p.time, "lat": p.latitude, "lon": p.longitude,
                               "ele": p.elevation, "hr": hr, "dist": None})
    return points


def read_tcx(path: Path) -> list[dict]:
    tree = ET.parse(path)

    def tag(node: ET.Element) -> str:
        return node.tag.rsplit("}", 1)[-1]

    points = []
    for tp in tree.iter():
        if tag(tp) != "Trackpoint":
            continue
        point = {"t": None, "lat": None, "lon": None, "ele": None, "hr": None, "dist": None}
        for child in tp.iter():
            name, text = tag(child), (child.text or "").strip()
            if not text:
                continue
            if name == "Time":
                point["t"] = datetime.fromisoformat(text.replace("Z", "+00:00"))
            elif name == "LatitudeDegrees":
                point["lat"] = float(text)
            elif name == "LongitudeDegrees":
                point["lon"] = float(text)
            elif name == "AltitudeMeters":
                point["ele"] = float(text)
            elif name == "DistanceMeters":
                point["dist"] = float(text)
            elif name == "Value" and tag(child) == "Value":
                parent_is_hr = any(tag(a) == "HeartRateBpm" for a in tp.iter()
                                   if child in list(a))
                if parent_is_hr:
                    point["hr"] = int(float(text))
        if point["t"]:
            points.append(point)
    return points


def read_fit(path: Path) -> list[dict]:
    import fitdecode

    points = []
    with fitdecode.FitReader(str(path)) as fit:
        for frame in fit:
            if not isinstance(frame, fitdecode.FitDataMessage) or frame.name != "record":
                continue
            get = lambda f: frame.get_value(f, fallback=None)  # noqa: E731
            lat, lon = get("position_lat"), get("position_long")
            # FIT stores position in semicircles.
            if lat is not None and abs(lat) > 360:
                lat, lon = lat * (180 / 2**31), lon * (180 / 2**31)
            points.append({"t": get("timestamp"), "lat": lat, "lon": lon,
                           "ele": get("altitude") or get("enhanced_altitude"),
                           "hr": get("heart_rate"), "dist": get("distance")})
    return points


READERS = {".gpx": read_gpx, ".tcx": read_tcx, ".fit": read_fit}


# ------------------------------------------------------------------ analysis

def cumulative_distance(points: list[dict]) -> list[float]:
    """Prefer the device's own distance channel; fall back to GPS trigonometry."""
    if any(p.get("dist") is not None for p in points):
        seen, out = 0.0, []
        for p in points:
            if p["dist"] is not None:
                seen = float(p["dist"])
            out.append(seen)
        return out

    out, total, prev = [], 0.0, None
    for p in points:
        if prev and p["lat"] is not None and prev["lat"] is not None:
            step = haversine((prev["lat"], prev["lon"]), (p["lat"], p["lon"]))
            # Reject GPS spikes: >100 m between consecutive samples is noise, not running.
            total += step if step < 100 else 0.0
        out.append(total)
        if p["lat"] is not None:
            prev = p
    return out


def kilometre_splits(points: list[dict], dist: list[float]) -> list[dict]:
    splits, next_km, start_i = [], 1000.0, 0
    for i, d in enumerate(dist):
        while d >= next_km:
            seconds = (points[i]["t"] - points[start_i]["t"]).total_seconds()
            hrs = [p["hr"] for p in points[start_i:i + 1] if p["hr"]]
            splits.append({
                "km": len(splits) + 1,
                "seconds": round(seconds),
                "pace": f"{int(seconds // 60)}:{int(seconds % 60):02d}",
                "avg_hr": round(sum(hrs) / len(hrs)) if hrs else None,
            })
            start_i, next_km = i, next_km + 1000.0
    return splits


def analyse(points: list[dict], path: Path) -> dict:
    points = [p for p in points if p.get("t")]
    if len(points) < 2:
        raise SystemExit("no usable trackpoints in file")
    points.sort(key=lambda p: p["t"])

    dist = cumulative_distance(points)
    total_m = dist[-1]
    elapsed = (points[-1]["t"] - points[0]["t"]).total_seconds()

    # Moving time: drop samples where he was stopped at a crossing.
    moving = 0.0
    for i in range(1, len(points)):
        gap = (points[i]["t"] - points[i - 1]["t"]).total_seconds()
        if gap <= 0 or gap > 30:
            continue
        if (dist[i] - dist[i - 1]) / gap > 0.5:  # m/s
            moving += gap

    hrs = [p["hr"] for p in points if p["hr"]]
    gains = [
        points[i]["ele"] - points[i - 1]["ele"]
        for i in range(1, len(points))
        if points[i].get("ele") is not None and points[i - 1].get("ele") is not None
    ]

    km = total_m / 1000.0
    pace_s = (moving or elapsed) / km if km > 0.05 else 0

    record = {
        "session_id": f"run-{points[0]['t']:%Y%m%d-%H%M}",
        "date": points[0]["t"].astimezone().date().isoformat(),
        "type": "run",
        "started_at": points[0]["t"].astimezone().isoformat(timespec="seconds"),
        "distance_km": round(km, 2),
        "duration_min": round((moving or elapsed) / 60, 1),
        "elapsed_min": round(elapsed / 60, 1),
        "pace_per_km": f"{int(pace_s // 60)}:{int(pace_s % 60):02d}" if pace_s else None,
        "avg_hr": round(sum(hrs) / len(hrs)) if hrs else None,
        "max_hr": max(hrs) if hrs else None,
        "elevation_gain_m": round(sum(g for g in gains if g > 0)) if gains else None,
        "splits": kilometre_splits(points, dist),
        "source_file": path.name,
        "trackpoints": len(points),
    }
    return record


def main(argv: list[str]) -> int:
    args = [a for a in argv if not a.startswith("--")]
    if not args:
        print(__doc__)
        return 2

    path = Path(args[0])
    suffix = path.suffix.lower()
    if suffix not in READERS:
        raise SystemExit(f"unsupported format {suffix}; expected .fit, .tcx or .gpx")

    record = analyse(READERS[suffix](path), path)

    # Attach a VO2max estimate where there is enough signal to justify one.
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from estimate_vo2 import estimate  # noqa: E402

    vo2 = estimate(record)
    if vo2:
        record["vo2max_estimated"] = vo2

    if "--log" in argv:
        from append_log import append  # noqa: E402

        # Keep the original file: it holds far more than the summary we extracted.
        archive = MEDIA / "activities" / f"{record['date'][:4]}"
        archive.mkdir(parents=True, exist_ok=True)
        target = archive / f"{record['session_id']}{suffix}"
        if path.resolve() != target.resolve():
            target.write_bytes(path.read_bytes())
        record["archived_file"] = str(target.relative_to(MEDIA))

        _, written = append("training", record)
        record["logged"] = written

    print(json.dumps(record, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
