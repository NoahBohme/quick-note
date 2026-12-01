#!/usr/bin/env bash
# Runs the file-format tests and the headless editor tests.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
echo "── Format tests"
swiftc -swift-version 5 Sources/Style.swift Sources/NoteFormat.swift Tests/FormatTests/main.swift -o build/format-tests
./build/format-tests
echo "── Editor tests"
swiftc -swift-version 5 $(ls Sources/*.swift | grep -v main.swift) Tests/EditorTests/main.swift -o build/editor-tests
./build/editor-tests
echo "── Quick Note++ tests"
swiftc -swift-version 5 $(ls Sources/*.swift | grep -v main.swift) Tests/OfficeTests/main.swift -o build/office-tests
./build/office-tests build
