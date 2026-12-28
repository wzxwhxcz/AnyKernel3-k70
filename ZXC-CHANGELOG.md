# ZXC / zstd-lz4 change log (2026-12-27)

## Changed files

- `.github/workflows/kernel-a13-5-15.yml`: adds `use_zxc` and `use_zstd_lz4_612` to `workflow_dispatch`, `workflow_call`, and reusable-build arguments.
- `.github/workflows/build.yml`: fetches pinned lucker6 scripts/assets for the opt-in zstd/LZ4 backport; builds and uploads the standalone ZXC module ZIP after the kernel build.
- `patches/zxc-zram-module/`: ZXC legacy crypto-compress algorithm, Kbuild/module build wrapper, FurLC-style Magisk/KernelSU module metadata, installer, config and boot service.

## Key details

- ZXC source: `hellobertrand/zxc@970603c985ff57bf0658853cc5b7886d6e768350`, fetched at build time and staged with the upstream kernel shim (no upstream library copy in this repository).
- `crypto_zxc.ko` registers `cra_name="zxc"` via the 5.15 legacy `crypto_alg` compression interface; no `crypto_comp_type` is available in this API.
- Compression level defaults to 3 and is clamped at module-parameter set time to 1..3. The callback uses zram's supplied two-page buffer (no sleeping allocation); Linux 5.15 zram stores output at least one page long as a raw page.
- `zxc-zram-module.zip` contains `zram/crypto_zxc.ko`, `config.prop`, `service.sh`, `customize.sh`, `module.prop`, and `META-INF/`; it is a separate artifact, not part of AnyKernel3.
- FurLC layout was checked against public `FurLC/ZRAM-Module` v1.3.0 sources. The module only loads the crypto algorithm and configures zram0; it does not replace the kernel's zram driver.
- The zstd/LZ4 option is limited to `android13-5.15.227`, using pinned lucker6 main revision `0b3e0941712e5917640073cb3f72e41bf90b0894` and upstream hash/patch checks. Log states zstd 1.5.7 from Linux v6.15 (not v6.12's 1.5.6) and LZ4 v1.11.1.
- `use_zram` and `use_zstd_lz4_612` fail early together because the existing local LZ4/LZ4K overlay conflicts with the LZ4 backport and has not been reconciled.

## Validation / remaining risk

- Workflow YAML parsing and input-count checks are run separately after edits.
- Full kernel/module build was not run locally; the `.ko` must match the built/running kernel's vermagic and exported symbols. Android device boot and zram initialization remain untested.
