#!/usr/bin/env bash
#
# Wake Claude Code to process whatever the phone has queued.
#
# This is the only place the AI is invoked. It runs as Octavio, authenticated by the
# OAuth login already on this machine — no API key, billed to the Claude subscription.
#
# Invoked by the systemd timer every 10 minutes, and by ./run-now.sh by hand. It exits
# in a few milliseconds when there is nothing to do, so a frequent timer costs nothing.
#
# Exit codes:  0 nothing to do, or success   1 claude failed   2 already running

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

LOG="data/pipeline.log"
LOCK="data/.pipeline.lock"
mkdir -p data data/inbox data/outbox

log() { printf '%s  %s\n' "$(date --iso-8601=seconds)" "$*" >> "$LOG"; }

# --- is there anything to do? --------------------------------------------------------
# A meal is pending only until its estimate exists. Meals stay in the inbox after
# estimation — they are not removed until stage 04 commits them, which happens after
# Octavio confirms on his phone — so without this check the timer would re-estimate
# every unconfirmed meal every ten minutes.
shopt -s nullglob
pending=()
for dir in data/inbox/meal_*/; do
  id="$(basename "$dir")"; id="${id#meal_}"
  [ -f "data/outbox/meal_${id}.estimate.json" ] || pending+=("$id")
done
confirms=(data/inbox/_confirmed/*.confirm.json)
labels=(data/inbox/_products/*)
shopt -u nullglob

work=$(( ${#pending[@]} + ${#confirms[@]} + ${#labels[@]} ))
if [ "$work" -eq 0 ]; then
  [ "${1:-}" = "--verbose" ] && echo "nothing queued"
  exit 0
fi

# --- one at a time -------------------------------------------------------------------
exec 9>"$LOCK"
if ! flock -n 9; then
  log "SKIP  a run is already in progress"
  echo "a run is already in progress" >&2
  exit 2
fi

log "START ${#pending[@]} meal(s), ${#confirms[@]} confirmation(s), ${#labels[@]} label(s)"
echo "Processing ${#pending[@]} meal(s), ${#confirms[@]} confirmation(s), ${#labels[@]} label(s)..."

# --- the prompt ----------------------------------------------------------------------
# Deliberately short. The instructions live in the workspace, which is the whole point
# of ICM: this says where to start reading, not what to do.
PENDING_LIST="${pending[*]:-none}"
PROMPT="You are running unattended on a timer. Work through the queue and stop.

Read CONTEXT.md for routing, then:

1. Meals awaiting an estimate (ids): ${PENDING_LIST}
   For each, run stage 01_intake then stage 02_estimate, following each stage's
   CONTEXT.md exactly, and write the estimate to data/outbox/ as the contract says.
   Process ONLY the ids listed above. Any other folder in data/inbox/ already has an
   estimate and is waiting for Octavio to review it — leave those alone.
2. For every file in data/inbox/_confirmed/ : run stage 04_commit.
3. For every image in data/inbox/_products/ : read the nutrition label and write a
   product file per references/foods/CONTEXT.md. Skip anything already in the library.
   Delete the image once its product file exists. Then run build_index.py.

Rules for this unattended run:
- The interpreter is .venv/bin/python — the system python3 lacks this project's
  dependencies. Call scripts as: .venv/bin/python hub/scripts/<name>.py
- Never write to data/log/ except through hub/scripts/append_log.py.
- If a meal cannot be processed, move its folder to data/inbox/_failed/ with a file
  called why.txt, and carry on with the rest. One bad meal must not stall the queue.
- Do not ask questions — nobody is here. Put uncertainty in the estimate's
  \"questions\" field, where it reaches Octavio on his phone.
- Finish with one line per meal: the id, total kcal, and the confidence."

# --- run -----------------------------------------------------------------------------
# --allowedTools scopes this run to the workspace: it may read and write files here and
# call the workspace's own scripts, and nothing else. It cannot reach the network or run
# arbitrary commands, which matters for something that fires unattended every 10 minutes.
# The ":*" suffix is required — it is what makes each entry a prefix match. Without it
# the pattern matches nothing and every script call is silently refused.
start=$(date +%s)
output=$(claude -p "$PROMPT" \
  --add-dir "$ROOT" \
  --allowedTools \
    "Read" "Write" "Edit" "Glob" "Grep" \
    "Bash(.venv/bin/python hub/scripts/append_log.py:*)" \
    "Bash(.venv/bin/python hub/scripts/build_index.py:*)" \
    "Bash(.venv/bin/python hub/scripts/resize_images.py:*)" \
    "Bash(.venv/bin/python hub/scripts/parse_activity.py:*)" \
    "Bash(.venv/bin/python hub/scripts/estimate_vo2.py:*)" \
    "Bash(.venv/bin/python hub/scripts/weekly_stats.py:*)" \
    "Bash(mkdir:*)" "Bash(mv:*)" \
  --permission-mode acceptEdits \
  < /dev/null 2>&1)
status=$?
elapsed=$(( $(date +%s) - start ))

{
  echo "----- claude output -----"
  echo "$output"
  echo "-------------------------"
} >> "$LOG"

if [ $status -ne 0 ]; then
  log "FAIL  exit=$status after ${elapsed}s"
  echo "pipeline failed (exit $status) — see $LOG" >&2
  exit 1
fi

still=0
for dir in data/inbox/meal_*/; do
  [ -d "$dir" ] || continue
  id="$(basename "$dir")"; id="${id#meal_}"
  [ -f "data/outbox/meal_${id}.estimate.json" ] || still=$((still + 1))
done

log "DONE  ${elapsed}s, ${still} meal(s) still unestimated"
echo "$output"
echo
echo "done in ${elapsed}s — ${still} meal(s) still unestimated"
