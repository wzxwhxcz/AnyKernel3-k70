# iorap2 background readahead suppression (5.15.227)

`mm/bg_readahead_tune.c` needs `<linux/pagemap.h>` for `struct
readahead_control` (its full definition + ->ra lives there in 5.15, not in
mm/internal.h).

`0001-mm-bg-readahead-suppress-batch50.patch` — port of Xiaomi iorap2.ko's
constant suppression half ("mi_lb_*", the part that needs no user-/dev/iorap
contract), validated on vermeer 5.15 by Sailboat Batch 50
(fanziyun/Sailboat_kernel_5.15 @ 329dc04; A/B ~-35% background I/O, cold
start unchanged). Adds only:

  mm/bg_readahead_tune.c      four handlers on existing vendor hooks:
                              android_vh_should_fault_around,
                              android_vh_do_async_mmap_readahead,
                              android_vh_ra_tuning_max_page,
                              android_vh_tune_mmap_readaround
  mm/Kconfig                  CONFIG_BG_READAHEAD_SUPPRESS (bool, default y)
  mm/Makefile                 obj-$(CONFIG_BG_READAHEAD_SUPPRESS)

No struct/KMI change, no exported symbols. Suppression applies to non-RT
tasks in the cpuset v1 "background" group with nvcsw > 99 (young tasks stay
exempt so cold-start bursts still get their readahead). Knobs for A/B:
/sys/module/bg_readahead_tune/parameters/{suppress,nvcsw_min} (0644).

Deliberately NOT ported: iorap2 collect/compile/preread half (Stage 2,
/dev/iorap ioctl + iorapd V2/V3 handshake), per-UID exemption bitmap, and
Sailboat's later lowmem gating (all outside the Batch 50 A/B result).
