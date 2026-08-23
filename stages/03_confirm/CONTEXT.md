# Stage 03 — Review gate (human)

**You do not run this stage.** It exists as a folder so the pipeline's shape is honest:
there is a human review point here, and it is the most important step in the workspace.

The edit surface is the Android app's review screen, not a file on this laptop. Octavio
sees the estimate, the assumptions, and any questions; he adjusts grams per item and
watches the macros rescale; he confirms.

## What the app must show him

- Per item: name, grams, kcal, macros, and the `source` badge — `library` / `label` /
  `estimate` — so he can see instantly which numbers were known and which were guessed.
- The meal `confidence`, prominently. A `low` badge means "check this one".
- Every line of `assumptions`. This is where a wrong estimate becomes visible: he reads
  "added ~10 g olive oil" and knows immediately that he air-fried it.
- Any `questions`, as a quick answer field.
- `new_products`, as an offer: "add Pan integral (Bimbo) to my foods?"

## What he can change

Grams per item, which rescales that item's macros proportionally. Item name. Delete an
item. Add an item by searching the library. Answer a question. Nothing else — he is not
expected to hand-edit protein grams.

## Why it is built this way

Every ICM stage output is an edit surface, and the correction has to be cheaper than the
mistake. If reviewing a meal takes more than about ten seconds he will stop doing it, and
an unreviewed log is worse than no log because it looks trustworthy. The app therefore
opens on the estimate with a single confirm button, and editing is optional.

## What happens to his edits

They are the training signal. When he changes an item's grams, stage 04 keeps the original
under `estimate_original`. Stage 10 reads those differences weekly: a rule that is
consistently wrong in the same direction is a rule to rewrite in
`references/estimation-rules.md`. That is the loop that makes this get better with use.

## The confirm payload — what the app must POST

`POST /meals/{id}/confirm`. These rules were written after a test run where a deliberately
malformed payload under-counted a dinner by 144 kcal, and stage 04 caught it.

```json
{
  "items": [ ...the final items, after his edits... ],
  "edited": true,
  "meal_slot": "dinner",
  "answers": {"Were the thighs skin-on?": "no, skinless"},
  "estimate_original": [ ...the items EXACTLY as stage 02 proposed them... ]
}
```

1. **`estimate_original` must be the untouched pre-edit items.** Not a copy of the edited
   list. It is the only record of what was originally guessed, and stage 10 reads the
   difference to find rules that need rewriting. Posting the edited items here destroys
   the signal silently — everything still validates, it just learns nothing.
2. **Rescale macros locally when grams change.** The app scales an item's eight macro
   fields by `new_grams / old_grams` so the totals move under his finger while he drags.
   Do not post edited grams with the original macros attached; stage 04 will catch the
   inconsistency and rescale, but it should never have to.
3. **`edited` must be true if any item changed** — grams, name, added or deleted. Stage 10
   counts these to measure whether estimates are getting better.
