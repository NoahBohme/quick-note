#!/usr/bin/env bash
# Builds Quick Note.app (Apple Silicon + Intel) and zips it into dist/QuickNote.zip.
# Needs only the Xcode Command Line Tools:  xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-1.0.0}"
APP="build/Quick Note.app"

rm -rf build dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" dist

echo "→ Compiling"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" Sources/*.swift -o "build/QuickNote-$arch"
done
lipo -create build/QuickNote-arm64 build/QuickNote-x86_64 -output "$APP/Contents/MacOS/QuickNote"

echo "→ Assembling app bundle"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "→ Signing (ad-hoc)"
codesign --force --sign - "$APP"

echo "→ Zipping"
ditto -c -k --keepParent "$APP" dist/QuickNote.zip

echo "✓ Built $APP and dist/QuickNote.zip"
