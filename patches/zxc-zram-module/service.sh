#!/system/bin/sh
MODDIR=${0%/*}

if [ ! -r "$MODDIR/config.prop" ]; then
	echo "zxc-zram: missing config.prop" >&2
	exit 1
fi
. "$MODDIR/config.prop"

case "$ZRAM_ALGO" in
	''|*[!a-zA-Z0-9_-]*) echo "zxc-zram: invalid ZRAM_ALGO" >&2; exit 1 ;;
esac
case "$ZRAM_SIZE" in
	''|*[!0-9]*) echo "zxc-zram: invalid ZRAM_SIZE" >&2; exit 1 ;;
esac

i=0
while [ ! -b /dev/block/zram0 ] && [ "$i" -lt 60 ]; do
	sleep 1
	i=$((i + 1))
done
if [ ! -b /dev/block/zram0 ]; then
	echo "zxc-zram: zram0 did not appear" >&2
	exit 1
fi

if ! grep -qw 'zxc' /sys/block/zram0/comp_algorithm 2>/dev/null; then
	insmod "$MODDIR/zram/crypto_zxc.ko" || {
		echo "zxc-zram: failed to load crypto_zxc.ko" >&2
		exit 1
	}
fi

# Do not reset a live device if its current swap cannot be disabled.
swapoff /dev/block/zram0 2>/dev/null || true
if awk '$1 ~ /zram0$/ { found = 1 } END { exit !found }' /proc/swaps; then
	echo "zxc-zram: zram0 swapoff failed; refusing to reset it" >&2
	exit 1
fi
echo 1 > /sys/block/zram0/reset || exit 1
echo "$ZRAM_ALGO" > /sys/block/zram0/comp_algorithm || exit 1
echo "$ZRAM_SIZE" > /sys/block/zram0/disksize || exit 1
mkswap /dev/block/zram0 >/dev/null || exit 1
swapon /dev/block/zram0 || exit 1
