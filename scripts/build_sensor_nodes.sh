#!/bin/sh
set -eu
task_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
for task_node in SmartifyDoorbell SmartifyAcoustic; do
  set -- compile --profile nano33iot --build-path "${SMARTIFY_SENSOR_BUILD_ROOT:-/tmp}/smartify-$task_node-build" "$task_root/firmware/$task_node"
  if [ -n "${ARDUINO_CONFIG_FILE:-}" ]; then
    "${ARDUINO_CLI:-arduino-cli}" --config-file "$ARDUINO_CONFIG_FILE" "$@"
  else
    "${ARDUINO_CLI:-arduino-cli}" "$@"
  fi
done
