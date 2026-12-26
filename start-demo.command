#!/bin/zsh
set -e
cd "${0:A:h}"
PORT=${EOC_PORT:-8769}
python3 scripts/demo_stream.py --port "$PORT" &
PRODUCER=$!
trap 'kill "$PRODUCER" 2>/dev/null || true' EXIT
sleep 0.3
if ! kill -0 "$PRODUCER" 2>/dev/null; then
  echo "Demo producer failed (port already in use?)"
  exit 1
fi
/Applications/Godot.app/Contents/MacOS/Godot --path godot -- --host 127.0.0.1 --port "$PORT"
