#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cmake -S "${ROOT}/macos" -B "${ROOT}/macos/build" -DCMAKE_BUILD_TYPE=Release
cmake --build "${ROOT}/macos/build" --config Release -j
"${ROOT}/macos/build/healthai_calc_test"
"${ROOT}/macos/build/healthai_modules_test"
file "${ROOT}/macos/build/HealthAI.app/Contents/MacOS/HealthAI"
lipo -info "${ROOT}/macos/build/HealthAI.app/Contents/MacOS/HealthAI"
echo "Собрано: ${ROOT}/macos/build/HealthAI.app"
