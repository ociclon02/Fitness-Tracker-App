#!/usr/bin/env bash
# Start the fitness hub on the home network.
set -euo pipefail
cd "$(dirname "$0")/.."
IP=$(hostname -I 2>/dev/null | awk '{print $1}')
echo "Fitness hub -> http://${IP:-127.0.0.1}:8787   (health: /health)"
exec .venv/bin/python -m uvicorn hub.server:app --host 0.0.0.0 --port 8787 "$@"
