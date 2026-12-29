#!/system/bin/sh
# Clean up the companion's runtime state (config is left in /data/adb on purpose).
rm -rf /data/adb/zram-multicomp
echo "zram-multicomp: state removed (/data/adb/zram-multicomp.conf kept)"
