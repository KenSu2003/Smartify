#!/usr/bin/env bash
# Build, upload, and monitor the Arduino Nano 33 IoT haptic controller.
#
# Usage:
#   ./run.sh                  # build and upload, then open the serial monitor
#   ./run.sh --build          # build only
#   ./run.sh --upload         # build and upload
#   ./run.sh --monitor        # open the serial monitor
#   ./run.sh --port PORT      # use a specific serial port
#   ./run.sh --dry-run        # print the selected actions without running them

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
ENV_NAME="nano_33_iot"
BAUD_RATE="115200"
PORT=""
DO_BUILD=1
DO_UPLOAD=1
DO_MONITOR=1
DRY_RUN=0

usage() {
  sed -n '2,12p' "$0"
}

log() {
  printf '%s\n' "$*"
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

find_platformio() {
  if need_cmd pio; then
    printf '%s\n' "pio"
  elif need_cmd platformio; then
    printf '%s\n' "platformio"
  elif command -v python3 >/dev/null 2>&1 &&
       python3 -m platformio --version >/dev/null 2>&1; then
    printf '%s\n' "python3 -m platformio"
  else
    die "PlatformIO is not installed. Install it from https://platformio.org/install"
  fi
}

run_pio() {
  # shellcheck disable=SC2086
  $PIO "$@"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --build)
      DO_UPLOAD=0
      DO_MONITOR=0
      ;;
    --upload)
      DO_BUILD=1
      DO_MONITOR=0
      ;;
    --monitor)
      DO_BUILD=0
      DO_UPLOAD=0
      ;;
    --port)
      [[ $# -ge 2 ]] || die "--port requires a serial device path"
      PORT="$2"
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown option: $1 (use --help for usage)"
      ;;
  esac
  shift
done

[[ "$DO_BUILD" -eq 1 || "$DO_UPLOAD" -eq 1 || "$DO_MONITOR" -eq 1 ]] ||
  die "No action selected"

PIO="$(find_platformio)"
PIO_ARGS=(--project-dir "$ROOT" --environment "$ENV_NAME")
if [[ -n "$PORT" ]]; then
  PIO_ARGS+=(--upload-port "$PORT" --monitor-port "$PORT")
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  [[ "$DO_BUILD" -eq 1 ]] && log "Would build $ENV_NAME"
  [[ "$DO_UPLOAD" -eq 1 ]] && log "Would upload $ENV_NAME${PORT:+ to $PORT}"
  [[ "$DO_MONITOR" -eq 1 ]] && log "Would monitor $ENV_NAME at ${BAUD_RATE} baud${PORT:+ on $PORT}"
  exit 0
fi

if [[ "$DO_BUILD" -eq 1 ]]; then
  log "Building Arduino Nano 33 IoT firmware..."
  run_pio run "${PIO_ARGS[@]}"
fi

if [[ "$DO_UPLOAD" -eq 1 ]]; then
  log "Uploading to Arduino Nano 33 IoT..."
  run_pio run "${PIO_ARGS[@]}" --target upload
fi

if [[ "$DO_MONITOR" -eq 1 ]]; then
  log "Opening serial monitor at ${BAUD_RATE} baud. Press Ctrl-C to exit."
  MONITOR_ARGS=(device monitor --project-dir "$ROOT" --environment "$ENV_NAME"
    --baud "$BAUD_RATE")
  [[ -n "$PORT" ]] && MONITOR_ARGS+=(--port "$PORT")
  run_pio "${MONITOR_ARGS[@]}"
fi
