#!/bin/sh
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/tests" && pwd)
out=$(mktemp -d "${TMPDIR:-/tmp}/smartify-sensor.XXXXXX")
trap 'rm -rf "$out"' EXIT
for test in temperature_control temperature_storage temperature_adapter; do
  "${CXX:-c++}" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
    "$source_dir/$test.cpp" -o "$out/$test"
  "$out/$test"
done
