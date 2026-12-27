#!/system/bin/sh
# FurLC/ZRAM-Module style: insmod the compression .ko, then init zram.
MODDIR=${0%/*}
. "$MODDIR/config.prop"
insmod "$MODDIR/zram/zram.ko" 2>/dev/null
# Wait for zram0, then (re)initialise with the configured algorithm/size.
for i in 1 2 3 4 5; do [ -e /sys/block/zram0/comp_algorithm ] && break; sleep 1; done
swapoff /dev/block/zram0 2>/dev/null
echo 1 > /sys/block/zram0/reset 2>/dev/null
echo "$ZRAM_ALGO" > /sys/block/zram0/comp_algorithm
echo "$ZRAM_SIZE" > /sys/block/zram0/disksize
mkswap /dev/block/zram0 >/dev/null 2>&1
swapon /dev/block/zram0
