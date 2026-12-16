#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
sed 's/^@main @MainActor final class App/@MainActor final class App/' Sources/App.swift > .build/WindowTestApp.swift
sources=()
for file in Sources/*.swift; do
    [[ "$file" == Sources/App.swift ]] || sources+=("$file")
done
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx15.0" -module-cache-path .build/modules -parse-as-library "${sources[@]}" .build/WindowTestApp.swift Tests/ControlWindowTest.swift -o .build/window-test
.build/window-test
