#!/usr/bin/env bash
# Usage: GODOT=/path/to/godot tests/run_tests.sh [filter]
set -uo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
"$godot" --headless --path . --import >"$log" 2>&1 || { cat "$log"; echo "IMPORT FAILED"; exit 1; }
if grep -E "SCRIPT ERROR|Parse Error" "$log"; then echo "SCRIPT ERRORS ON IMPORT"; exit 1; fi
"$godot" --headless --path . --fixed-fps 120 --script res://tests/run_tests.gd -- "$@" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
if grep -qE "SCRIPT ERROR|Parse Error" "$log"; then echo "SCRIPT ERRORS DURING TESTS"; exit 1; fi
grep -qE "^TESTS [1-9][0-9]* run, 0 failed" "$log" || exit 1
exit "$status"
