#!/bin/sh
set -eu
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
out=$(mktemp -d "${TMPDIR:-/tmp}/smartify-ring.XXXXXX")
trap 'rm -rf "$out"' EXIT
"${CXX:-c++}" -std=c++11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I "$dir/tests/fakes" -I "$dir/../libraries/SmartifySensors/src" "$dir/tests/ring.cpp" -o "$out/ring"
"$out/ring"
