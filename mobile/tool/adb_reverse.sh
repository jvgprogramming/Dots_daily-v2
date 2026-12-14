#!/usr/bin/env bash
# Connects every USB-attached Android device to the local Laravel backend
# with `adb reverse`, so the app's http://127.0.0.1:8000 reaches this PC.
#
# Usage (from the mobile folder):
#   tool/adb_reverse.sh          # just set up the tunnel
#   tool/adb_reverse.sh --run    # ...then `flutter run`
#   PORT=8001 tool/adb_reverse.sh
#
# Re-run it after unplugging the phone or restarting adb.
set -euo pipefail

PORT="${PORT:-8000}"

ADB="$(command -v adb || true)"
for c in "${ANDROID_HOME:-}/platform-tools/adb" "${ANDROID_SDK_ROOT:-}/platform-tools/adb" \
         "${LOCALAPPDATA:-}/Android/Sdk/platform-tools/adb.exe" "$HOME/Library/Android/sdk/platform-tools/adb" \
         "$HOME/Android/Sdk/platform-tools/adb"; do
  [ -z "$ADB" ] && [ -x "$c" ] && ADB="$c"
done
[ -z "$ADB" ] && { echo "adb not found. Install Android SDK platform-tools or add adb to PATH." >&2; exit 1; }

DEVICES="$("$ADB" devices | tail -n +2 | awk '$2=="device"{print $1}')"
[ -z "$DEVICES" ] && { echo "No authorized Android device. Plug in the phone, enable USB debugging and accept the prompt." >&2; exit 1; }

for s in $DEVICES; do
  "$ADB" -s "$s" reverse "tcp:$PORT" "tcp:$PORT" >/dev/null
  if "$ADB" -s "$s" reverse --list | grep -q "tcp:$PORT"; then
    echo "[$s] phone 127.0.0.1:$PORT -> this PC 127.0.0.1:$PORT"
  else
    echo "[$s] adb reverse failed." >&2; exit 1
  fi
done

if [ "${1:-}" = "--run" ]; then
  flutter run
fi
