#!/usr/bin/env bash
# Runs ON THE TARGET HOST. Re-deploys whatever image was running before the
# most recent deploy.sh call. Safe to call manually too.
set -euo pipefail

APP_DIR="/opt/shopeasy"
PREV_FILE="$APP_DIR/.previous-deployed-image"

if [ ! -f "$PREV_FILE" ]; then
  echo "No previous image recorded — nothing to roll back to." >&2
  exit 1
fi

PREV_IMAGE="$(cat "$PREV_FILE")"
echo "==> Rolling back to $PREV_IMAGE"
exec bash "$APP_DIR/scripts/deploy.sh" "$PREV_IMAGE"
