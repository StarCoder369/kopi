#!/bin/zsh
# Turns the rendered E2 icon into assets/Kopi.icns and the menu bar glyph. Run after design/render.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
set=build/icons/Kopi.iconset
rm -rf $set; mkdir -p $set assets
for pair in 16:16x16 32:16x16@2x 32:32x32 64:32x32@2x 128:128x128 256:128x128@2x 256:256x256 512:256x256@2x 512:512x512 1024:512x512@2x; do
  cp build/icons/icns-${pair%%:*}.png $set/icon_${pair#*:}.png
done
iconutil -c icns $set -o assets/Kopi.icns
cp build/icons/menu-bar.png assets/MenuBar.png
echo "wrote assets/Kopi.icns and assets/MenuBar.png"
