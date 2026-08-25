---
# Machine-readable profile. Scripts read this block; the prose below is for you and Claude.
# null means "not known yet" — scripts widen their uncertainty or decline to answer,
# rather than substituting a default person.
status: unfilled
sex: null              # male | female — used by the BMR formula
age: null              # years
height_cm: null
weight_kg: null        # seeded here; thereafter read from data/log/body/
goal: null             # cut | maintain | bulk
target_weight_kg: null
target_rate_kg_per_week: null   # negative when cutting
hr_max: null           # measured if you have it; else left null and age-predicted
hr_rest: null          # morning resting heart rate
body_fat_pct: null
activity_multiplier: null       # derived from the training week, see targets.md
oil_delivery: null     # bottle | sprayer  <- changes every fried-food estimate
country: null          # whose nutrition labels are on your food
supermarket: null
---

# Profile (Layer 3)

> **STATUS: NOT YET FILLED IN.** Work through `setup/questionnaire.md`. Until `status`
> reads `filled`, the estimate stage treats energy-need calculations as unavailable and
> says so, rather than assuming a default person.

## Goal

<!-- TODO: what you're actually training for, in a sentence. Not "get fit" — something
     you'd know you'd achieved. -->

## Training week

- Gym: <!-- TODO --> sessions/week, split: <!-- TODO -->
- Running: <!-- TODO --> sessions/week, typical <!-- TODO --> km
- Football: <!-- TODO --> sessions/week with the squad, matches: <!-- TODO -->
- Job activity: <!-- TODO: desk / on feet / physical -->

## Dietary constraints

- Allergies / intolerances: <!-- TODO -->
- Doesn't eat: <!-- TODO -->
- Meals per day: <!-- TODO -->
- Who cooks: <!-- TODO -->
- Eats out: <!-- TODO --> times/week

## Notes for estimation

<!-- Anything that systematically shifts his numbers. These are read by stage 02 and
     they override the generic tables in references/estimation-rules.md. Examples:
       "Uses an oil sprayer — assume 2 g per pan, not 10 g."
       "Always weighs rice and pasta dry."
       "Coffee is always solo — never add calories for it." -->
