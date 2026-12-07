#!/usr/bin/env bash
# Build and flash ONE program from src/ over USB. The program is stored on the
# board and starts automatically whenever it is powered (USB or battery).
#
# Usage:
#   ./flash.sh                     # pick the program from a menu
#   ./flash.sh main.cpp            # flash src/main.cpp
#   ./flash.sh --file test         # same idea (the .cpp extension is optional)
#   ./flash.sh --list              # list the programs in src/
#   ./flash.sh --port PORT         # use a specific serial port
#
# Each file in src/ must be a complete sketch (own setup() and loop()).
# Only the selected file is compiled, so several sketches can live in src/.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$ROOT/src"
ENV_NAME="nano_33_iot"
PORT=""
FILE=""
DO_LIST=0

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

list_sources() {
  find "$SRC_DIR" -maxdepth 1 -type f \( -name '*.cpp' -o -name '*.ino' -o -name '*.c' \) |
    sed "s|^$SRC_DIR/||" | sort
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -f|--file)
      [[ $# -ge 2 ]] || die "--file requires a file name inside src/"
      FILE="$2"; shift ;;
    -l|--list) DO_LIST=1 ;;
    --port)
      [[ $# -ge 2 ]] || die "--port requires a device path"
      PORT="$2"; shift ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    -*) die "Unknown option: $1 (use --help for usage)" ;;
    *)
      [[ -z "$FILE" ]] || die "Only one file can be selected (got '$FILE' and '$1')"
      FILE="$1" ;;
  esac
  shift
done

[[ -d "$SRC_DIR" ]] || die "Source directory not found: $SRC_DIR"

if [[ "$DO_LIST" -eq 1 ]]; then
  echo "Programs in src/:"
  list_sources | sed 's/^/  /'
  exit 0
fi

# Choose the file: from the argument, or from a menu.
if [[ -z "$FILE" ]]; then
  SOURCES=()
  while IFS= read -r f; do SOURCES+=("$f"); done < <(list_sources)
  [[ ${#SOURCES[@]} -gt 0 ]] || die "No source files found in src/"

  if [[ ${#SOURCES[@]} -eq 1 ]]; then
    FILE="${SOURCES[0]}"
    echo "Only one program found: $FILE"
  else
    echo "Which program do you want to flash?"
    i=1
    for f in "${SOURCES[@]}"; do
      echo "  $i) $f"
      i=$((i + 1))
    done
    read -r -p "Number: " CHOICE
    [[ "$CHOICE" =~ ^[0-9]+$ ]] && [[ "$CHOICE" -ge 1 && "$CHOICE" -le ${#SOURCES[@]} ]] ||
      die "Invalid choice: $CHOICE"
    FILE="${SOURCES[$((CHOICE - 1))]}"
  fi
fi

# Accept "name", "name.cpp", or "src/name.cpp".
FILE="${FILE#./}"
FILE="${FILE#src/}"
if [[ -f "$SRC_DIR/$FILE" ]]; then :
elif [[ -f "$SRC_DIR/$FILE.cpp" ]]; then FILE="$FILE.cpp"
elif [[ -f "$SRC_DIR/$FILE.ino" ]]; then FILE="$FILE.ino"
else
  echo "ERROR: File not found in src/: $FILE" >&2
  echo "Available:" >&2
  list_sources | sed 's/^/  /' >&2
  exit 1
fi

if command -v pio >/dev/null 2>&1; then PIO="pio"
elif command -v platformio >/dev/null 2>&1; then PIO="platformio"
elif python3 -m platformio --version >/dev/null 2>&1; then PIO="python3 -m platformio"
else die "PlatformIO is not installed."; fi

# Warn if the selected source blocks waiting for a USB serial host.
if grep -nE 'while *\( *! *Serial *\)|if *\( *! *Serial *\)' "$SRC_DIR/$FILE" 2>/dev/null; then
  echo
  echo "WARNING: the lines above in $FILE depend on a USB serial host and can"
  echo "         stop the program from running on battery power."
  echo
fi

# Compile only the selected file (this run only; platformio.ini is untouched).
export PLATFORMIO_BUILD_SRC_FILTER="-<*> +<$FILE>"

ARGS=(--project-dir "$ROOT" --environment "$ENV_NAME")
if [[ -n "$PORT" ]]; then ARGS+=(--upload-port "$PORT"); fi

echo "Building and uploading src/$FILE over USB..."
$PIO run "${ARGS[@]}" --target upload

echo
echo "Done. Unplug USB and connect the battery. It will start on power-up."