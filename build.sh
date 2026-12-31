#!/usr/bin/env bash
# Builds Quick Note.app (Apple Silicon + Intel) and zips it into dist/QuickNote.zip.
# Needs only the Xcode Command Line Tools:  xcode-select --install
# The first build also needs cmake and downloads DjVuLibre (see scripts/build-djvulibre.sh).
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-1.3.0}"
APP="build/Quick Note.app"

./scripts/build-djvulibre.sh
rm -rf build dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" dist

echo "→ Compiling"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" \
    -I Sources/CDjVu -Xcc -Ivendor/include -Lvendor/lib Sources/*.swift -o "build/QuickNote-$arch"
done
lipo -create build/QuickNote-arm64 build/QuickNote-x86_64 -output "$APP/Contents/MacOS/QuickNote"

echo "→ Assembling app bundle"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp vendor/licenses/* "$APP/Contents/Resources/"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "→ Signing (ad-hoc)"
codesign --force --sign - "$APP"

echo "→ Zipping"
ditto -c -k --keepParent "$APP" dist/QuickNote.zip

echo "✓ Built $APP and dist/QuickNote.zip"
