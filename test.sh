#!/usr/bin/env bash
# Runs the file-format tests and the headless editor tests.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
./scripts/build-djvulibre.sh
DJVU=(-I Sources/CDjVu -Xcc -Ivendor/include -Lvendor/lib)
echo "── Format tests"
swiftc -swift-version 5 Sources/Style.swift Sources/NoteFormat.swift Tests/FormatTests/main.swift -o build/format-tests
./build/format-tests
echo "── Editor tests"
swiftc -swift-version 5 "${DJVU[@]}" $(ls Sources/*.swift | grep -v main.swift) Tests/EditorTests/main.swift -o build/editor-tests
./build/editor-tests
echo "── Quick Note++ tests"
swiftc -swift-version 5 "${DJVU[@]}" $(ls Sources/*.swift | grep -v main.swift) Tests/OfficeTests/main.swift -o build/office-tests
./build/office-tests build
echo "── DjVu tests"
swiftc -swift-version 5 "${DJVU[@]}" $(ls Sources/*.swift | grep -v main.swift) Tests/DjVuTests/main.swift -o build/djvu-tests
./build/djvu-tests Tests/sample.djvu
