#!/bin/bash
# Builds locally. No installation, keychain edits, launch, or permission prompts.
set -euo pipefail
cd "$(dirname "$0")"
target="$(uname -m)-apple-macosx15.0"

mkdir -p build
out="$(mktemp -d build/.peek.XXXXXXXX)"
trap 'rm -rf "$out"' EXIT
app="$out/DeskPeriscope.app"
dest="build/DeskPeriscope.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$out/Peek.iconset"
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
cp Icon.txt "$out/Icon.swift"
xcrun swift "$out/Icon.swift" "$out/Peek.iconset"
iconutil -c icns "$out/Peek.iconset" -o "$app/Contents/Resources/Peek.icns"
xcrun clang -target "$target" -fobjc-arc -c Bridge.m -o "$out/bridge.o"
xcrun swiftc -target "$target" -swift-version 5 -O -import-objc-header Bridge.h ./*.swift "$out/bridge.o" \
    -framework Carbon -o "$app/Contents/MacOS/DeskPeriscope"

# A dash selects ad-hoc signing. Local builds are not notarized releases.
codesign --force --sign "${SIGNING_IDENTITY:--}" --timestamp=none "$app"
codesign --verify --strict "$app"

# Replace the complete bundle only after success. Don't merge stale resources.
if [[ -e "$dest" || -L "$dest" ]]; then
    mv "$dest" "$out/previous.app"
fi
if ! mv "$app" "$dest"; then
    if [[ -e "$out/previous.app" || -L "$out/previous.app" ]]; then
        mv "$out/previous.app" "$dest"
    fi
    exit 1
fi
echo "Built $dest"
