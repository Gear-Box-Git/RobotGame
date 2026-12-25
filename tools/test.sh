#!/bin/sh
# Runs every tests/test_*.gd file, four at a time, each with its own user:// folder.
# Usage: tools/test.sh [name ...]     e.g. tools/test.sh robot match
cd "$(dirname "$0")/.." || exit 2
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
names=${*:-$(ls tests/test_*.gd | sed 's/.*test_//;s/\.gd//' | grep -v '^case$')}
printf '%s\n' $names | xargs -P 4 -I{} sh -c \
	'XDG_DATA_HOME="$0/{}-data" timeout 170 "${GODOT:-godot}" --headless --path . res://tests/runner.tscn -- "test_{}" >"$0/{}.log" 2>&1 || echo {} >>"$0/failed"' "$out"
grep -hE '^(FAIL|     |SCRIPT ERROR)|tests, ' "$out"/*.log | sort | uniq -c
[ ! -f "$out/failed" ] || { echo "Failed: $(tr '\n' ' ' <"$out/failed")"; exit 1; }
