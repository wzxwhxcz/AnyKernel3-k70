#!/usr/bin/env bash
# Build crypto_zxc.ko against a prepared GKI kernel tree and assemble the
# FurLC/ZRAM-Module style SukiSU/Magisk module zip.
# Usage: KDIR=/path/to/kernel/common OUT=/path/to/out ./build-zxc-module.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
KDIR="${KDIR:?set KDIR to the prepared kernel tree (common/)}"
OUT="${OUT:-$HERE/out}"
ZXC_COMMIT="${ZXC_COMMIT:-970603c985ff57bf0658853cc5b7886d6e768350}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

git clone --quiet https://github.com/hellobertrand/zxc "$WORK/zxc-up"
git -C "$WORK/zxc-up" checkout --quiet "$ZXC_COMMIT"

mkdir -p "$WORK/build" "$OUT"
cp -a "$HERE/src/." "$WORK/build/"
cp -a "$WORK/zxc-up" "$WORK/build/zxc"
cp -a "$WORK/zxc-up/contrib/linux-kernel/shim" "$WORK/build/shim"
cp "$WORK/zxc-up/contrib/linux-kernel/zxc_deps.h" "$WORK/build/zxc/src/lib/zxc_deps.h"

make -C "$KDIR" O="${KBUILD_OUTPUT:?set KBUILD_OUTPUT to configured kernel out dir}" M="$WORK/build" ARCH=arm64 LLVM=1 modules
test -f "$WORK/build/crypto_zxc.ko"

# Assemble module zip: zram/zram.ko + config.prop (FurLC/ZRAM-Module layout)
PKG="$WORK/pkg"
mkdir -p "$PKG/zram" "$PKG/META-INF/com/google/android"
cp "$WORK/build/crypto_zxc.ko" "$PKG/zram/zram.ko"
cp "$HERE/module.prop" "$HERE/config.prop" "$HERE/service.sh" "$HERE/customize.sh" "$PKG/"
printf '#MAGISK\n' > "$PKG/META-INF/com/google/android/updater-script"
cp "$HERE/update-binary" "$PKG/META-INF/com/google/android/update-binary" 2>/dev/null || \
  printf '#!/sbin/sh\n# SukiSU/KernelSU installs module zips natively; Magisk uses its own installer.\nexit 0\n' \
  > "$PKG/META-INF/com/google/android/update-binary"
(cd "$PKG" && zip -qr "$OUT/zxc-zram-module.zip" .)
echo "built: $OUT/zxc-zram-module.zip"
