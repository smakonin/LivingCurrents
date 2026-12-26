#!/bin/zsh
set -e
cd "${0:A:h}"
PORT=${EOC_PORT:-8769}
python3 scripts/ampds_replay.py --port "$PORT" "$@" &
PRODUCER=$!
trap 'kill "$PRODUCER" 2>/dev/null || true' EXIT
/Applications/Godot.app/Contents/MacOS/Godot --path godot -- --host 127.0.0.1 --port "$PORT"
