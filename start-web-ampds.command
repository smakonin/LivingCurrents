#!/bin/zsh
set -e
cd "${0:A:h}"
test -f web/index.html || ./build-web.command
python3 scripts/ampds_replay.py --port 8769 "$@" &
PRODUCER=$!
trap 'kill "$PRODUCER" 2>/dev/null || true' EXIT
echo 'Open http://127.0.0.1:8779/ in your browser.'
python3 scripts/web_bridge.py --port 8779 --allow tcp://127.0.0.1:8769
