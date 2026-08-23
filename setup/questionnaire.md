# Workspace setup

Answer these once. They fill `_config/profile.md`, `_config/targets.md`,
`references/foods/portions.md` and seed `references/foods/products/`. Everything here is
Layer 3 — the factory. Get it roughly right now; it is refined from real data later.

Anything left blank stays a `<!-- TODO -->` and the estimate stage will widen its
uncertainty rather than invent a value.

## 1. Body and profile

- Sex, age, height (cm), current weight (kg)
- Goal: cut, maintain, or lean bulk? Target weight, and by when?
- Do you have a recent body fat % — from calipers, a smart scale, or a DEXA?

## 2. Training week

- Gym: how many sessions, and what split?
- Running: how many, typical distance, and are you training for a race?
- Football: sessions per week, plus matches? How long is a session?
- Your job: desk-bound, on your feet, or physical?

## 3. Diet shape

- How many meals a day, and roughly when?
- Who cooks — you, someone else, or mostly bought?
- Do you use an oil bottle or a sprayer? *(This single answer changes every fried-food
  estimate by 70 kcal. It matters more than anything else on this page.)*
- How often do you eat out or order in?
- Allergies, intolerances, or anything you don't eat?
- Which supermarket do you shop at most?
- Which country's labels are on your food? *(Confirms kcal-vs-kJ, salt-vs-sodium, and
  whether carbohydrate on the label already includes fibre.)*

## 4. Portions — the ten minutes with the best return

Weigh these once, on the kitchen scale, and `references/foods/portions.md` is correct
forever. Guessed portions are the largest recurring error in any food log.

- Your normal serving of dry rice, and of dry pasta
- One slice of your usual bread
- Your usual chicken breast (raw)
- A "glug" of olive oil, poured how you normally pour it, into the pan on the scale
- A spoon of peanut butter, a handful of nuts, a scoop of your protein powder
- Your dinner plate's diameter in cm, and your usual bowl filled to the rim in ml

## 5. Your staple products

The whole point of this workspace. List the 20–30 things you buy most weeks — yoghurts,
breads, protein powder, oats, cheeses, sauces, snack bars, milk.

The fastest way: photograph the nutrition panel of each, drop the photos in
`data/inbox/_products/`, and one run of the pipeline writes every file. Otherwise just
name them here and they get added the first time you eat them.

## 6. Targets

Derived from 1–3 unless you already have numbers you trust. The calculation used is
Mifflin-St Jeor for BMR, times an activity multiplier from your training week, plus or
minus the deficit implied by your goal rate — 1 kg of body fat ≈ 7700 kcal, so 0.5 kg/week
means a ~550 kcal daily deficit.

Protein is set first and defended: **1.6–2.2 g per kg of body weight**, toward the top of
that range while cutting, because it is what protects muscle in a deficit. Fat gets a floor
of about 0.8 g/kg for hormonal function. Carbohydrate takes whatever energy is left, which
is also the lever to raise on football and long-run days.
