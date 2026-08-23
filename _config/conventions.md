# Conventions (Layer 3)

Internalise these as constraints. They apply to every stage that produces numbers.

## Units and rounding

| Quantity | Unit | Rounding |
|---|---|---|
| Energy | kcal (never kJ) | whole number |
| Protein, carbohydrate, fat, fibre, sugar, saturated fat | grams | 1 decimal |
| Salt | grams | 2 decimals |
| Food mass | grams | whole number |
| Body mass | kilograms | 1 decimal |
| Distance | kilometres | 2 decimals |
| Pace | mm:ss per km | whole seconds |

Carbohydrate is **total carbohydrate excluding fibre** — the European label convention,
which is what Octavio's packaging uses. Do not use the US "total carbohydrate includes
fibre" convention; it would inflate every carb number he reads off a packet.

`sugar_g` and `sat_fat_g` are subsets of `carb_g` and `fat_g` respectively. They are
reported additionally, never added on top.

Salt, not sodium. Labels here state salt. If a source gives sodium, convert:
`salt_g = sodium_g × 2.5`.

## Confidence scale

Applied per item and to the meal as a whole. The meal's confidence is the **lowest** of
its items, not an average — one wild guess makes the whole total a guess.

| Level | Means | Typical cause |
|---|---|---|
| `high` | within ~5% | read off a label, or matched a library product with a stated weight |
| `medium` | within ~15% | known dish, weight estimated from the photo or stated by Octavio |
| `low` | could be 30%+ out | restaurant food, hidden fats, unclear photo, unknown recipe |

Never report `high` for anything cooked by someone else. Restaurants use more oil,
butter and sugar than any recipe suggests.

## The estimate JSON schema

Written by stage 02 to `data/outbox/meal_<id>.estimate.json`. This is a contract — the
Android app parses it. Do not add, rename or drop fields.

```json
{
  "meal_id": "20260822-1930-a3f9",
  "schema": 1,
  "estimated_at": "2026-08-22T19:34:11+02:00",
  "confidence": "medium",
  "items": [
    {
      "name": "Skyr natural",
      "source": "library",
      "library_ref": "products/skyr-natural-mercadona.md",
      "grams": 250,
      "kcal": 158,
      "protein_g": 26.3, "carb_g": 10.0, "fat_g": 0.5,
      "fibre_g": 0.0, "sugar_g": 10.0, "sat_fat_g": 0.3, "salt_g": 0.25,
      "confidence": "high",
      "note": "Weight stated by Octavio."
    }
  ],
  "totals": {
    "kcal": 158,
    "protein_g": 26.3, "carb_g": 10.0, "fat_g": 0.5,
    "fibre_g": 0.0, "sugar_g": 10.0, "sat_fat_g": 0.3, "salt_g": 0.25
  },
  "assumptions": ["Pan-fried: added ~8 g olive oil not visible in the photo."],
  "questions": ["Was the chicken skin-on?"],
  "new_products": [
    {
      "suggested_path": "products/pan-integral-bimbo.md",
      "name": "Pan integral",
      "brand": "Bimbo",
      "per_100g": {"kcal": 247, "protein_g": 11.0, "carb_g": 38.0, "fat_g": 3.6,
                   "fibre_g": 6.5, "sugar_g": 4.1, "sat_fat_g": 0.7, "salt_g": 1.0},
      "reason": "Label was legible in photo_2.jpg and this product is not in the library."
    }
  ]
}
```

### Field rules

- `source` — `library` (matched a file in `references/foods/`), `label` (read off packaging
  in the photo), or `estimate` (neither; you judged it). Mandatory, and it must be true.
  This field is how Octavio knows which numbers to trust.
- `library_ref` — path relative to `references/foods/`. Present only when `source: library`.
- `grams` — the **edible mass as eaten**. See `references/estimation-rules.md` for raw vs
  cooked. If Octavio stated a weight, use it exactly and say so in `note`.
- `totals` — the arithmetic sum of `items`. Recompute it; never estimate the total directly.
- `assumptions` — every judgement that moved a number and that Octavio could not see in the
  photo. Cooking fat, sauces, sugar in a marinade. Plain sentences. This is the field that
  makes a wrong estimate diagnosable instead of just wrong.
- `questions` — at most 2. Only ask what would actually change a number by more than ~10%.
  Estimate anyway; a question never blocks an answer.
- `new_products` — only when a label was genuinely readable in a photo. Never fabricate a
  label from knowledge of the brand. Empty array if none.

## Log record schemas

Append-only JSONL, one object per line, in `data/log/<domain>/YYYY-MM.jsonl`. Written only
by `hub/scripts/append_log.py`, only after Octavio confirms.

- **diet** — the confirmed estimate plus `confirmed_at`, `edited: bool`, `photos: []`, and
  `meal_slot: breakfast|lunch|dinner|snack`. If he edited an item's grams, keep the original
  under `estimate_original` — that difference is the training signal for improving the rules.
- **training** — `{date, type: gym|run|football, duration_min, ...type-specific, notes, rpe}`
- **body** — `{date, weight_kg, body_fat_pct?, measurements?: {...}, note?}`

## Writing style for anything Octavio reads

Short. Concrete. No encouragement, no "great job", no emoji. If the week went badly, say
what slipped and by how much. He is using this to make decisions, not to feel supported.
