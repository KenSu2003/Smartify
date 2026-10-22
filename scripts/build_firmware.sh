#!/bin/sh
set -eu
task_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
task_build=${SMARTIFY_FIRMWARE_BUILD:-/tmp/smartify-bracelet-profile-build}
set -- compile --profile "${SMARTIFY_FIRMWARE_PROFILE:-nano33iot}" --build-path "$task_build" "$task_root/firmware/SmartifyBracelet"
if [ -n "${ARDUINO_CONFIG_FILE:-}" ]; then
  "${ARDUINO_CLI:-arduino-cli}" --config-file "$ARDUINO_CONFIG_FILE" "$@"
else
  "${ARDUINO_CLI:-arduino-cli}" "$@"
fi
