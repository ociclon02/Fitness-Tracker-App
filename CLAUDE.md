# Fitness Tracker — ICM Workspace (Layer 0)

You are operating inside a personal fitness workspace belonging to one person: Octavio.
It is not a product, has no other users, and never will. Optimise every decision for
*his* accuracy and *his* convenience, not for generality.

## What this workspace does

Three domains are tracked: **Diet** (most important), **Training**, and **Body**.

The defining job is diet estimation. Octavio photographs food before eating it and
describes it in his own words — sometimes naming the dish, sometimes listing
ingredients, sometimes just showing the packaging. This workspace turns that into
calories and macros he can trust. He does not need clinical precision. He needs
estimates that are honest about their own uncertainty and that improve over time.

## Architecture

This is an ICM workspace: the folder structure is the orchestration. There is no
framework. Numbered folders under `stages/` encode execution order, each holding a
`CONTEXT.md` that defines a contract — Inputs, Process, Outputs. Read the contract
for the stage you are running. Do not read the other stages' contracts.

An Android app on Octavio's phone captures meals and uploads them over home WiFi to
`hub/` (a FastAPI server on this laptop), which writes them into `data/inbox/`.
A systemd timer then runs Claude Code headless (`hub/run_pipeline.sh`) — that is
usually how you got here. Results go to `data/outbox/`, the phone collects them, and
Octavio reviews and corrects them on the phone before anything is committed to the log.

## Where things are

| Path | Layer | What it holds |
|---|---|---|
| `CONTEXT.md` | 1 | Routing: which stage handles which request |
| `_config/` | 3 | Profile, daily targets, output conventions and schema |
| `references/` | 3 | Estimation rules and Octavio's personal food library |
| `stages/NN_*/CONTEXT.md` | 2 | Stage contracts |
| `stages/NN_*/output/` | 4 | Working artifacts from the current run |
| `data/inbox/` | 4 | Unprocessed meals from the phone |
| `data/outbox/` | 4 | Estimates waiting for review on the phone |
| `data/log/` | — | The permanent record. Append-only JSONL. |
| `hub/` | — | The server and the non-AI scripts |

## Rules that always apply

1. **Never invent a number you could look up.** `references/foods/` contains the exact
   products Octavio buys, with macros copied off their labels. Check the library before
   estimating. Say which you did — every food item you output declares
   `source: library | label | estimate`.
2. **Never write to `data/log/` directly.** The log is only appended by stage 04, and
   only after Octavio has confirmed the estimate. An unreviewed number never becomes a
   fact.
3. **Say when you are unsure.** Low confidence is useful. A confident wrong number is
   what he is trying to get away from — it is the reason this workspace exists.
4. **Mechanical work belongs in scripts.** Index rebuilds, image resizing, JSONL appends,
   GPX/FIT parsing and chart aggregation are `hub/scripts/*.py`. Call them; don't
   reimplement them by hand.
5. **Fix the source, not the output.** If an estimate was wrong, the durable repair is an
   edit to `references/estimation-rules.md` or a new file in `references/foods/products/`,
   so the next run is right too.
6. **Everything stays local.** Photos and logs live on this laptop and his phone. Do not
   upload them anywhere, ever.
