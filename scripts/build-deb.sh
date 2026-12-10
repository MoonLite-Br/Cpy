#!/bin/sh
# Build a .deb for cpy (Debian / Ubuntu). From the repo root:
#
#   ./scripts/build-deb.sh [version]                 # native build
#
# Cross-build for another architecture (needs the matching cross compiler):
#
#   DEB_ARCH=arm64 CC=aarch64-linux-gnu-gcc   ./scripts/build-deb.sh 1.13.0
#   DEB_ARCH=armhf CC=arm-linux-gnueabihf-gcc ./scripts/build-deb.sh 1.13.0
#   DEB_ARCH=i386  CC=i686-linux-gnu-gcc      ./scripts/build-deb.sh 1.13.0
#
# HTTPS needs OpenSSL dev headers for the *target* arch; without them the
# build still works, just without https:// (the package then has no libssl dep).
set -e
cd "$(dirname "$0")/.."
VER="${1:-1.13.0}"
TMP="${TMPDIR:-/tmp}/cpy-deb-$$"
CC="${CC:-cc}"

# Debian architecture name
ARCH="${DEB_ARCH:-}"
if [ -z "$ARCH" ]; then
  ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
fi
case "$ARCH" in
  x86_64)          ARCH=amd64 ;;
  aarch64)         ARCH=arm64 ;;
  armv7l|armv8l|arm) ARCH=armhf ;;
  i686|i586|x86)   ARCH=i386 ;;
esac
case "$ARCH" in
  amd64|arm64|armhf|i386) ;;
  *) echo "unsupported DEB_ARCH: $ARCH (use amd64, arm64, armhf or i386)" >&2; exit 2 ;;
esac

make clean 2>/dev/null || true
make CC="$CC"
test -x bin/cpy

# strip with the matching toolchain when we can find it
STRIP_BIN=$(printf '%s' "$CC" | sed -n 's/gcc$/strip/p; s/clang$/strip/p')
[ -n "$STRIP_BIN" ] || STRIP_BIN=strip
if [ -z "$DEB_ARCH" ] || [ -n "$(printf '%s' "$CC" | sed -n 's/gcc$/&/p')" ]; then
  if command -v "$STRIP_BIN" >/dev/null 2>&1; then "$STRIP_BIN" bin/cpy || true; fi
fi

rm -rf "$TMP"
mkdir -p "$TMP/DEBIAN" "$TMP/usr/bin" "$TMP/usr/share/cpy/selfhost" "$TMP/usr/share/doc/cpy"

install -m 0755 bin/cpy "$TMP/usr/bin/cpy"
cp -a selfhost/. "$TMP/usr/share/cpy/selfhost/"
printf '#!/bin/sh\nexec /usr/bin/cpy /usr/share/cpy/selfhost/aotc.cpi "$@"\n' > "$TMP/usr/bin/aotc"
chmod 0755 "$TMP/usr/bin/aotc"

cp LICENSE "$TMP/usr/share/doc/cpy/copyright" 2>/dev/null || true
printf 'cpy (%s-1) unstable; urgency=medium\n\n  * Package upstream %s\n\n -- moonlite-admin <moonlite-admin@users.noreply.github.com>  %s\n' \
  "$VER" "$VER" "$(date -R)" > "$TMP/usr/share/doc/cpy/changelog.Debian"
gzip -9nf "$TMP/usr/share/doc/cpy/changelog.Debian"

SIZE=$(du -sk "$TMP" | cut -f1)

DEPS="libc6"
# readelf works on any target architecture (ldd does not)
if readelf -d bin/cpy 2>/dev/null | grep -q 'NEEDED.*libssl'; then
  DEPS="$DEPS, libssl3 | libssl1.1"
fi

cat > "$TMP/DEBIAN/control" <<CTL
Package: cpy
Version: $VER-1
Section: interpreters
Priority: optional
Architecture: $ARCH
Maintainer: moonlite-admin <moonlite-admin@users.noreply.github.com>
Depends: $DEPS
Installed-Size: $SIZE
Homepage: https://github.com/MoonLite-Br/Cpy
Description: Python-syntax interpreter written in portable C
 cpy runs Python-like programs (.cpi files) through a from-scratch
 interpreter in C. One binary, optional HTTPS via OpenSSL.
CTL

mkdir -p build
OUT="build/cpy_${VER}-1_${ARCH}.deb"
# dpkg-deb writes more reliably under /tmp on some FS
dpkg-deb --root-owner-group --build "$TMP" "/tmp/cpy_${VER}-1_${ARCH}.deb"
cp "/tmp/cpy_${VER}-1_${ARCH}.deb" "$OUT"
rm -rf "$TMP" "/tmp/cpy_${VER}-1_${ARCH}.deb"
ls -la "$OUT"
echo "Install: sudo dpkg -i $OUT"
