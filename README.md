# Fitness Tracker

A personal fitness workspace: diet, training and body, for one person. Built as an
[ICM](https://arxiv.org/abs/2603.16021) workspace — the folder structure is the orchestration, plain files are the
interface between stages, and every intermediate output is something you can open and edit.

## How the AI part works

There is no API key and no per-meal cost. Claude Code on this laptop is already
authenticated with the Claude.ai account; `hub/run_pipeline.sh` invokes it headless
(`claude -p`) on a timer. The phone captures meals; the laptop estimates them.

```
phone ──POST /meals──▶ hub (FastAPI :8787) ──▶ data/inbox/
                                                   │
                                       systemd timer, every 10 min
                                                   ▼
                                       claude -p  (your subscription)
                                     reads stages/*/CONTEXT.md
                                                   ▼
phone ◀──GET /estimates── data/outbox/ ──review on phone──▶ data/log/
```

## Layout

| Path | What it is |
|---|---|
| `CLAUDE.md` | Layer 0 — workspace identity |
| `CONTEXT.md` | Layer 1 — routing |
| `_config/` | Layer 3 — profile, targets, units and the estimate schema |
| `references/` | Layer 3 — estimation rules and **your** food library |
| `stages/` | Layer 2 — the stage contracts, numbered in execution order |
| `data/` | Layer 4 — the queue, and the permanent log as JSONL |
| `hub/` | The server and the scripts that do the non-AI work |
| `app/` | The Android app |

## Running it

```bash
hub/install-services.sh          # hub + pipeline timer + nightly backup, as user services
hub/serve.sh                     # or just the server, in the foreground
./run-now.sh                     # process the queue right now
.venv/bin/pytest tests/ -q       # 33 tests, under a second
```

The hub prints its token on first run. That token goes into the app once.

## Where the numbers come from

Every food item in every estimate declares its `source`:

- `library` — matched a file in `references/foods/products/`, macros from a label you photographed
- `label` — read off packaging visible in the photo
- `estimate` — neither; judged from the photo and your description

If an estimate is wrong, the durable fix is an edit to `references/estimation-rules.md` or
a new product file — not an edit to the output. Fix the source and every future run is right.

## Setup

Work through [`setup/questionnaire.md`](setup/questionnaire.md). The ten minutes spent
weighing your usual portions is the highest-value part.
