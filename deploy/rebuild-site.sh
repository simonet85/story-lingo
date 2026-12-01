#!/usr/bin/env bash
set -euo pipefail

APP_DIR="${STORYLINGO_APP_DIR:-/opt/storylingo}"
SITE_DIR="${STORYLINGO_SITE_DIR:-$APP_DIR/site}"
WEB_ROOT="${STORYLINGO_WEB_ROOT:-/var/www/storylingo}"
STATUS_FILE="${STORYLINGO_SITE_REBUILD_STATUS:-/var/lib/storylingo/site-rebuild-status.json}"
SITE_URL="${SITE_URL:-https://storylingo.example}"
SITE_API_URL="${SITE_API_URL:-http://127.0.0.1:8000}"
LOG_FILE="${STORYLINGO_SITE_BUILD_LOG:-$APP_DIR/site-build.log}"

mkdir -p "$(dirname "$STATUS_FILE")"

write_status() {
  python3 - "$STATUS_FILE" "$1" "$2" <<'PY'
import json
import os
import sys
from datetime import datetime, timezone

path, status, message = sys.argv[1:4]
payload = {
    "status": status,
    "message": message,
    "finishedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
}
temporary = f"{path}.tmp"
with open(temporary, "w", encoding="utf-8") as handle:
    json.dump(payload, handle, ensure_ascii=False)
os.replace(temporary, path)
PY
}

run_step() {
  local label="$1"
  shift
  if ! "$@" >>"$LOG_FILE" 2>&1; then
    write_status failed "$label a échoué — voir $LOG_FILE"
    echo "$label a échoué" >&2
    exit 1
  fi
}

command -v npm >/dev/null || {
  write_status failed "npm est introuvable sur le serveur"
  exit 1
}
command -v rsync >/dev/null || {
  write_status failed "rsync est introuvable sur le serveur"
  exit 1
}

cd "$SITE_DIR"
export SITE_URL SITE_API_URL

echo "=== $(date -u +%Y-%m-%dT%H:%M:%SZ) rebuild ===" >>"$LOG_FILE"

run_step "npm ci" npm ci
run_step "astro check" npm run check
run_step "check:api" npm run check:api
# Seul le build appelle /v1/site : le cache-bust ne doit pas fuiter vers check:api.
run_step "astro build" env SITE_API_CACHE_BUST=1 npm run build
run_step "check:site" npm run check:site

PREVIOUS="$(dirname "$WEB_ROOT")/$(basename "$WEB_ROOT").previous"
if [ -d "$WEB_ROOT" ]; then
  rm -rf -- "$PREVIOUS"
  cp -a "$WEB_ROOT" "$PREVIOUS"
fi

run_step "rsync vers $WEB_ROOT" rsync -a --delete "$SITE_DIR/dist/" "$WEB_ROOT/"

COMMIT="$(git -C "$APP_DIR" rev-parse --short HEAD 2>/dev/null || echo inconnu)"
write_status ok "Vitrine reconstruite (commit $COMMIT)."
echo "Rebuild OK (commit $COMMIT) — $WEB_ROOT"