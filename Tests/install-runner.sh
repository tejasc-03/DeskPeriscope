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
  https://github.com/tejasc-03/DeskPeriscope/releases/download/v1.4.5/DeskPeriscope-1.4.5-universal.dmg
echo "c178a5a7d42c12c5ab123d172084b5dba02c2c61d0b795349a8be525b7ca22ce  $dir/previous.dmg" | shasum -a 256 -c -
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

# A script asks the installed app for a sized desktop, reads it back and removes it.
# The request starts the app when it is not running.
tool="$app/Contents/MacOS/DeskPeriscope"
field() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$@"; }
xcrun swiftc Tests/DisplaySize.swift -o "$dir/size"
"$tool" display add --width 1600 --height 1000 --app com.example.Agent --minutes 5 > "$dir/added.json"
slot=$(field "$dir/added.json" slot)
test "$(field "$dir/added.json" temporary)" = True
test "$(field "$dir/added.json" apps)" = "['com.example.Agent']"
test "$("$dir/size" "$(field "$dir/added.json" id)")" = "1600 1000"
# A temporary desktop must not be saved for the next launch.
saved=$(defaults read "$id" slots 2>/dev/null || true)
test "$(printf %s "$saved" | tr -d '() \n')" = ""
"$tool" display list > "$dir/list.json"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["displays"]; assert [x for x in d if x.get("slot")==int(sys.argv[2]) and x["virtual"]], d' "$dir/list.json" "$slot"
# Without Accessibility the app must refuse to move windows instead of guessing.
if "$tool" window move --app Finder --display "$slot" > "$dir/move.json"; then
    echo "Expected window move to fail without Accessibility or a movable window" >&2
    exit 1
fi
field "$dir/move.json" error
if "$tool" display add --width 99 2> "$dir/usage.txt"; then exit 1; fi
grep -q 640 "$dir/usage.txt"
"$tool" display remove "$slot" > "$dir/removed.json"
test "$(field "$dir/removed.json" removed)" = "$slot"
sleep 2
"$tool" display list > "$dir/list.json"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["displays"]; assert not [x for x in d if "slot" in x], d' "$dir/list.json"
pkill -x DeskPeriscope
for _ in $(seq 1 50); do pgrep -x DeskPeriscope >/dev/null || break; sleep 0.2; done
if pgrep -x DeskPeriscope >/dev/null; then
    echo "DeskPeriscope did not quit" >&2
    exit 1
fi
defaults delete "$id"
"$dir/check" "$app" setup
test "$(defaults read "$id" setupComplete)" = 0
