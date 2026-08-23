# Stage 04 — Commit

Octavio confirmed a meal on his phone. Turn the proposal into a permanent record, and grow
the library so the next estimate is better.

## Inputs

- Layer 4 (working): `../../data/inbox/_confirmed/meal_<id>.confirm.json` — posted by the app,
  containing the final items after his edits, plus `edited: bool` and any answers to questions
- Layer 4 (working): `../02_estimate/output/meal_<id>.estimate.json` — what was proposed
- Layer 3 (reference): `../../_config/conventions.md` §Log record schemas

## Process

1. Recompute `totals` from the confirmed items. His edit changed grams; the macros must be
   rescaled and re-summed. Never carry the old totals forward.
2. Build the diet log record: the confirmed estimate plus `confirmed_at`, `edited`,
   `meal_slot`, and `photos` (their final paths under `data/media/`). If `edited` is true,
   attach `estimate_original` — the pre-edit items — so the miss stays visible to stage 10.
3. Append it: `.venv/bin/python hub/scripts/append_log.py diet <record.json>`. The script owns
   file locking and month-file selection. Do not append by hand.
4. Move the photos from `data/inbox/meal_<id>/` to `data/media/YYYY/MM/`, then delete the
   inbox folder and the outbox estimate. The inbox is a queue, not an archive.

## Promote — growing the library

5. For each entry in `new_products` that Octavio accepted, write
   `references/foods/products/<slug>-<brand-slug>.md` in the format given in
   `references/foods/CONTEXT.md`. Set `verified` to today and `source: packaging photo`.
   If the file already exists, do not overwrite it — compare, and if the numbers differ,
   note the discrepancy in the file body rather than silently replacing verified data.
6. Run `.venv/bin/python hub/scripts/build_index.py` to regenerate `references/foods/INDEX.md`.

## Learn — only when the evidence is clear

7. If Octavio's edit contradicts a rule in `references/estimation-rules.md`, **do not change
   the rule on a single data point.** Append one line to `data/log/corrections.jsonl`:
   `{"date", "meal_id", "item", "rule", "estimated", "corrected", "delta_pct"}`.
   Stage 10 looks for the same correction recurring three times before proposing a rule
   change, and even then Octavio approves it. One meal is noise; three is a pattern.

## Outputs

- A new line in `data/log/diet/YYYY-MM.jsonl`
- Photos filed under `data/media/`
- Possibly new product files, and a regenerated `INDEX.md`
- Possibly a line in `data/log/corrections.jsonl`
- `output/meal_<id>.committed.json` — a short receipt: what was written where

## Verify

- Is the record valid JSON on exactly one line, with all eight macro fields present?
- Does the month file it landed in match `confirmed_at`?
- Is the inbox folder gone, and are the photos where the record says they are?
- Committing the same `meal_id` twice must not produce two log lines. `append_log.py`
  refuses duplicate ids — trust it, and treat a refusal as success, not an error.
