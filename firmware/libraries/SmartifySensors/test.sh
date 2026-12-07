#!/bin/sh
set -eu
task_here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
task_build=$(mktemp -d "${TMPDIR:-/tmp}/smartify-sensors.XXXXXX")
trap 'rm -rf "$task_build"' EXIT HUP INT TERM
"${CXX:-c++}" -I "$task_here/src" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  "$task_here/tests/sensor_events.cpp" -o "$task_build/sensor-events"
"$task_build/sensor-events"
