#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
xcrun clang -fobjc-arc -c Bridge.m -o "$out/bridge.o"
xcrun swiftc -swift-version 5 -import-objc-header Bridge.h Screens.swift WindowReturn.swift \
    Tests/ReturnWindow.swift "$out/bridge.o" -o "$out/ReturnWindow"
"$out/ReturnWindow"
