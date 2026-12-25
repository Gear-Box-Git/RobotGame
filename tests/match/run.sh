#!/bin/bash
# Plays short matches between a headless host and a headless client over localhost and
# checks that both saw the same. Usage: tests/match/run.sh [port]
set -u
project="$(cd "$(dirname "$0")/../.." && pwd)"
port="${1:-24790}"
godot="${GODOT:-godot}"
work="$(mktemp -d)"
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$work"' EXIT

peer() {
	XDG_DATA_HOME="$work/$1-data" timeout 90 "$godot" --headless --path "$project" \
		res://tests/match/peer.tscn -- "$1" "$port" "$work/$1.txt" >"$work/$1.log" 2>&1
}

peer host & host=$!
sleep 1
peer client & client=$!
wait $host $client

status=0
XDG_DATA_HOME="$work/data" timeout 30 "$godot" --headless --path "$project" \
	--script res://tests/match/compare.gd -- "$work/host.txt" "$work/client.txt" 2>&1 | grep -v "^$\|^Godot" || status=1
[ "${PIPESTATUS[0]}" -eq 0 ] || status=1
for name in host client; do
	# user://robots does not exist on a fresh profile; that is not what is tested here.
	if grep -A1 "ERROR" "$work/$name.log" | grep -vE "user://robots|get_files_at|^--" | grep -q .; then
		echo "FAIL errors in the $name log:"
		grep -A8 "ERROR" "$work/$name.log" | head -60
		status=1
	fi
done
exit $status
