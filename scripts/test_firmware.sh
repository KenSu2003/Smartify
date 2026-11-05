#!/bin/sh
set -eu
task_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
task_build=$(mktemp -d "${TMPDIR:-/tmp}/smartify-firmware.XXXXXX")
trap 'rm -rf "$task_build"' EXIT HUP INT TERM
"${CXX:-c++}" -I "$task_root/firmware/libraries/SmartifySensors/src" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  "$task_root/tests/phone_link.cpp" -o "$task_build/phone-link-tests"
"$task_build/phone-link-tests"
"${CXX:-c++}" -I "$task_root/firmware/libraries/SmartifySensors/src" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I "$task_root/tests/fakes" "$task_root/tests/adapter_timing.cpp" -o "$task_build/adapter-tests"
"$task_build/adapter-tests"
"${CXX:-c++}" -I "$task_root/firmware/libraries/SmartifySensors/src" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  "$task_root/tests/event_journal.cpp" -o "$task_build/event-tests"
"$task_build/event-tests"

for task_test in wake_alarm deferred_diagnostics phone_notifications phone_mode household_alerts sensor_ingress sensor_events ancs_app_filter bracelet_alert_policy bracelet_alert_fixtures; do
  "${CXX:-c++}" -I "$task_root/firmware/libraries/SmartifySensors/src" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
    "$task_root/tests/$task_test.cpp" -o "$task_build/$task_test"
  "$task_build/$task_test"
done

for task_test in wake_alarm_adapter wake_alarm_store phone_bond_store ancs_adapter household_adapter startup_adapter app_access_adapter bracelet_alert_store source_policy_adapter android_relay android_relay_adapter; do
  "${CXX:-c++}" -I "$task_root/firmware/libraries/SmartifySensors/src" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
    -I "$task_root/tests/fakes" "$task_root/tests/$task_test.cpp" -o "$task_build/$task_test"
  "$task_build/$task_test"
done
"$task_build/startup_adapter" wrap
"$task_build/app_access_adapter" wrap
"$task_build/app_access_adapter" retry
"$task_build/app_access_adapter" bonded
"$task_build/app_access_adapter" scan-retry
"$task_build/app_access_adapter" scan-enable-retry
"$task_build/android_relay_adapter" startup
"$task_build/android_relay_adapter" handoff
"$task_build/android_relay_adapter" pending-disconnect
"$task_build/android_relay_adapter" preview

"$task_build/wake_alarm_adapter" connected
"$task_build/wake_alarm_adapter" disconnected

"$task_build/wake_alarm_adapter" io-order
