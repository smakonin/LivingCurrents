#!/bin/bash
# Loopback only. Requires Godot 4 and local datasets for recorded replay tests.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="$(mktemp -d)"
port="${EOC_TEST_PORT:-18780}"
PID=
cleanup() { if [ -n "$PID" ]; then kill "$PID" 2>/dev/null || true; fi; }
trap cleanup EXIT
"$GODOT" --headless --path godot --editor --import --quit > "$OUT/import.log" 2>&1
if grep -E 'SCRIPT ERROR|ERROR:' "$OUT/import.log"; then exit 1; fi
"$GODOT" --headless --path godot --script res://protocol_selftest.gd > "$OUT/protocol.log" 2>&1
cat "$OUT/protocol.log"
grep -q "PROTOCOL SELFTEST PASS" "$OUT/protocol.log"
"$GODOT" --headless --path godot --script res://demo_selftest.gd > "$OUT/offline-fixture.log" 2>&1
cat "$OUT/offline-fixture.log"
grep -q "DEMO SELFTEST PASS" "$OUT/offline-fixture.log"
"$GODOT" --headless --path godot --script res://constellation_selftest.gd > "$OUT/constellation.log" 2>&1
cat "$OUT/constellation.log"
grep -q "CONSTELLATION SELFTEST PASS" "$OUT/constellation.log"
"$GODOT" --headless --path godot --script res://focus_selftest.gd > "$OUT/focus.log" 2>&1
cat "$OUT/focus.log"
grep -q "FOCUS SELFTEST PASS" "$OUT/focus.log"
"$GODOT" --headless --path godot --quit-after 600 --max-fps 60 -- --verify-demo > "$OUT/offline-renderer.log" 2>&1
cat "$OUT/offline-renderer.log"
grep -q "DEMO PASS" "$OUT/offline-renderer.log"
run() {
  local name="$1" verify="$2" expected="$3"
  shift 3
  python3 "$@" --port "$port" > "$OUT/$name-server.log" 2>&1 &
  PID=$!
  "$GODOT" --headless --path godot --quit-after 4200 --max-fps 60 -- --port "$port" "$verify" > "$OUT/$name-client.log" 2>&1
  cleanup; PID=
  cat "$OUT/$name-client.log"
  grep -q "$expected" "$OUT/$name-client.log"
  if grep -E 'SCRIPT ERROR|ERROR:' "$OUT/$name-client.log"; then exit 1; fi
  port=$((port+1))
}
run synthetic --verify-stream "STREAM PASS" scripts/demo_stream.py --period .2 --test-framing
run ampds --verify-ampds "REPLAY PASS source=AMPds2" scripts/ampds_replay.py --speed 300
run ampds_electric --verify-electricity-only "REPLAY PASS source=AMPds2" scripts/ampds_replay.py --speed 300 --electricity-only
run r1hz --verify-r1hz "REPLAY PASS source=R1Hz" scripts/r1hz_replay.py --speed 5
echo "Smoke tests passed. Logs: $OUT"
