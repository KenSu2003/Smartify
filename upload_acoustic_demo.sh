#!/usr/bin/env bash
# upload_acoustic_demo.sh
# Find ESP32 + Nano 33 IoT ports and upload fire-alarm / acoustic-node sketches.
#
# Usage:
#   ./upload_acoustic_demo.sh              # upload both if found
#   ./upload_acoustic_demo.sh --fire       # ESP32 / fire-alarm only
#   ./upload_acoustic_demo.sh --acoustic   # Nano 33 IoT / acoustic-node only
#   ./upload_acoustic_demo.sh --dry-run    # detect only, do not upload
#   ./upload_acoustic_demo.sh --setup      # install arduino-cli cores/libs (macOS brew)

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
FIRE_SKETCH="$ROOT/fire-alarm/fire_alarm"
ACOUSTIC_SKETCH="$ROOT/acoustic-node/acoustic_node"

FQBN_ESP32="esp32:esp32:esp32"
FQBN_NANO="arduino:samd:nano_33_iot"

DO_FIRE=1
DO_ACOUSTIC=1
DRY_RUN=0
DO_SETUP=0

for arg in "$@"; do
  case "$arg" in
    --fire) DO_ACOUSTIC=0 ;;
    --acoustic) DO_FIRE=0 ;;
    --dry-run) DRY_RUN=1 ;;
    --setup) DO_SETUP=1 ;;
    -h|--help)
      sed -n '2,12p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

log() { printf '%s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || return 1
  return 0
}

ensure_arduino_cli() {
  if need_cmd arduino-cli; then
    return 0
  fi
  die "arduino-cli not found. Run: ./upload_acoustic_demo.sh --setup   (or: brew install arduino-cli)"
}

setup_cores_and_libs() {
  if ! need_cmd arduino-cli; then
    if [[ "$(uname -s)" == "Darwin" ]] && need_cmd brew; then
      log "Installing arduino-cli via Homebrew..."
      brew install arduino-cli
    else
      die "Install arduino-cli first: https://arduino.github.io/arduino-cli/"
    fi
  fi
  need_cmd arduino-cli || die "arduino-cli still not on PATH"

  # macOS often uses ~/Library/Arduino15; Linux uses ~/.arduino15
  local cfg1="$HOME/Library/Arduino15/arduino-cli.yaml"
  local cfg2="$HOME/.arduino15/arduino-cli.yaml"
  if [[ ! -f "$cfg1" && ! -f "$cfg2" ]]; then
    arduino-cli config init
  else
    log "arduino-cli config already present — skipping init"
  fi

  arduino-cli config set board_manager.additional_urls \
    https://espressif.github.io/arduino-esp32/package_esp32_index.json || true
  arduino-cli core update-index
  log "Installing cores (arduino:samd, esp32:esp32)..."
  arduino-cli core install arduino:samd
  arduino-cli core install esp32:esp32
  log "Installing Adafruit MLX90614 Library (and deps)..."
  arduino-cli lib install "Adafruit MLX90614 Library"
  log "Installing ArduinoBLE + WiFiNINA (acoustic node / NINA radio)..."
  arduino-cli lib install "ArduinoBLE"
  arduino-cli lib install "WiFiNINA"
  log "Setup done."
}

# Returns: lines of "ROLE|PORT|FQBN|LABEL"
# ROLE is fire or acoustic
# Prefer /dev/cu.* on macOS (call-out devices). Map tty.* → cu.* if needed.
normalize_port() {
  local p="$1"
  if [[ "$p" == /dev/tty.* ]]; then
    local cu="/dev/cu.${p#/dev/tty.}"
    if [[ -e "$cu" ]]; then
      printf '%s\n' "$cu"
      return 0
    fi
  fi
  printf '%s\n' "$p"
}

detect_boards_fallback() {
  printf 'Using /dev/cu.* + /dev/tty.* name heuristics...\n' >&2
  local p np
  # nullglob-safe: use find
  while IFS= read -r p; do
    [[ -z "$p" ]] && continue
    np="$(normalize_port "$p")"
    case "$np" in
      *usbmodem*)
        echo "acoustic|$np|$FQBN_NANO|usbmodem (assumed Nano 33 IoT)"
        ;;
      *usbserial*|*wchusbserial*|*SLAB_USBtoUART*)
        echo "fire|$np|$FQBN_ESP32|usbserial (assumed ESP32)"
        ;;
    esac
  done < <(ls -1 /dev/cu.usbmodem* /dev/cu.usbserial* /dev/cu.wchusbserial* /dev/cu.SLAB_USBtoUART* \
                 /dev/tty.usbmodem* /dev/tty.usbserial* 2>/dev/null || true)
}

