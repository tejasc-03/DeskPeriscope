#!/bin/bash
set -euo pipefail
target="$(uname -m)-apple-macosx15.0"
cd "$(dirname "$0")"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
xcrun clang -target "$target" -fobjc-arc -c Bridge.m -o "$out/bridge.o"
xcrun swiftc -target "$target" -D MONITOR_TEST -swift-version 5 -import-objc-header Bridge.h ./*.swift "$out/bridge.o" -o "$out/PeekMonitorTest" -framework Carbon
"$out/PeekMonitorTest" --monitor-test
