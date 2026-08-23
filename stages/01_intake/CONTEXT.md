# Stage 01 — Intake

Normalise one raw drop from the phone into a working artifact the estimate stage can read.
Cheap, mechanical, no judgement about food. **Do not estimate anything here.**

## Inputs

- Layer 4 (working): `../../data/inbox/meal_<id>/meal.json` — what the app posted
- Layer 4 (working): `../../data/inbox/meal_<id>/photo_*.jpg`
- Layer 3 (reference): `../../_config/conventions.md` §Units — for the timestamp format

## Process

1. Run `.venv/bin/python hub/scripts/resize_images.py data/inbox/meal_<id>` — downscales every photo
   to 1568 px on the long edge and strips EXIF GPS. Skip photos it reports as already done.
2. Validate `meal.json`. It must carry `meal_id`, `captured_at` (ISO 8601 with offset),
   `meal_slot`, and `description`. If `meal_slot` is missing, infer it from the local time
   of `captured_at`: before 11:30 breakfast, 11:30–16:30 lunch, 16:30–22:30 dinner,
   otherwise snack. Note that you inferred it.
3. If a photo is unreadable — corrupt, black, or so blurred that no food is identifiable —
   record that in `blocked_photos`. Do not discard the meal; a description alone is still
   enough to estimate from.
4. If `description` is empty **and** every photo is unreadable, the meal cannot be
   processed. Write `status: "unprocessable"` with a reason and stop. `run_pipeline.sh`
   moves it to `data/inbox/_failed/` for Octavio to look at.

## Outputs

`output/meal_<id>.intake.json`:

```json
{
  "meal_id": "20260822-1930-a3f9",
  "status": "ready",
  "captured_at": "2026-08-22T19:30:04+02:00",
  "meal_slot": "dinner",
  "meal_slot_inferred": false,
  "description": "chicken thighs about 200g with rice, fried in the pan",
  "stated_weights_g": {"chicken thighs": 200},
  "photos": ["photo_1.jpg", "photo_2.jpg"],
  "blocked_photos": [],
  "eaten_out": false
}
```

`stated_weights_g` is the one piece of real parsing here: pull every weight Octavio wrote in
his description and attach it to the food he wrote it next to. These are measured values and
stage 02 is required to honour them exactly, so extracting them correctly matters more than
anything else in this stage.

Set `eaten_out: true` if the description mentions a restaurant, bar, takeaway, or a named
chain — it changes which rules stage 02 applies.
