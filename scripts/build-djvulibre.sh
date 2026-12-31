#!/usr/bin/env bash
# Builds DjVuLibre (and the JPEG decoder it uses) as universal static libraries in vendor/.
# Runs once; build.sh and test.sh call it when vendor/ is missing. Needs cmake for libjpeg-turbo.
set -euo pipefail
cd "$(dirname "$0")/.."

DJVU_VERSION=3.5.30
DJVU_SHA=ee5e457d4cfebe566f94b99e5e3d3cc7f5c79ddb741c2ac2ba2e456f00329644
DJVU_URL="https://downloads.sourceforge.net/project/djvu/DjVuLibre/$DJVU_VERSION/djvulibre-$DJVU_VERSION.tar.gz"
JPEG_VERSION=3.2.2
JPEG_SHA=6d47c2b56790451c118a7a5d6a905c7a0f0ca51ba7adeaf5321f576d95ed385a
JPEG_URL="https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/$JPEG_VERSION/libjpeg-turbo-$JPEG_VERSION.tar.gz"
MIN_MACOS=13.0

OUT="$PWD/vendor"
[ -f "$OUT/lib/libdjvulibre.a" ] && [ -f "$OUT/lib/libjpeg.a" ] && exit 0
command -v cmake >/dev/null || { echo "cmake is needed once: brew install cmake"; exit 1; }

WORK="$(mktemp -d)"
fetch() { # url sha name
  curl -fsSL "$1" -o "$WORK/$3.tar.gz"
  echo "$2  $WORK/$3.tar.gz" | shasum -a 256 -c - >/dev/null
  mkdir "$WORK/$3"
  tar xzf "$WORK/$3.tar.gz" -C "$WORK/$3" --strip-components 1
}
echo "→ Downloading DjVuLibre $DJVU_VERSION and libjpeg-turbo $JPEG_VERSION"
fetch "$DJVU_URL" "$DJVU_SHA" djvulibre
fetch "$JPEG_URL" "$JPEG_SHA" jpeg

JOBS="$(sysctl -n hw.ncpu)"
SDK="$(xcrun --show-sdk-path)"
trap 'status=$?; [ $status -ne 0 ] && [ -f "$WORK/log" ] && tail -40 "$WORK/log"; rm -rf "$WORK"' EXIT
for arch in arm64 x86_64; do
  echo "→ Building for $arch"
  prefix="$WORK/out-$arch"
  (
    cmake -S "$WORK/jpeg" -B "$WORK/jpeg-$arch" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" \
      -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_SYSTEM_NAME=Darwin \
      -DCMAKE_SYSTEM_PROCESSOR="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET="$MIN_MACOS" \
      -DENABLE_SHARED=OFF -DWITH_SIMD=OFF -DWITH_TURBOJPEG=OFF
    cmake --build "$WORK/jpeg-$arch" --target jpeg-static -j "$JOBS"
    mkdir -p "$prefix/lib" "$prefix/include"
    cp "$WORK/jpeg-$arch/libjpeg.a" "$prefix/lib/"
    cp "$WORK/jpeg-$arch/jconfig.h" "$WORK"/jpeg/src/{jpeglib,jmorecfg,jerror}.h "$prefix/include/"

    mkdir "$WORK/djvu-$arch"
    cd "$WORK/djvu-$arch"
    flags="-arch $arch -isysroot $SDK -mmacosx-version-min=$MIN_MACOS"
    CC=clang CXX=clang++ CFLAGS="-O2 $flags" CXXFLAGS="-O2 $flags" LDFLAGS="$flags" \
      JPEG_CFLAGS="-I$prefix/include" JPEG_LIBS="$prefix/lib/libjpeg.a" \
      ../djvulibre/configure --host="${arch/arm64/aarch64}-apple-darwin" --prefix="$prefix" \
      --disable-shared --enable-static --disable-xmltools --disable-desktopfiles
    grep -q "define HAVE_JPEG 1" config.h
    make -C libdjvu -j "$JOBS"
    # DjVuLibre's own archive nests libjpeg.a and is unusable, so pack the objects ourselves.
    /usr/bin/libtool -static -o "$prefix/lib/libdjvulibre.a" libdjvu/*.o
  ) >"$WORK/log" 2>&1
done

rm -rf "$OUT"
mkdir -p "$OUT/lib" "$OUT/include" "$OUT/licenses"
for lib in libdjvulibre.a libjpeg.a; do
  lipo -create "$WORK/out-arm64/lib/$lib" "$WORK/out-x86_64/lib/$lib" -output "$OUT/lib/$lib"
done
mkdir "$OUT/include/libdjvu"
cp "$WORK"/djvulibre/libdjvu/{ddjvuapi,miniexp}.h "$OUT/include/libdjvu/"
cp "$WORK/djvulibre/COPYING" "$OUT/licenses/DjVuLibre-GPL.txt"
cp "$WORK/jpeg/LICENSE.md" "$OUT/licenses/libjpeg-turbo.md"
echo "✓ Built vendor/"
