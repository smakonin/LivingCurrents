#!/bin/zsh
set -e
cd "${0:A:h}"
./build-web.command
for file in index.html index.js index.wasm index.pck index.png index.icon.png index.apple-touch-icon.png index.audio.worklet.js index.audio.position.worklet.js; do
  cp "web/$file" "docs/$file"
done
touch docs/.nojekyll
cp LICENSE docs/LICENSE.txt
