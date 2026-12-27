#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="${ROOT}/release/HealthAI.app"
if [ ! -x "${APP}/Contents/MacOS/HealthAI" ]; then
  APP="${ROOT}/HealthAI.app"
fi
if [ ! -x "${APP}/Contents/MacOS/HealthAI" ]; then
  bash "${ROOT}/macos/build_macos.sh"
  APP="${ROOT}/release/HealthAI.app"
fi
unset HEALTHAI_SKIP_MODEL_BOOTSTRAP || true
exec "${APP}/Contents/MacOS/HealthAI" -ApplePersistenceIgnoreState YES
