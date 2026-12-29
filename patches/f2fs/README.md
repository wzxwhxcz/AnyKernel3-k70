# F2FS ATGC two small fixes (android13-5.15.227)

`0001-f2fs-urgent-gc-defrag-atgc-fixes.patch` — two upstream torvalds/linux
fixes, both ported verbatim (the AOSP android13-5.15-lts tree carries ATGC,
so both are applicable; only the second lives in fs/f2fs/segment.c here
instead of data.c):

1. `296b8cb34e65` "f2fs: fix to avoid use GC_AT when setting gc_mode as
   GC_URGENT_LOW or GC_URGENT_MID" — `select_gc_type()` (fs/f2fs/gc.c):
   urgent-low/mid now force the cost-benefit GC approach and override
   age-threshold GC, so an urgent GC request is no longer displaced by the
   much smaller ATGC batches.
2. `21327a042dd9` "f2fs: fix to avoid use SSR allocate when do defragment" —
   `__get_segment_type_6()`: exclude FI_OPU_WRITE inodes from
   CURSEG_ALL_DATA_ATGC, so a defragment writeback can no longer be pushed
   into AT-SSR allocation that makes the file more fragmented.

The upstream sysfs documentation hunk of 296b8cb34e65 is intentionally not
carried (doc only, zero code impact).
