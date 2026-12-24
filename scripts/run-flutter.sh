#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh
load_project_env "$PWD/.env"

app="${1:-}"
device="${2:-chrome}"
case "$app" in
  learner)
    project=learner-app
    port=5173
    web_key="${FIREBASE_LEARNER_WEB_API_KEY:-}"
    web_id="${FIREBASE_LEARNER_WEB_APP_ID:-}"
    ;;
  admin)
    project=admin-web
    port=5174
    web_key="${FIREBASE_ADMIN_WEB_API_KEY:-}"
    web_id="${FIREBASE_ADMIN_WEB_APP_ID:-}"
    ;;
  *)
    echo "Dùng: ./scripts/run-flutter.sh learner|admin [chrome|device-id] [flutter args...]" >&2
    exit 1
    ;;
esac
if [ "$#" -ge 2 ]; then shift 2; else shift; fi
web_args=()
case "$device" in
  chrome|edge|web-server) web_args+=(--web-hostname localhost --web-port "$port") ;;
esac
if [ "$app" = learner ] && [ -n "${FIREBASE_WEB_PUSH_VAPID_KEY:-}" ] && [ "${#web_args[@]}" -gt 0 ]; then
  python3 - <<'PY'
import json
import os
from pathlib import Path

options = {
    "apiKey": os.environ.get("FIREBASE_LEARNER_WEB_API_KEY", ""),
    "appId": os.environ.get("FIREBASE_LEARNER_WEB_APP_ID", ""),
    "projectId": os.environ.get("FIREBASE_PROJECT_ID", ""),
    "messagingSenderId": os.environ.get("FIREBASE_MESSAGING_SENDER_ID", ""),
    "authDomain": os.environ.get("FIREBASE_AUTH_DOMAIN", ""),
}
Path("apps/learner-app/web/firebase-messaging-config.js").write_text(
    "firebase.initializeApp(" + json.dumps(options) + ");\n", encoding="utf-8"
)
PY
fi
cd "apps/$project"
exec flutter run -d "$device" ${web_args[@]+"${web_args[@]}"} \
  --dart-define="API_BASE_URL=${API_BASE_URL:-http://localhost:8080}" \
  --dart-define="ANDROID_API_BASE_URL=${ANDROID_API_BASE_URL:-}" \
  --dart-define="FIREBASE_PROJECT_ID=${FIREBASE_PROJECT_ID:-}" \
  --dart-define="AUTH_EMULATOR_HOST=${FIREBASE_AUTH_EMULATOR_HOST:-}" \
  --dart-define="ANDROID_AUTH_EMULATOR_HOST=${ANDROID_FIREBASE_AUTH_EMULATOR_HOST:-}" \
  --dart-define="FIREBASE_MESSAGING_SENDER_ID=${FIREBASE_MESSAGING_SENDER_ID:-}" \
  --dart-define="FIREBASE_WEB_PUSH_VAPID_KEY=${FIREBASE_WEB_PUSH_VAPID_KEY:-}" \
  --dart-define="LEARNER_WEB_ORIGIN=${LEARNER_WEB_ORIGIN:-http://localhost:5173}" \
  --dart-define="FIREBASE_AUTH_DOMAIN=${FIREBASE_AUTH_DOMAIN:-}" \
  --dart-define="FIREBASE_WEB_API_KEY=$web_key" --dart-define="FIREBASE_WEB_APP_ID=$web_id" \
  --dart-define="FIREBASE_ANDROID_API_KEY=${FIREBASE_ANDROID_API_KEY:-}" \
  --dart-define="FIREBASE_ANDROID_APP_ID=${FIREBASE_ANDROID_APP_ID:-}" \
  --dart-define="FIREBASE_IOS_API_KEY=${FIREBASE_IOS_API_KEY:-}" \
  --dart-define="FIREBASE_IOS_APP_ID=${FIREBASE_IOS_APP_ID:-}" "$@"
