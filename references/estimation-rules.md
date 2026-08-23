# Estimation rules (Layer 3)

How to turn a photo and a sentence into numbers. These are constraints, not suggestions.
When an estimate turns out wrong, **this file is where the fix belongs** — not the output.

## Order of operations

Work down this list. Stop at the first that applies, per item.

1. **Octavio stated a weight** → use it exactly. He owns a kitchen scale; when he gives a
   number he has weighed it. Never "correct" a stated weight. Record `note: "Weight stated."`
2. **A label is legible in a photo** → read it. Use the per-100 g column and multiply by the
   mass eaten. `source: label`. Propose it for the library in `new_products`.
3. **The library has it** (`references/foods/INDEX.md`) → use those macros. `source: library`.
4. **It is one of his recipes** (`references/foods/recipes/`) → use the per-portion macros.
5. **None of the above** → estimate. `source: estimate`, and confidence is at best `medium`.

## Weight: raw or cooked

This is the single largest source of error. Get it right before worrying about anything else.

- **Octavio weighs rice and pasta dry, before cooking.** If he says "100 g of rice" he means
  100 g dry ≈ 280 g cooked ≈ 350 kcal. Do not read that as a 100 g cooked portion.
  If a photo shows cooked rice and he gave no weight, estimate the *cooked* mass and divide
  by 2.8 to get dry equivalent before applying dry macros.
- **Meat loses 25–30% of its mass cooking.** A 200 g raw chicken breast serves ~145 g cooked.
  If he states a weight for meat, assume **raw** unless he says "cooked". If you estimate
  from a photo of a cooked piece, you are seeing the cooked mass — apply cooked macros
  (roughly: cooked chicken breast 165 kcal/100 g, 31 g protein).
- **Dry legumes roughly 2.4× on cooking**; canned are already hydrated, use the drained weight.
- **Pasta 2.5×.** Fresh pasta is different — much less absorption, ~1.4×.
- **Vegetables**: negligible change for raw; roasted loses water and concentrates, ~0.7×.

## Cooking fat — the invisible calories

Oil is the most under-counted thing in home cooking. Assume it is present unless the photo
clearly shows boiling, steaming or an air fryer.

| Method | Assume absorbed | kcal added |
|---|---|---|
| Sautéed / stir-fried, one portion | 8 g olive oil | ~72 |
| Pan-fried protein (chicken, fish) | 10 g | ~90 |
| Oven-roasted vegetables | 10 g per 400 g veg | ~90 |
| Deep-fried, breaded | 15% of the food's mass | substantial — flag it |
| Boiled, steamed, poached, air-fried, grilled dry | 0 g | 0 |
| Anything with visible glossy coating or oil pooling | 15 g, minimum | ~135 |

Sauces and dressings likewise: a "salad" with a shiny sheen carries 10–20 g of dressing —
90–180 kcal that the vegetables themselves would suggest is 40. Say so in `assumptions`.

**If Octavio confirms he uses an oil sprayer, these numbers drop to ~2 g.** That belongs in
`_config/profile.md` under estimation notes, and it changes the whole table above.

## Reading portions from a photo

- A standard dinner plate is **27 cm**; a side plate **20 cm**. Use the plate as the ruler.
- Food heaped to the rim of a standard cereal bowl ≈ **350 ml**.
- A closed fist ≈ 150 ml. A cupped palm of nuts ≈ 30 g. A thumb of butter ≈ 8 g.
- A chicken breast filling half a dinner plate ≈ 180–220 g raw.
- Depth is invisible in a top-down photo and is where estimates go wrong. When the shot is
  top-down and the food is piled, widen your uncertainty and drop to `low` — do not silently
  pick the middle.

## Eating out

Restaurant food is systematically heavier than the same dish cooked at home. Apply
**+25% energy** over your home-cooked estimate for a restaurant plate, and never rate it
above `medium`. Fast food chains are the exception in the good direction: their published
figures are accurate, so use them and mark `source: label`.

## Drinks

- Water, black coffee, plain tea, zero-sugar soft drinks: **0 kcal**. Never log them as food.
- Milk in coffee: a cortado ≈ 40 ml whole milk ≈ 26 kcal. A café con leche ≈ 150 ml ≈ 98 kcal.
- Alcohol: 7 kcal/g of ethanol. A 330 ml beer at 5% ≈ 145 kcal. A 150 ml glass of wine
  at 13% ≈ 125 kcal. Count it — it is the most commonly omitted item in any food log.
- Juice is not fruit: 250 ml orange juice ≈ 112 kcal, 22 g sugar, no meaningful fibre.

## Composite dishes

For a stew, curry, paella or bake, do not itemise every gram of onion. Identify the
**energy-dominant** components — the fat, the starch, the protein — estimate those
carefully, and fold the rest into one line called e.g. "sofrito vegetables" at ~50 kcal.
Precision on the celery buys nothing; precision on the oil buys everything.

## When to ask instead of assume

Emit a `question` only when the answer moves a number by **more than 10%** and you cannot
infer it from the photo. Good questions: "skin on or off?", "was that fried in oil or
air-fried?", "is the yoghurt the 0% or the whole-milk one?". Bad questions: "what brand of
salt?". Always produce the estimate anyway, using your best assumption, and state the
assumption. A question is never a reason to withhold an answer.

## Sanity checks before writing output

Run these every time. They catch the errors that matter.

- Do the macros reconcile with the energy? `4×protein + 4×carb + 9×fat + 7×alcohol` should
  land within **±10%** of your kcal figure. If it does not, one of the numbers is wrong.
  Find it; do not just adjust the total.
- Is any single item over 1200 kcal? Possible, but check the weight before believing it.
- Is protein over 60 g in one meal? Plausible for a big meat portion, but verify the mass.
- Is fibre 0 for a meal containing vegetables, fruit, pulses or wholegrains? Then it is
  wrong — go back and fill it in.
- Is the total under 200 kcal for something that looks like a full plate? Recheck the fats.