detect_boards() {
  # Prefer arduino-cli board list --format json when possible
  local json
  if need_cmd arduino-cli && json="$(arduino-cli board list --format json 2>/dev/null)"; then
    if command -v python3 >/dev/null 2>&1; then
      DETECTED="$(JSON_DATA="$json" python3 - <<'PY'
import json, os
data = json.loads(os.environ["JSON_DATA"])
# arduino-cli json shape varies by version
ports = data if isinstance(data, list) else data.get("detected_ports") or data.get("ports") or []
out = []
for entry in ports:
    port = entry.get("port") or {}
    address = port.get("address") or entry.get("address") or ""
    if not address:
        continue
    # Prefer cu.* over tty.* on macOS
    if address.startswith("/dev/tty."):
        cu = "/dev/cu." + address[len("/dev/tty."):]
        if os.path.exists(cu):
            address = cu
    boards = entry.get("matching_boards") or port.get("boards") or entry.get("boards") or []
    label = ""
    fqbn = ""
    if boards:
        b0 = boards[0]
        label = b0.get("name") or ""
        fqbn = b0.get("fqbn") or ""
    role = ""
    low = (label + " " + fqbn + " " + address).lower()
    if "nano_33_iot" in low or "nano 33 iot" in low or "samd:nano" in low:
        role = "acoustic"
        fqbn = fqbn or "arduino:samd:nano_33_iot"
    elif "esp32" in low:
        role = "fire"
        fqbn = fqbn or "esp32:esp32:esp32"
    elif "usbmodem" in address.lower():
        role = "acoustic"
        fqbn = fqbn or "arduino:samd:nano_33_iot"
        label = label or "usbmodem (assumed Nano 33 IoT)"
    elif "usbserial" in address.lower() or "wchusbserial" in address.lower() or "slabo" in address.lower():
        role = "fire"
        fqbn = fqbn or "esp32:esp32:esp32"
        label = label or "usbserial (assumed ESP32)"
    if role:
        out.append(f"{role}|{address}|{fqbn}|{label}")
print("\n".join(out))
PY
)"
      if [[ -n "${DETECTED//[$'\n']/}" ]]; then
        printf '%s\n' "$DETECTED"
        return 0
      fi
    fi
  fi

  detect_boards_fallback
}

upload_one() {
  local role="$1" port="$2" fqbn="$3" label="$4"
  local sketch=""
  case "$role" in
    fire) sketch="$FIRE_SKETCH" ;;
    acoustic) sketch="$ACOUSTIC_SKETCH" ;;
    *) die "unknown role $role" ;;
  esac
  [[ -d "$sketch" ]] || die "sketch folder missing: $sketch"

  log ""
  log "=== $role ==="
  log "Port:  $port"
  log "Board: $fqbn"
  log "Note:  $label"
  log "Sketch:$sketch"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "(dry-run) skip upload"
    return 0
  fi

  arduino-cli compile --fqbn "$fqbn" "$sketch"
  arduino-cli upload --fqbn "$fqbn" --port "$port" "$sketch"
  log "Upload OK: $role -> $port"
}

main() {
  if [[ "$DO_SETUP" -eq 1 ]]; then
    setup_cores_and_libs
    exit 0
  fi

  if [[ "$DRY_RUN" -eq 0 ]]; then
    ensure_arduino_cli
  elif ! need_cmd arduino-cli; then
    log "NOTE: arduino-cli missing — dry-run will use port-name heuristics only."
    log "Run ./upload_acoustic_demo.sh --setup before uploading."
  fi

  log "Detecting boards..."
  local lines
  lines="$(detect_boards || true)"
  if [[ -z "${lines//[$'\n']/}" ]]; then
    die "No candidate serial devices found. Plug in USB and close Serial Monitor."
  fi

  log "Found:"
  printf '%s\n' "$lines" | while IFS='|' read -r role port fqbn label; do
    log "  [$role] $port  ($fqbn)  $label"
  done

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "(dry-run) no uploads"
    exit 0
  fi

  local uploaded_fire=0 uploaded_acoustic=0
  while IFS='|' read -r role port fqbn label; do
    [[ -n "$role" ]] || continue
    if [[ "$role" == "fire" && "$DO_FIRE" -eq 1 ]]; then
      upload_one "$role" "$port" "$fqbn" "$label"
      uploaded_fire=1
    elif [[ "$role" == "acoustic" && "$DO_ACOUSTIC" -eq 1 ]]; then
      upload_one "$role" "$port" "$fqbn" "$label"
      uploaded_acoustic=1
    fi
  done <<< "$lines"

  log ""
  if [[ "$DO_FIRE" -eq 1 && "$uploaded_fire" -eq 0 ]]; then
    log "WARNING: no ESP32 / fire-alarm port found"
  fi
  if [[ "$DO_ACOUSTIC" -eq 1 && "$uploaded_acoustic" -eq 0 ]]; then
    log "WARNING: no Nano 33 IoT / acoustic-node port found"
  fi
  log "Done."
}

main "$@"
