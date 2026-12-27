#!/bin/bash
# Удаляет HealthAI и хвосты, которые macOS оставляет после обычного перетаскивания в Корзину.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
DRY="${HEALTHAI_UNINSTALL_DRY_RUN:-0}"
YES="${HEALTHAI_UNINSTALL_YES:-0}"

say() { printf '%s\n' "$*"; }

remove_path() {
  local path="$1"
  if [ ! -e "$path" ]; then
    return 0
  fi
  if [ "$DRY" = "1" ]; then
    say "будет удалено: $path"
    return 0
  fi
  rm -rf "$path"
  say "удалено: $path"
}

if [ "$YES" != "1" ] && [ "$DRY" != "1" ]; then
  say "HealthAI будет закрыт, затем удалятся данные, скачанные модели, настройки, кэш, сохранённое состояние окна и копия из Программ."
  say "Рабочие файлы лежат в ~/Library/Application Support/HealthAI."
  printf "Продолжить удаление? [y/N] "
  read -r answer
  case "$answer" in
    y|Y|yes|YES|д|Д|да|Да) ;;
    *) say "Удаление отменено."; exit 0 ;;
  esac
fi

if [ "$DRY" != "1" ]; then
  osascript -e 'tell application "HealthAI" to quit' >/dev/null 2>&1 || true
  sleep 1
  pkill -x HealthAI >/dev/null 2>&1 || true
fi

# Останавливаем только сервер моделей, запущенный из каталогов HealthAI.
if [ "$DRY" != "1" ]; then
  while IFS= read -r pid; do
    [ -z "$pid" ] && continue
    cmd="$(ps -p "$pid" -o command= || true)"
    case "$cmd" in
      *"/HealthAI/"*|*"/HealthAI_Mac/"*|*"/Application Support/HealthAI/"*|*"${ROOT}/runtime/ollama/"*)
        kill "$pid" >/dev/null 2>&1 || true
        say "остановлен сервер моделей: $pid"
        ;;
    esac
  done < <(pgrep -f "ollama serve" || true)
fi

HOME_LIB="${HOME}/Library"
remove_path "${HOME_LIB}/Application Support/HealthAI"
remove_path "${HOME_LIB}/Application Support/com.healthai.macos"
remove_path "${HOME_LIB}/Caches/HealthAI"
remove_path "${HOME_LIB}/Caches/com.healthai.macos"
remove_path "${HOME_LIB}/Preferences/com.healthai.macos.plist"
remove_path "${HOME_LIB}/Saved Application State/com.healthai.macos.savedState"
remove_path "${HOME_LIB}/HTTPStorages/com.healthai.macos"
remove_path "${HOME_LIB}/WebKit/com.healthai.macos"
remove_path "${HOME_LIB}/Logs/HealthAI"
remove_path "${HOME_LIB}/Cookies/com.healthai.macos.binarycookies"
remove_path "/Applications/HealthAI.app"
remove_path "${HOME}/Applications/HealthAI.app"
remove_path "${TMPDIR:-/tmp}/com.healthai.macos.savedState"
remove_path "/tmp/healthai_vision_probe.png"
remove_path "${TMPDIR:-/tmp}/healthai_vision_probe.png"

# Отчёты о сбоях именно этого приложения.
if [ -d "${HOME_LIB}/Logs/DiagnosticReports" ]; then
  if [ "$DRY" = "1" ]; then
    find "${HOME_LIB}/Logs/DiagnosticReports" -name 'HealthAI*' -print | while IFS= read -r item; do
      say "будет удалено: $item"
    done
  else
    find "${HOME_LIB}/Logs/DiagnosticReports" -name 'HealthAI*' -delete
  fi
fi

say "Готово. Данные, модели и системные хвосты HealthAI удалены."
say "Если само приложение больше не нужно, удалите HealthAI.app отдельно."
if [ "$DRY" != "1" ] && [ "$YES" != "1" ]; then
  say "Нажмите Enter, чтобы закрыть окно."
  read -r _
fi
