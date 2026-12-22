#!/bin/bash
# Runs the tests of the plugins and extensions that have some, side by side. Needs the Swift compiler; no camera, no Notes.
#
#   scripts/test.sh
set -uo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

( swiftc -parse-as-library -o "$out/nudge" scripts/tests/nudge.swift plugins/nudge/NudgeDetector.swift && "$out/nudge" ) > "$out/nudge.log" 2>&1 & nudge=$!
( swiftc -parse-as-library -o "$out/jotter" scripts/tests/jotter.swift extensions/jotter/JotterStore.swift extensions/jotter/AppleNotes.swift && "$out/jotter" ) > "$out/jotter.log" 2>&1 & jotter=$!

status=0
wait $nudge || status=1
wait $jotter || status=1
cat "$out/nudge.log" "$out/jotter.log"
exit $status
