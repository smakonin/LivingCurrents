#!/bin/zsh
set -e
cd "${0:A:h}"
mkdir -p web
GODOT=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
"$GODOT" --headless --path godot --editor --import --quit
"$GODOT" --headless --path godot --export-release Web ../web/index.html
