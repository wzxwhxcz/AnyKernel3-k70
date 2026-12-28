#!/usr/bin/env bash
# Fetch the pinned ZXC library, build crypto_zxc.ko, and create the Magisk ZIP.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
KDIR="${KDIR:?set KDIR to the kernel source tree (common/)}"
KBUILD_OUTPUT="${KBUILD_OUTPUT:?set KBUILD_OUTPUT to the configured kernel output directory}"
KBUILD_OUTPUT="${KBUILD_OUTPUT%/}"
OUT="${OUT:?set OUT to the output ZIP path}"
COMMIT=970603c985ff57bf0658853cc5b7886d6e768350
STAGE="$HERE/.zxc-src"
TMP="$(mktemp -d)"
PKG="$(mktemp -d)"

if [ -e "$STAGE" ]; then
	echo "refusing to overwrite existing staging path: $STAGE" >&2
	exit 1
fi
mkdir "$STAGE"
cleanup() {
  make -s -C "$KDIR" O="$KBUILD_OUTPUT" M="$HERE" clean >/dev/null 2>&1 || true
	rm -rf "$TMP" "$STAGE" "$PKG"
}
trap cleanup EXIT

git -C "$TMP" init -q
git -C "$TMP" remote add origin https://github.com/hellobertrand/zxc.git
git -C "$TMP" fetch -q --depth=1 origin "$COMMIT"
git -C "$TMP" checkout -q --detach FETCH_HEAD
test "$(git -C "$TMP" rev-parse HEAD)" = "$COMMIT"

mkdir -p "$STAGE/zxc/src/lib" "$STAGE/shim"
cp -a "$TMP/include" "$STAGE/zxc/"
for unit in zxc_common zxc_pivco_tables zxc_dispatch zxc_dict zxc_compress zxc_decompress zxc_huffman; do
	cp "$TMP/src/lib/$unit.c" "$STAGE/zxc/src/lib/"
done
cp "$TMP/src/lib/"*.h "$STAGE/zxc/src/lib/"
cp -a "$TMP/src/lib/vendors" "$STAGE/zxc/src/lib/"
cp "$TMP/contrib/linux-kernel/zxc_deps.h" "$STAGE/zxc/src/lib/zxc_deps.h"
cp "$TMP/contrib/linux-kernel/shim/"*.h "$STAGE/shim/"
# Local shims win over upstream: clang's <stdatomic.h> needs libc
# <sys/cdefs.h>, absent in kernel builds; ours maps to __atomic builtins.
cp "$HERE/shim/"*.h "$STAGE/shim/"

make -C "$KDIR" O="$KBUILD_OUTPUT" M="$HERE" ARCH=arm64 LLVM=1 modules
test -s "$HERE/crypto_zxc.ko"

mkdir -p "$PKG/zram" "$PKG/META-INF/com/google/android" "$(dirname "$OUT")"
cp "$HERE/crypto_zxc.ko" "$PKG/zram/crypto_zxc.ko"
cp "$HERE/module.prop" "$HERE/config.prop" "$HERE/service.sh" "$HERE/customize.sh" "$PKG/"
cp "$HERE/META-INF/com/google/android/"* "$PKG/META-INF/com/google/android/"
chmod 0755 "$PKG/service.sh" "$PKG/customize.sh" "$PKG/META-INF/com/google/android/update-binary"
rm -f "$OUT"
(cd "$PKG" && zip -qr "$OUT" .)
echo "built: $OUT"
