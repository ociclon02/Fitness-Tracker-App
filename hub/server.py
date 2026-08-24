#!/usr/bin/env python3
"""The fitness hub: a small FastAPI server on the home LAN.

The phone talks only to this. It never talks to Anthropic, holds no credentials for
anything but this server, and works entirely offline until it can reach it.

Run:  hub/serve.sh          (binds 0.0.0.0:8787)

Auth is a single shared secret in the X-Fitness-Token header, read from hub/.secret.
That is proportionate: the server is bound to a home network, serves one person, and
holds food photos. It is not on the public internet and must not be put there.
"""
from __future__ import annotations

import json
import secrets
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi.responses import FileResponse, JSONResponse

sys.path.insert(0, str(Path(__file__).resolve().parent))
from paths import (  # noqa: E402
    CONFIRMED, DATA, FAILED, INBOX, LOG, MEDIA, OUTBOX, PRODUCT_SHOTS, ROOT,
    ensure_dirs, read_json, write_json,
)

SECRET_FILE = ROOT / "hub" / ".secret"
MAX_PHOTO_BYTES = 25 * 1024 * 1024
ALLOWED_PHOTO = {".jpg", ".jpeg", ".png", ".webp", ".heic"}
ALLOWED_ACTIVITY = {".gpx", ".tcx", ".fit"}

app = FastAPI(title="Fitness Hub", docs_url=None, redoc_url=None)


def load_secret() -> str:
    """Generate the shared secret on first run and print it once for phone setup."""
    if not SECRET_FILE.exists():
        SECRET_FILE.parent.mkdir(parents=True, exist_ok=True)
        token = secrets.token_urlsafe(24)
        SECRET_FILE.write_text(token, encoding="utf-8")
        SECRET_FILE.chmod(0o600)
        print(f"\n  Generated hub token (enter this once in the app):\n\n    {token}\n")
        return token
    return SECRET_FILE.read_text(encoding="utf-8").strip()


SECRET = load_secret()


def auth(x_fitness_token: str = Header(default="")) -> None:
    if not secrets.compare_digest(x_fitness_token, SECRET):
        raise HTTPException(status_code=401, detail="bad or missing X-Fitness-Token")


def now_iso() -> str:
    return datetime.now().astimezone().isoformat(timespec="seconds")


def new_id(prefix: str = "") -> str:
    stamp = datetime.now().astimezone().strftime("%Y%m%d-%H%M")
    return f"{prefix}{stamp}-{secrets.token_hex(2)}"


def safe_suffix(filename: str, allowed: set[str]) -> str:
    suffix = Path(filename or "").suffix.lower()
    if suffix not in allowed:
        raise HTTPException(400, f"unsupported file type {suffix!r}")
    return suffix


async def store_upload(upload: UploadFile, target: Path) -> int:
    """Stream to disk with a size ceiling, so a bad upload cannot fill the disk."""
    written = 0
    target.parent.mkdir(parents=True, exist_ok=True)
    with open(target, "wb") as out:
        while chunk := await upload.read(1 << 20):
            written += len(chunk)
            if written > MAX_PHOTO_BYTES:
                out.close()
                target.unlink(missing_ok=True)
                raise HTTPException(413, f"{upload.filename} exceeds 25 MB")
            out.write(chunk)
    return written


# ---------------------------------------------------------------- health & config

@app.get("/health")
def health() -> dict:
    """Unauthenticated on purpose: the app pings this to find the hub on the network."""
    pending = len([p for p in INBOX.glob("meal_*") if p.is_dir()])
    return {
        "ok": True,
        "service": "fitness-hub",
        "time": now_iso(),
        "queued_meals": pending,
        "ready_estimates": len(list(OUTBOX.glob("*.estimate.json"))),
    }


@app.get("/library", dependencies=[Depends(auth)])
def library() -> dict:
    """The food library, so the app can autocomplete and add items offline."""
    sys.path.insert(0, str(ROOT / "hub" / "scripts"))
    from build_index import collect  # noqa: E402
    from paths import PRODUCTS, RECIPES  # noqa: E402

    products, _ = collect(PRODUCTS)
    recipes, _ = collect(RECIPES)
    return {"updated": now_iso(), "products": products, "recipes": recipes}


