# zram multi-compression + recompression backport (5.15.227)

Kernel-side stack for `use_multicomp=true` (android13-5.15.227 only):

1. `0001-zram-multicomp-backport-6.6.patch` — lucker6/ayn-thor-gki-kernel
   `patches/zram/zram_recomp_android13-5.15.patch` (main @ 0b3e094), verbatim.
   Ports the 6.3+ zram multi-compression/recompression series (Sergey
   Senozhatsky) onto android13-5.15.227, base ACK android15-6.6 @ 79b0613b1469.
   Touches drivers/block/zram/*, include/linux/zsmalloc.h + mm/zsmalloc.c
   (`zs_lookup_class_index` hunk of upstream 7c2af309abd2), zram.rst.
2. zstd 1.5.7 backport — `add_zstd.sh` + `zstd/` (same lucker6 repo), pinned
   torvalds/linux v6.15 commit 0ff41df1cb26, MANIFEST-verified; replaces
   lib/zstd + include/linux/zstd*.h and applies `zstd/zstd_5.15_compat.patch`
   + `zstd_crypto_level_param.patch`. **zstd only** — lib/lz4 and
   include/linux/lz4.h are untouched, so it composes with the SukiSU
   LZ4K/LZ4KD overlay (`use_zram=true`).
3. `0002-lz4k-oplus-on-multicomp-5.15.patch` — SukiSU_patch 5.15
   `lz4kd.patch` + `lz4k_oplus.patch` re-based onto the multi-comp tree:
   only their two zram Kconfig hunks and the lib/Kconfig LZ4 hunk needed new
   context (multi-comp rewrote the ZRAM depends line and the ZSTD Kconfig
   block); all other hunks are the originals. Enables LZ4K/LZ4KD/LZ4K_oplus
   crypto algorithms and pins the default zram compressor to lz4kd.
4. `0003-recompress-waste-fix.patch` — our fix for the unfixed upstream
   waste: zram_recompress() calls zram_free_page() on success, which zeroes
   ac_time; mark_idle() then treats the recompressed page as infinitely old
   and re-hands it to every later sweep (and every sweep pays a slot lock +
   decompress before the priority loop rejects it). Same shape as Sailboat
   batch47 "recomp skip": refresh ac_time after successful recompression and
   skip slots with no compressor above their current priority. Upstream
   through at least v6.12 still has neither.

Apply order in CI: 0001 → add_zstd.sh → 0002 → 0003 (must keep: 0002's
lib/Kconfig hunk expects the post-zstd Kconfig, and add_zstd's hunk expects
the pre-0002 one). The user-space trigger is `patches/zram-multicomp-module/`.
