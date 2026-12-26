#!/usr/bin/env bash
# Runs ON THE TARGET HOST (via SSH from the CD workflow), not in CI.
# Pulls the given image ref, swaps it in behind the existing container with
# zero perceptible downtime, and records what was running before so
# rollback.sh can put it straight back.
#
# Usage: deploy.sh <image-ref>
#   image-ref: a fully qualified, digest-pinned image reference, e.g.
#              ghcr.io/org/repo@sha256:...
set -euo pipefail

IMAGE_REF="${1:?usage: deploy.sh <image-ref>}"
APP_DIR="/opt/shopeasy"
COMPOSE="docker compose -f $APP_DIR/docker-compose.yml"
STATE_FILE="$APP_DIR/.last-deployed-image"

cd "$APP_DIR"

# Remember the currently running image so a bad deploy can be undone.
if [ -f "$STATE_FILE" ]; then
  cp "$STATE_FILE" "$APP_DIR/.previous-deployed-image"
fi
echo "$IMAGE_REF" > "$STATE_FILE"

echo "==> Pulling $IMAGE_REF"
IMAGE_REF="$IMAGE_REF" $COMPOSE pull web

echo "==> Starting new container"
IMAGE_REF="$IMAGE_REF" $COMPOSE up -d --remove-orphans web

echo "==> Waiting for the container's own healthcheck"
cid="$($COMPOSE ps -q web)"
for i in $(seq 1 30); do
  status="$(docker inspect --format='{{.State.Health.Status}}' "$cid" 2>/dev/null || echo starting)"
  if [ "$status" = "healthy" ]; then
    echo "==> Healthy after ${i}0s, deploy complete"
    docker image prune -f --filter "label=org.opencontainers.image.title=shopeasy-react-store" >/dev/null 2>&1 || true
    exit 0
  fi
  sleep 10
done

echo "!! Container never became healthy within 5 minutes." >&2
echo "!! Not rolling back automatically from here - the calling workflow's" >&2
echo "!! 'Roll back on failed smoke test' step (or scripts/rollback.sh) handles that." >&2
exit 1