@app.get("/targets", dependencies=[Depends(auth)])
def targets() -> FileResponse:
    return FileResponse(ROOT / "_config" / "targets.md", media_type="text/markdown")


# ---------------------------------------------------------------- diet

@app.post("/meals", dependencies=[Depends(auth)], status_code=201)
async def post_meal(
    meal: str = Form(..., description="JSON: captured_at, meal_slot, description, ..."),
    photos: list[UploadFile] = File(default=[]),
) -> dict:
    """Accept one meal from the phone and queue it for the pipeline."""
    try:
        payload = json.loads(meal)
    except json.JSONDecodeError as exc:
        raise HTTPException(400, f"meal is not valid JSON: {exc}")

    meal_id = payload.get("meal_id") or new_id()
    folder = INBOX / f"meal_{meal_id}"
    if folder.exists():
        # The phone retries on flaky WiFi; a repeat delivery is expected, not an error.
        return {"meal_id": meal_id, "status": "already_queued"}

    stored = []
    for n, photo in enumerate(photos, start=1):
        suffix = safe_suffix(photo.filename, ALLOWED_PHOTO)
        name = f"photo_{n}{suffix}"
        await store_upload(photo, folder / name)
        stored.append(name)

    if not stored and not (payload.get("description") or "").strip():
        shutil.rmtree(folder, ignore_errors=True)
        raise HTTPException(400, "a meal needs at least a photo or a description")

    payload.update(
        meal_id=meal_id,
        received_at=now_iso(),
        photos=stored,
        captured_at=payload.get("captured_at") or now_iso(),
    )
    write_json(folder / "meal.json", payload)
    return {"meal_id": meal_id, "status": "queued", "photos": len(stored)}


@app.get("/estimates", dependencies=[Depends(auth)])
def get_estimates(since: str | None = None) -> dict:
    """Estimates waiting for review. The phone polls this when it reaches the network.

    Each estimate is enriched with the capture context from the original meal.json —
    when it was eaten, which slot, what he typed. The estimate schema itself does not
    carry those, and normally the phone already knows them. It does not after a
    reinstall, or on a second device, and without them the meal would be rebuilt with a
    guessed time and no description.
    """
    out = []
    for path in sorted(OUTBOX.glob("*.estimate.json")):
        if since and datetime.fromtimestamp(path.stat().st_mtime, timezone.utc).isoformat() <= since:
            continue
        try:
            estimate = read_json(path)
        except json.JSONDecodeError:
            continue  # a half-written file from a run in progress; it will be there next poll

        meal_file = INBOX / f"meal_{estimate.get('meal_id')}" / "meal.json"
        if meal_file.exists():
            try:
                meal = read_json(meal_file)
                for field in ("captured_at", "meal_slot", "description"):
                    estimate.setdefault(field, meal.get(field))
            except json.JSONDecodeError:
                pass

        out.append(estimate)
    return {"count": len(out), "estimates": out, "server_time": now_iso()}


@app.post("/meals/{meal_id}/confirm", dependencies=[Depends(auth)])
def confirm_meal(meal_id: str, body: dict) -> dict:
    """Octavio reviewed it on the phone. Hand it to stage 04."""
    body.update(meal_id=meal_id, confirmed_at=body.get("confirmed_at") or now_iso())
    CONFIRMED.mkdir(parents=True, exist_ok=True)
    write_json(CONFIRMED / f"meal_{meal_id}.confirm.json", body)
    return {"meal_id": meal_id, "status": "confirmed"}


@app.post("/meals/{meal_id}/reject", dependencies=[Depends(auth)])
def reject_meal(meal_id: str) -> dict:
    """Discard a meal entirely — a duplicate, or a photo of something he didn't eat."""
    shutil.rmtree(INBOX / f"meal_{meal_id}", ignore_errors=True)
    (OUTBOX / f"meal_{meal_id}.estimate.json").unlink(missing_ok=True)
    return {"meal_id": meal_id, "status": "rejected"}


@app.post("/products/photo", dependencies=[Depends(auth)], status_code=201)
async def post_product_photo(photo: UploadFile = File(...)) -> dict:
    """A nutrition label with no meal attached — bulk-seeding the food library."""
    suffix = safe_suffix(photo.filename, ALLOWED_PHOTO)
    name = f"label_{new_id()}{suffix}"
    await store_upload(photo, PRODUCT_SHOTS / name)
    return {"stored": name, "status": "queued"}


