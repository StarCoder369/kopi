#!/bin/zsh
# Renders the icon candidates into build/icons. Run scripts/build.sh once first (it writes the overlay).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/icons
flags=(-swift-version 5 -target arm64-apple-macosx14.2 -parse-as-library)
[[ -f build/overlay.yaml ]] && flags+=(-vfsoverlay $PWD/build/overlay.yaml -Xcc -ivfsoverlay -Xcc $PWD/build/overlay.yaml)
swiftc $flags -o build/render-icons design/icons.swift
build/render-icons build/icons
