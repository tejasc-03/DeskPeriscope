#!/bin/bash
# No capture, window management, screen changes, or Accessibility access.
set -euo pipefail
cd "$(dirname "$0")"
target="$(uname -m)-apple-macosx15.0"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

for script in build.sh package.sh test*.sh; do bash -n "$script"; done
xcrun swiftc -target "$target" -swift-version 5 Quality.swift Screens.swift Tests/QualityTests.swift -o "$out/QualityTests"
"$out/QualityTests"
xcrun swiftc -target "$target" -swift-version 5 Pointer.swift Tests/PointerMappingTests.swift -o "$out/PointerMappingTests"
"$out/PointerMappingTests"

xcrun swiftc -target "$target" -swift-version 5 SetupState.swift Tests/SetupTests.swift -o "$out/SetupTests"
"$out/SetupTests"

xcrun swiftc -target "$target" -swift-version 5 Screens.swift WindowReturn.swift Tests/ReturnTests.swift -o "$out/ReturnTests"
"$out/ReturnTests"

xcrun swiftc -target "$target" -swift-version 5 Screens.swift WindowReturn.swift Placement.swift Tests/PlacementTests.swift -o "$out/PlacementTests"
"$out/PlacementTests"

xcrun swiftc -target "$target" -swift-version 5 AgentCommand.swift Tests/AgentTests.swift -o "$out/AgentTests"
"$out/AgentTests"

# Compile the interactive paths without launching their apps.
check_harness() {
    xcrun swiftc -target "$target" -swift-version 5 -typecheck -import-objc-header Bridge.h ./*.swift "$@"
}
check_harness -D PREVIEW_TEST Tests/Preview.swift
check_harness -D SPACE_TEST Tests/Spaces.swift
check_harness -D MONITOR_TEST
cp Tests/Receiver.txt "$out/main.swift"
xcrun swiftc -target "$target" -swift-version 5 -typecheck "$out/main.swift"
echo "Interactive harnesses type-checked"
