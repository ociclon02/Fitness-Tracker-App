#!/usr/bin/env bash
# Install the hub, the pipeline timer and the nightly backup as user services.
# User services, not system ones: everything runs as Octavio, which is what lets the
# pipeline use his Claude Code login.
set -euo pipefail
cd "$(dirname "$0")"

DEST="$HOME/.config/systemd/user"
mkdir -p "$DEST"
cp systemd/*.service systemd/*.timer "$DEST/"

systemctl --user daemon-reload
systemctl --user enable --now fitness-hub.service
systemctl --user enable --now fitness-pipeline.timer
systemctl --user enable --now fitness-backup.timer

# Without this, user services stop when he logs out of the desktop session.
if ! loginctl show-user "$USER" 2>/dev/null | grep -q 'Linger=yes'; then
  echo
  echo "Enabling linger so the hub survives logout (needs sudo, once):"
  sudo loginctl enable-linger "$USER" || echo "  skipped — run 'sudo loginctl enable-linger $USER' later"
fi

echo
systemctl --user --no-pager list-timers 'fitness-*' || true
IP=$(hostname -I | awk '{print $1}')
echo
echo "Hub:  http://${IP}:8787    token: $(cat .secret 2>/dev/null || echo '(generated on first run)')"
