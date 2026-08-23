# Stage 02 — Estimate

Look at the photos, read what Octavio wrote, and produce calories and macros. This is the
one stage that needs real judgement and the only reason this workspace uses AI at all.

## Inputs

| Layer | File | Why |
|---|---|---|
| 4 (working) | `../01_intake/output/meal_<id>.intake.json` | the normalised meal |
| 4 (working) | `../../data/inbox/meal_<id>/photo_*.jpg` | **look at these** |
| 3 (reference) | `../../references/foods/INDEX.md` | check the library first |
| 3 (reference) | matching files under `../../references/foods/products/` and `recipes/` | only the ones INDEX points to |
| 3 (reference) | `../../references/estimation-rules.md` | raw vs cooked, oil, portions |
| 3 (reference) | `../../references/foods/portions.md` | what his "plate of rice" weighs |
| 3 (reference) | `../../_config/conventions.md` | units, rounding, confidence, **schema** |

Do **not** load `_config/targets.md` here. Knowing his calorie target while estimating is
how a number gets nudged toward the target. Stage 02 does not know what he is aiming for,
and that is deliberate.

Do **not** load the whole food library. INDEX.md first, then only what matches.

## Process

1. Read the intake file. Note `stated_weights_g` — those are measured and are not yours to
   revise.
2. Look at every photo properly before writing anything. Identify each distinct food.
   Packaging in shot means a label to read: read it, including the per-100 g column.
3. For each item, work down the order of operations in `estimation-rules.md` §Order of
   operations. Record honestly which rung you landed on, in `source`.
4. Apply the raw-vs-cooked rule and the cooking-fat table. Most errors live here.
5. If `eaten_out` is true, apply §Eating out and cap confidence at `medium`.
6. Sum the items into `totals`. Run every check in §Sanity checks. If the macro-energy
   reconciliation is off by more than 10%, find the bad number and fix it — do not paper
   over it by adjusting the total.
7. Set meal confidence to the **lowest** item confidence.
8. Write `assumptions` for everything you decided that Octavio cannot see in the photo.
   Write at most 2 `questions`, and only where the answer moves a number by >10%.
9. If a legible label in a photo is not already in the library, add an entry to
   `new_products`. Copy the numbers off the label; never from memory of the brand.

## Outputs

- `output/meal_<id>.estimate.json` — exactly the schema in `_config/conventions.md`
- Copy the same file to `../../data/outbox/meal_<id>.estimate.json` for the phone to collect

Nothing here touches `data/log/`. These numbers are a proposal. They become a record only
after Octavio confirms them on his phone, in stage 04.

## Verify before you finish

- Does every item have a `source`, and is it true?
- Does `totals` equal the sum of `items`, recomputed rather than estimated?
- Do the macros reconcile with the energy within 10%?
- Is any stated weight from `stated_weights_g` reproduced exactly?
- Would Octavio, reading `assumptions`, be able to tell you which assumption was wrong?
  If not, the assumptions are too vague to be useful.
