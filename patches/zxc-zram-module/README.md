# ZXC zram crypto module

This is a Magisk/KernelSU (including SukiSU) module ZIP following the
layout in [FurLC/ZRAM-Module](https://github.com/FurLC/ZRAM-Module):
`module.prop`, `config.prop`, `service.sh`, `customize.sh`, `META-INF/`, and
`zram/crypto_zxc.ko`. At boot, `service.sh` loads the algorithm module and
initializes zram0 from `ZRAM_ALGO` / `ZRAM_SIZE` in `config.prop`.

ZXC compresses slowly and decompresses quickly. Module parameter `zxc_level`
defaults to 3 and is clamped to 1..3: upstream reports up to 12.3 KiB stack
at levels 6-7 versus 4.5 KiB for decompression. The module uses scalar code.
It writes into zram's supplied two-page buffer and returns the encoded length;
Linux 5.15 zram stores output at least one page long as an uncompressed page.

The build script fetches `hellobertrand/zxc` at fixed commit
`970603c985ff57bf0658853cc5b7886d6e768350`; it stages only the seven library
translation units, their headers and the upstream kernel shim. No upstream
source is copied into this repository. The workflow builds the module against
the same kernel output and uploads `zxc-zram-module.zip` as a separate artifact.
The `.ko` must match the running kernel's vermagic and exported symbols.

This is unrelated to SUSFS and NoMount.
