# ZXC ZRAM module (SukiSU/Magisk)

FurLC/ZRAM-Module layout: module zip contains `zram/zram.ko`
(compiled `crypto_zxc.ko`) + `config.prop` (`ZRAM_ALGO`/`ZRAM_SIZE`);
`service.sh` insmods the .ko at boot and initialises zram.

ZXC (hellobertrand/zxc, pinned commit in `build-zxc-module.sh`)
compresses slowly and decompresses fast. Level is clamped to 1..3
(default 3, `zxc_level` module param): levels 6-7 peak at 12.3 KiB
kernel stack, decoding peaks at 4.5 KiB at any level. Scalar paths
only (upstream contrib/linux-kernel shim). Incompressible pages fall
back to uncompressed storage via -ENOSPC.

Build: `KDIR=<prepared kernel common/> ./build-zxc-module.sh`
produces `out/zxc-zram-module.zip`. The .ko must match the running
kernel's vermagic/KMI; build it in the same workflow run as the kernel.
