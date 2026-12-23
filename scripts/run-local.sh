#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export APP_MODE=local
export NODE_ENV=development
export PLAYLIST_PERSONAL_PLAYBACK="${PLAYLIST_PERSONAL_PLAYBACK:-1}"
export LOCAL_AUTH_SECRET="${LOCAL_AUTH_SECRET:-riffrush-local-development-only}"
npm --prefix server run build
(cd server && exec node dist/index.js) &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true' EXIT
cd mobile
if [[ $# -eq 0 ]]; then set -- -d chrome --web-port=7357; fi
flutter run --dart-define-from-file=config/local.example.json "$@"
