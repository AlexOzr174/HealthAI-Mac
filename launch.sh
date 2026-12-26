#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="${ROOT}/HealthAI.app"
if [ ! -x "${APP}/Contents/MacOS/HealthAI" ]; then
  bash "${ROOT}/macos/build_macos.sh"
  APP="${ROOT}/macos/build/HealthAI.app"
fi
export HEALTHAI_ROOT="${ROOT}"
unset HEALTHAI_SKIP_MODEL_BOOTSTRAP || true
exec "${APP}/Contents/MacOS/HealthAI" -ApplePersistenceIgnoreState YES
