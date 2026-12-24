#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
project_root="$PWD"
source scripts/env.sh
load_project_env "$project_root/.env"
export SPRING_PROFILES_ACTIVE="${SPRING_PROFILES_ACTIVE:-local}"
if [ "$SPRING_PROFILES_ACTIVE" = local ] && [ -z "${FIREBASE_AUTH_EMULATOR_HOST:-}" ]; then
  export APP_DATABASE_SCHEMA="${APP_DATABASE_SCHEMA:-firebase_dev}"
fi
export LOCAL_MEDIA_DIRECTORY="${LOCAL_MEDIA_DIRECTORY:-.local/media}"
if [[ "$LOCAL_MEDIA_DIRECTORY" != /* ]]; then
  export LOCAL_MEDIA_DIRECTORY="$project_root/$LOCAL_MEDIA_DIRECTORY"
fi
case "${GOOGLE_APPLICATION_CREDENTIALS:-}" in
  ''|/*) ;;
  *) export GOOGLE_APPLICATION_CREDENTIALS="$project_root/$GOOGLE_APPLICATION_CREDENTIALS" ;;
esac
cd backend
exec ./mvnw spring-boot:run "$@"
