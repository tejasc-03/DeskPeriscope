#!/bin/bash
# Build from a clean allowlist. Only the files below enter the Pages artifact.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
tmp=$(mktemp -d build/.site.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp"/media
cp site/{index.html,style.css,icon.svg,poster.jpg} "$tmp/"
for asset in desktop.png phone.png demo.mp4; do
    test -s "docs/media/$asset" || { echo "Missing docs/media/$asset" >&2; exit 1; }
    cp "docs/media/$asset" "$tmp/media/"
done
if [[ -e build/site || -L build/site ]]; then
    mv build/site "$tmp.previous"
fi
if ! mv "$tmp" build/site; then
    if [[ -e "$tmp.previous" || -L "$tmp.previous" ]]; then
        mv "$tmp.previous" build/site
    fi
    exit 1
fi
rm -rf "$tmp.previous"
echo "Built build/site"
