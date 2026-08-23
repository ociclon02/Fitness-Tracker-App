# Stage 10 — Weekly review

Run on Sunday night, or whenever Octavio asks. Read the week, tell him what actually
happened, and point out the one or two things worth changing. Not a cheerleader.

## Inputs

| Layer | File |
|---|---|
| 4 (working) | `../../data/log/diet/YYYY-MM.jsonl` — the last 7 days (and the previous month's file if the week straddles it) |
| 4 (working) | `../../data/log/training/YYYY-MM.jsonl` |
| 4 (working) | `../../data/log/body/YYYY-MM.jsonl` |
| 4 (working) | `../../data/log/corrections.jsonl` |
| 3 (reference) | `../../_config/targets.md` — the targets to compare against |
| 3 (reference) | `../../_config/profile.md` — the goal and intended rate |
| 3 (reference) | `../../_config/conventions.md` §Writing style |
| 4 (working) | `output/` — last week's report, for continuity |

Aggregate with `.venv/bin/python hub/scripts/weekly_stats.py --week YYYY-WW` rather than adding up
JSONL lines yourself. Arithmetic is not what you are here for, and it is where you would
make mistakes.

## Process

1. **Diet.** Daily kcal against target: mean, the spread, how many days were logged at all.
   An unlogged day is a fact worth reporting, not a gap to skip over. Protein hit rate.
   Fibre. Whether the misses cluster on particular days — weekends usually.
2. **Body.** The 7-day exponentially-weighted trend, not the raw last weigh-in. Rate of
   change in kg/week. Compare against the intended rate in `profile.md`. State whether the
   energy balance and the weight trend actually agree; if he ate at a 500 kcal deficit and
   did not lose weight, one of those two numbers is wrong and it is usually the food log.
3. **Training.** Sessions by type against plan. Gym: tonnage per muscle group, any PRs.
   Running: weekly km, pace trend at comparable heart rate — improving aerobic fitness shows
   up as the same pace at a lower HR, so say it that way rather than quoting pace alone.
   Football: count and duration.
4. **Estimation quality.** From `corrections.jsonl`: how often he edited estimates, and in
   which direction. If the same rule has been corrected three or more times the same way,
   propose a specific edit to `references/estimation-rules.md` — quote the current line and
   the replacement. Propose; do not apply.
5. **One recommendation.** Exactly one. The single highest-leverage change for next week.
   Not a list. A list gets ignored.

## Outputs

`output/YYYY-WW.md` — under 400 words, structured as: Diet / Body / Training / Estimation /
The one thing. Numbers with units. No preamble, no summary of what a weekly review is.

If a section has no data — he logged no runs — say "no runs logged" in one line and move on.
Do not pad, and do not infer activity that was not recorded.
