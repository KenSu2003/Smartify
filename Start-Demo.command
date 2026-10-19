#!/bin/sh
cd "$(dirname "$0")" || exit 1
if ! command -v python3 >/dev/null 2>&1; then
  printf '%s\n' 'Python 3 is required for phone access. Install Python 3 from python.org, or open web/Smartify-Demo.html on this computer.'
  read -r _smartify_enter
  exit 1
fi
python3 scripts/run_demo.py --lan
smartify_exit=$?
if [ "$smartify_exit" -ne 0 ]; then
  printf '%s\n' 'Press Enter to close.'
  read -r _smartify_enter
fi
exit "$smartify_exit"
