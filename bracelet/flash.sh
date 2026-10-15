#!/usr/bin/env bash
# Build and flash the firmware over USB. The program is stored on the board
# and starts automatically whenever it is powered (USB or battery).
#
# Usage:
#   ./flash.sh [--port PORT]

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
ENV_NAME="nano_33_iot"
PORT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --port)
      [[ $# -ge 2 ]] || { echo "ERROR: --port requires a device path" >&2; exit 1; }
      PORT="$2"; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "ERROR: Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

if command -v pio >/dev/null 2>&1; then PIO="pio"
elif command -v platformio >/dev/null 2>&1; then PIO="platformio"
elif python3 -m platformio --version >/dev/null 2>&1; then PIO="python3 -m platformio"
else echo "ERROR: PlatformIO is not installed." >&2; exit 1; fi

# Warn if any source still blocks waiting for a USB serial host.
if grep -rnE 'while *\( *! *Serial *\)|if *\( *! *Serial *\)' "$ROOT/src" 2>/dev/null; then
  echo
  echo "WARNING: the lines above depend on a USB serial host and can"
  echo "         stop the program from running on battery power."
  echo
fi

ARGS=(--project-dir "$ROOT" --environment "$ENV_NAME")
if [[ -n "$PORT" ]]; then ARGS+=(--upload-port "$PORT"); fi

echo "Building and uploading over USB..."
$PIO run "${ARGS[@]}" --target upload

echo
echo "Done. Unplug USB and connect the battery. It will start on power-up."