#!/usr/bin/env bash
# Build, upload, and monitor the Arduino Nano 33 IoT haptic controller.
#
# Usage:
#   ./run.sh                       # build and upload all of src/, then monitor
#   ./run.sh motor_test.cpp        # build and upload only src/motor_test.cpp
#   ./run.sh --file motor_test     # same (the .cpp extension is optional)
#   ./run.sh --list                # list the files available in src/
#   ./run.sh --build               # build only
#   ./run.sh --upload              # build and upload, no monitor
#   ./run.sh --monitor             # open the serial monitor only
#   ./run.sh --port PORT           # use a specific serial port
#   ./run.sh --dry-run             # print the selected actions without running them
#
# Options can be combined, e.g.: ./run.sh --file motor_test --upload --port /dev/cu.usbmodem1101
#
# Note: only one selected file is compiled. Each file in src/ should be a
# complete sketch (with its own setup() and loop()), because compiling two
# together causes duplicate-definition errors.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$ROOT/src"
ENV_NAME="nano_33_iot"
BAUD_RATE="115200"
PORT=""
FILE=""
DO_BUILD=1
DO_UPLOAD=1
DO_MONITOR=1
DRY_RUN=0
DO_LIST=0

usage() {
  sed -n '2,/^set -/p' "$0" | sed '$d'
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

list_sources() {
  [[ -d "$SRC_DIR" ]] || die "Source directory not found: $SRC_DIR"
  log "Files in src/:"
  find "$SRC_DIR" -type f \( -name '*.cpp' -o -name '*.ino' -o -name '*.c' \) |
    sed "s|^$SRC_DIR/||" | sort | sed 's/^/  /'
}

# Resolve a user-supplied name to a path relative to src/.
# Accepts "name", "name.cpp", or "src/name.cpp".
resolve_file() {
  local name="$1"
  name="${name#./}"
  name="${name#src/}"

  if [[ -f "$SRC_DIR/$name" ]]; then
    printf '%s\n' "$name"
  elif [[ -f "$SRC_DIR/$name.cpp" ]]; then
    printf '%s\n' "$name.cpp"
  elif [[ -f "$SRC_DIR/$name.ino" ]]; then
    printf '%s\n' "$name.ino"
  else
    printf 'ERROR: File not found in src/: %s\n\n' "$1" >&2
    list_sources >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -f|--file)
      [[ $# -ge 2 ]] || die "--file requires a file name inside src/"
      FILE="$2"
      shift
      ;;
    -l|--list)
      DO_LIST=1
      ;;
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
    -*)
      die "Unknown option: $1 (use --help for usage)"
      ;;
    *)
      # A bare argument is treated as the file to run.
      [[ -z "$FILE" ]] || die "Only one file can be selected (got '$FILE' and '$1')"
      FILE="$1"
      ;;
  esac
  shift
done

if [[ "$DO_LIST" -eq 1 ]]; then
  list_sources
  exit 0
fi

[[ "$DO_BUILD" -eq 1 || "$DO_UPLOAD" -eq 1 || "$DO_MONITOR" -eq 1 ]] ||
  die "No action selected"

SELECTED=""
if [[ -n "$FILE" ]]; then
  SELECTED="$(resolve_file "$FILE")"
  # Compile only the chosen file from src/ (overrides build_src_filter in
  # platformio.ini for this run only).
  export PLATFORMIO_BUILD_SRC_FILTER="-<*> +<$SELECTED>"
fi

PIO="$(find_platformio)"
PIO_ARGS=(--project-dir "$ROOT" --environment "$ENV_NAME")
if [[ -n "$PORT" ]]; then
  PIO_ARGS+=(--upload-port "$PORT" --monitor-port "$PORT")
fi

TARGET_DESC="$ENV_NAME${SELECTED:+ (src/$SELECTED only)}"

if [[ "$DRY_RUN" -eq 1 ]]; then
  [[ "$DO_BUILD" -eq 1 ]] && log "Would build $TARGET_DESC"
  [[ "$DO_UPLOAD" -eq 1 ]] && log "Would upload $TARGET_DESC${PORT:+ to $PORT}"
  [[ "$DO_MONITOR" -eq 1 ]] && log "Would monitor $ENV_NAME at ${BAUD_RATE} baud${PORT:+ on $PORT}"
  exit 0
fi

if [[ "$DO_BUILD" -eq 1 ]]; then
  log "Building Arduino Nano 33 IoT firmware${SELECTED:+ from src/$SELECTED}..."
  run_pio run "${PIO_ARGS[@]}"
fi

if [[ "$DO_UPLOAD" -eq 1 ]]; then
  log "Uploading to Arduino Nano 33 IoT${SELECTED:+ (src/$SELECTED)}..."
  run_pio run "${PIO_ARGS[@]}" --target upload
fi

if [[ "$DO_MONITOR" -eq 1 ]]; then
  log "Opening serial monitor at ${BAUD_RATE} baud. Press Ctrl-C to exit."
  MONITOR_ARGS=(device monitor --project-dir "$ROOT" --environment "$ENV_NAME"
    --baud "$BAUD_RATE")
  [[ -n "$PORT" ]] && MONITOR_ARGS+=(--port "$PORT")
  run_pio "${MONITOR_ARGS[@]}"
fi