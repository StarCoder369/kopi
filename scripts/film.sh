#!/bin/zsh
# Records the website's clips from a timed lyric file, with the parade effects.
#   scripts/film.sh demo/saints.lrc            writes into site/media
#   scripts/film.sh <file.lrc> <folder>        writes somewhere else
set -euo pipefail
cd "$(dirname "$0")/.."
lyrics=${1:?usage: scripts/film.sh <file.lrc> [folder]}
out=${2:-site/media}
[[ -f $lyrics ]] || { print "no such file: $lyrics"; exit 1 }
grep -q '(line ' $lyrics && { print "fill in the (line N) places in $lyrics first"; exit 1 }
# Built in a copy with the published practice song, so an edited Demo.swift cannot break the
# checks or end up in the recording.
work=$(mktemp -d "${TMPDIR:-/tmp}/kopi-film.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp -R Sources scripts assets VERSION "$work/"
git show HEAD:Sources/LyricsCore/Demo.swift > "$work/Sources/LyricsCore/Demo.swift"
"$work/scripts/build.sh"
"$work/build/Kopi.app/Contents/MacOS/Kopi" --film "${out:A}" --lyrics "${lyrics:A}"