# ---------------------------------------------------------------- training & body

@app.post("/activities", dependencies=[Depends(auth)], status_code=201)
def post_activity(body: dict) -> dict:
    """A gym, run or football session typed in on the phone. Logged directly — no AI needed."""
    sys.path.insert(0, str(ROOT / "hub" / "scripts"))
    from append_log import append  # noqa: E402

    body.setdefault("session_id", new_id("t-"))
    body.setdefault("date", datetime.now().astimezone().date().isoformat())
    try:
        path, written = append("training", body)
    except SystemExit as exc:
        raise HTTPException(400, str(exc))
    return {"session_id": body["session_id"], "written": written, "file": path.name}


@app.post("/body", dependencies=[Depends(auth)], status_code=201)
def post_body(body: dict) -> dict:
    """A weigh-in."""
    sys.path.insert(0, str(ROOT / "hub" / "scripts"))
    from append_log import append  # noqa: E402

    body.setdefault("date", datetime.now().astimezone().date().isoformat())
    body.setdefault("entry_id", f"b-{body['date']}")
    try:
        path, written = append("body", body)
    except SystemExit as exc:
        raise HTTPException(400, str(exc))
    return {"entry_id": body["entry_id"], "written": written, "file": path.name}


@app.post("/import/activity", dependencies=[Depends(auth)], status_code=201)
async def import_activity(file: UploadFile = File(...)) -> dict:
    """A Garmin export shared into the app. Parsed here, where the good libraries live."""
    suffix = safe_suffix(file.filename, ALLOWED_ACTIVITY)
    staged = DATA / "_activity_import" / f"{new_id('run-')}{suffix}"
    await store_upload(file, staged)

    result = subprocess.run(
        [sys.executable, str(ROOT / "hub" / "scripts" / "parse_activity.py"),
         str(staged), "--log"],
        capture_output=True, text=True,
    )
    if result.returncode != 0:
        raise HTTPException(400, f"could not parse {file.filename}: {result.stderr.strip()}")
    return json.loads(result.stdout)


# ---------------------------------------------------------------- history & app

@app.get("/log/{domain}", dependencies=[Depends(auth)])
def get_log(domain: str, month: str | None = None) -> JSONResponse:
    """Whole-month history, so a reinstalled app can rebuild itself from the hub."""
    if domain not in ("diet", "training", "body"):
        raise HTTPException(404, "unknown domain")
    month = month or datetime.now().astimezone().strftime("%Y-%m")
    path = LOG / domain / f"{month}.jsonl"
    if not path.exists():
        return JSONResponse({"domain": domain, "month": month, "records": []})
    records = [json.loads(l) for l in path.read_text(encoding="utf-8").splitlines() if l.strip()]
    return JSONResponse({"domain": domain, "month": month, "records": records})


@app.get("/media/{year}/{month}/{name}", dependencies=[Depends(auth)])
def get_media(year: str, month: str, name: str) -> FileResponse:
    path = (MEDIA / year / month / name).resolve()
    if not path.is_file() or MEDIA.resolve() not in path.parents:
        raise HTTPException(404, "not found")
    return FileResponse(path)


@app.get("/app.apk")
def get_apk() -> FileResponse:
    """Serve the current build so updating the phone is one tap.

    Deliberately unauthenticated: an APK is not a secret, and requiring the token to
    install the app that stores the token is a chicken-and-egg problem.

    Prefers the arm64 split — every Android phone made in the last decade is arm64, and
    the split build is 19 MB against the universal APK's 53 MB. The others are fallbacks
    in build order of preference.
    """
    apk_dir = ROOT / "app" / "build" / "app" / "outputs" / "flutter-apk"
    for name in ("app-arm64-v8a-release.apk", "app-release.apk",
                 "app-armeabi-v7a-release.apk"):
        apk = apk_dir / name
        if apk.exists():
            return FileResponse(apk,
                                media_type="application/vnd.android.package-archive",
                                filename="fitness.apk")
    raise HTTPException(404, "no build yet — run: flutter build apk --release "
                             "--split-per-abi")


ensure_dirs()

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8787)
