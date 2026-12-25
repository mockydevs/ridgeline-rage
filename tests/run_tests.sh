#!/usr/bin/env bash
# Usage: GODOT=/path/to/godot tests/run_tests.sh [filter]
# PARTS=2 shares the test files between two processes that run side by side.
# ONLY="3 4" runs just those parts of PARTS here, when other machines run the others.
set -uo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
parts="${PARTS:-1}"
logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
"$godot" --headless --path . --import >"$logs/import" 2>&1 || { cat "$logs/import"; echo "IMPORT FAILED"; exit 1; }
if grep -E "SCRIPT ERROR|Parse Error" "$logs/import"; then echo "SCRIPT ERRORS ON IMPORT"; exit 1; fi

run_part() {
	local log="$logs/$1"
	"$godot" --headless --path . --fixed-fps 120 --script res://tests/run_tests.gd -- "--part=$1/$parts" "${@:2}" 2>&1 | tee "$log"
	local status=${PIPESTATUS[0]}
	if grep -qE "SCRIPT ERROR|Parse Error" "$log"; then echo "SCRIPT ERRORS DURING TESTS"; return 1; fi
	grep -qE "^TESTS [1-9][0-9]* run, 0 failed" "$log" || return 1
	return "$status"
}

running=()
for part in ${ONLY:-$(seq "$parts")}; do
	run_part "$part" "$@" &
	running+=($!)
done
failed=0
for one in "${running[@]}"; do wait "$one" || failed=1; done
exit "$failed"
