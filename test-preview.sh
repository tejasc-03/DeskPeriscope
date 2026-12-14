#!/bin/bash
set -euo pipefail
target="$(uname -m)-apple-macosx15.0"
cd "$(dirname "$0")"
d=$(mktemp -d)
fixture=""
testpid=""
cleanup() {
    for pid in "$fixture" "$testpid"; do
        if [[ -n "$pid" ]]; then
            kill "$pid" 2>/dev/null || true
            wait "$pid" 2>/dev/null || true
        fi
    done
    rm -rf "$d"
}
trap cleanup EXIT
app="$d/Receiver.app/Contents"
mkdir -p "$app/MacOS"
echo '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.peek.testfixture</string><key>CFBundleExecutable</key><string>Receiver</string></dict></plist>' > "$app/Info.plist"
cp Tests/Receiver.txt "$d/main.swift"
xcrun swiftc -target "$target" "$d/main.swift" -o "$app/MacOS/Receiver"
xcrun clang -target "$target" -fobjc-arc -c Bridge.m -o "$d/bridge.o"
xcrun swiftc -target "$target" -D PREVIEW_TEST -swift-version 5 -import-objc-header Bridge.h ./*.swift Tests/Preview.swift "$d/bridge.o" -o "$d/PeekPreviewTest" -framework Carbon
"$d/PeekPreviewTest" > "$d/log" &
testpid=$!
for _ in {1..200}; do
    kill -0 "$testpid" 2>/dev/null || break
    if [[ -n "$fixture" ]] && grep -q 'STOP FIXTURE' "$d/log"; then
        kill "$fixture"
        wait "$fixture" || true
        fixture=""
        for _ in {1..60}; do
            kill -0 "$testpid" 2>/dev/null || break
            sleep .1
        done
        break
    elif [[ -z "$fixture" ]] && grep -q 'START FIXTURE' "$d/log"; then
        "$app/MacOS/Receiver" > "$d/events" &
        fixture=$!
    fi
    sleep .1
done
if kill -0 "$testpid" 2>/dev/null; then
    cat "$d/log"
    echo "Preview test timed out." >&2
    exit 1
fi
wait "$testpid" || { testpid=""; cat "$d/log"; exit 1; }
testpid=""
cat "$d/log" "$d/events"
for event in down drag up scroll; do grep -q "^$event (120.0, 225.0)" "$d/events"; done
