# Routing (Layer 1)

Find the request below, load only the stage named, and follow its `CONTEXT.md`.

| The request | Stage | Contract |
|---|---|---|
| Process the inbox / a meal arrived from the phone | `01_intake` → `02_estimate` | run both, in order |
| Estimate calories and macros for a prepared meal | `02_estimate` | `stages/02_estimate/CONTEXT.md` |
| Octavio corrected an estimate on his phone | `04_commit` | `stages/04_commit/CONTEXT.md` |
| Write the weekly report | `10_weekly_review` | `stages/10_weekly_review/CONTEXT.md` |
| Add a product to the food library | `04_commit` §Promote | `stages/04_commit/CONTEXT.md` |

## The normal run

`hub/run_pipeline.sh` invokes you when `data/inbox/` is not empty. Process **every**
folder in the inbox, one at a time:

```
data/inbox/meal_<id>/  →  01_intake  →  02_estimate  →  data/outbox/meal_<id>.estimate.json
```

Stage 03 is the review gate and **you do not run it** — it happens on Octavio's phone.
Stage 04 runs later, when the phone posts back a confirmation.

## Shared resources (Layer 3, stable across runs)

- `_config/profile.md` — who he is, what he is training for
- `_config/targets.md` — daily kcal and macro targets
- `_config/conventions.md` — units, rounding, confidence scale, **the output JSON schema**
- `references/estimation-rules.md` — how to estimate *his* food
- `references/foods/INDEX.md` — the routing file for his food library. Read this first,
  then open only the product files it points you to. Never load the whole library.

## Scripts (no AI needed — call, don't reimplement)

`.venv/bin/python hub/scripts/build_index.py` · `resize_images.py` · `append_log.py` ·
`parse_activity.py` · `estimate_vo2.py` · `backup.py`
