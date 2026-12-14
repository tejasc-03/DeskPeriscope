#!/bin/bash
# A fresh, disposable hosted macOS session only. Never modify a user's preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
id=io.github.tejasc-03.DeskPeriscope
if defaults read "$id" >/dev/null 2>&1 || pgrep -x DeskPeriscope >/dev/null; then
    echo "Expected a fresh runner" >&2
    exit 1
fi
dir=$(mktemp -d)
app="$dir/Applications/DeskPeriscope.app"
mkdir "$dir/Applications" "$dir/mount"
xcrun swiftc Tests/InstalledApp.swift -o "$dir/check"
curl -fsSL --retry 3 --max-time 90 -o "$dir/previous.dmg" \
  https://github.com/tejasc-03/DeskPeriscope/releases/download/v1.4.4/DeskPeriscope-1.4.4-universal.dmg
echo "dbc10534df52a3c0ee34454aef569c966320fd0e7740503739cf85c78f4be077  $dir/previous.dmg" | shasum -a 256 -c -
install_image() {
    hdiutil attach -readonly -quiet -nobrowse -noautoopen -mountpoint "$dir/mount" "$1"
    ditto "$dir/mount/DeskPeriscope.app" "$app"
    hdiutil detach -quiet "$dir/mount"
    codesign --verify --strict --all-architectures "$app"
}
install_image "$dir/previous.dmg"
"$dir/check" "$app" setup
test "$(defaults read "$id" setupComplete)" = 0
mv "$app" "$dir/old"
mkdir -p "$dir/mount"
install_image build/DeskPeriscope-*-universal.dmg
"$dir/check" "$app" setup
test "$(defaults read "$id" setupComplete)" = 0
defaults write "$id" setupComplete -bool true
defaults write "$id" hidden -bool true
"$dir/check" "$app" hidden
test "$(defaults read "$id" setupComplete)" = 1
defaults delete "$id"
"$dir/check" "$app" setup
test "$(defaults read "$id" setupComplete)" = 0
