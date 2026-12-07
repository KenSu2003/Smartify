#!/bin/sh
set -eu
module_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
profile=${SMARTIFY_TEMPERATURE_PROFILE:-nano33iot}
output=${SMARTIFY_TEMPERATURE_BUILD:-/tmp/smartify-temperature-build}
arduino() {
  if [ -n "${ARDUINO_CONFIG_FILE:-}" ]; then
    "${ARDUINO_CLI:-arduino-cli}" --config-file "$ARDUINO_CONFIG_FILE" "$@"
  else
    "${ARDUINO_CLI:-arduino-cli}" "$@"
  fi
}
sketch=$module_dir
if [ "$profile" = nano33iot-nina3 ]; then
  arduino compile --only-compilation-database --profile "$profile" --build-path "$output/resolve" "$module_dir"
  sketch=$(python3 "$module_dir/prepare_ble.py" "$output/staging")
fi
arduino compile --profile "$profile" --build-path "$output" "$sketch"
