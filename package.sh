#!/bin/bash
# Package an existing universal build. Never install, launch or grant permissions.
set -euo pipefail
cd "$(dirname "$0")"
app=build/DeskPeriscope.app
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
name="DeskPeriscope-$version-universal.dmg"
out=$(mktemp -d)
mount="$out/DeskPeriscope"
detach() {
    hdiutil detach "$mount" -quiet || { sleep 2; hdiutil detach "$mount" -quiet; }
}
cleanup() {
    if [[ -e "$mount/." ]] && [[ $(stat -f %d "$mount") != "$(stat -f %d "$out")" ]]; then
        detach || { echo "Could not detach $mount" >&2; return 1; }
    fi
    rm -rf "$out"
}
trap cleanup EXIT
verify_app() {
    codesign --verify --strict --all-architectures "$1"
    cmp Info.plist "$1/Contents/Info.plist"
    for arch in arm64 x86_64; do
        xcrun lipo -archs "$1/Contents/MacOS/DeskPeriscope" | grep -w "$arch"
        xcrun vtool -arch "$arch" -show-build "$1/Contents/MacOS/DeskPeriscope" | grep -E 'minos 15(\.0)?$'
    done
}
verify_app "$app"
python3 -m venv "$out/env"
"$out/env/bin/python" -m pip --disable-pip-version-check install --only-binary=:all: --require-hashes -r packaging/requirements.txt
xcrun swift packaging/Background.swift "$out/background.tiff"
mkdir "$mount"
hdiutil create -quiet -size 64m -fs HFS+ -volname DeskPeriscope "$out/writable.dmg"
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$mount" "$out/writable.dmg"
ditto "$app" "$mount/DeskPeriscope.app"
ln -s /Applications "$mount/Applications"
cp "$out/background.tiff" "$mount/.background.tiff"
cp "$app/Contents/Resources/Peek.icns" "$mount/.VolumeIcon.icns"
xcrun SetFile -a C "$mount"
"$out/env/bin/python" packaging/layout.py "$mount"
detach
hdiutil convert -quiet "$out/writable.dmg" -format UDZO -o "$out/$name"
hdiutil verify -quiet "$out/$name"
mkdir -p "$mount"
hdiutil attach -readonly -quiet -nobrowse -noautoopen -mountpoint "$mount" "$out/$name"
test "$(readlink "$mount/Applications")" = /Applications
test -s "$mount/.DS_Store"
test -s "$mount/.background.tiff"
ditto "$mount/DeskPeriscope.app" "$out/DeskPeriscope.app"
detach
verify_app "$out/DeskPeriscope.app"
cmp "$app/Contents/MacOS/DeskPeriscope" "$out/DeskPeriscope.app/Contents/MacOS/DeskPeriscope"
mv "$out/$name" build/
(cd build && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
