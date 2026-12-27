#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cmake -S "${ROOT}/macos" -B "${ROOT}/macos/build" -DCMAKE_BUILD_TYPE=Release
cmake --build "${ROOT}/macos/build" --config Release -j
"${ROOT}/macos/build/healthai_calc_test"
"${ROOT}/macos/build/healthai_modules_test"
"${ROOT}/macos/build/healthai_bootstrap_test"
APP="${ROOT}/macos/build/HealthAI.app"
# Ad-hoc подпись не заменяет нотаризацию Apple, но убирает часть ошибок «повреждено».
codesign --force --deep --sign - "${APP}"
file "${APP}/Contents/MacOS/HealthAI"
lipo -info "${APP}/Contents/MacOS/HealthAI"
if [ -d "${ROOT}/HealthAI.app" ] || [ -f "${ROOT}/HealthAI.native" ]; then
  rm -rf "${ROOT}/HealthAI.app"
  cp -R "${APP}" "${ROOT}/HealthAI.app"
  codesign --force --deep --sign - "${ROOT}/HealthAI.app"
fi
RELEASE="${ROOT}/release"
rm -rf "${RELEASE}"
mkdir -p "${RELEASE}"
cp -R "${APP}" "${RELEASE}/HealthAI.app"
codesign --force --deep --sign - "${RELEASE}/HealthAI.app"
echo "Собрано: ${APP}"
echo "Релиз: ${RELEASE}/HealthAI.app"
