#!/bin/sh
set -eu
task_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
task_build=$(mktemp -d "${TMPDIR:-/tmp}/smartify-firmware.XXXXXX")
trap 'rm -rf "$task_build"' EXIT HUP INT TERM
"${CXX:-c++}" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  "$task_root/tests/phone_link.cpp" -o "$task_build/phone-link-tests"
"$task_build/phone-link-tests"
