#!/system/bin/sh
# Print zram-multicomp companion status (config, liveness, kernel knobs).
STATE=/data/adb/zram-multicomp
CONF=/data/adb/zram-multicomp.conf
Z=/sys/block/zram0
TB=/system/bin/toybox

echo "== zram-multicomp status =="
if [ -f "$STATE/status" ]; then
	echo "status      : $(cat "$STATE/status")"
else
	echo "status      : (never ran)"
fi
_hb=$(cat "$STATE/heartbeat" 2>/dev/null || echo 0)
_pid=$(cat "$STATE/worker.pid" 2>/dev/null || echo 0)
_now=$(date +%s)
if [ "$_hb" != "0" ]; then
	echo "worker pid  : $_pid $(kill -0 "$_pid" 2>/dev/null && echo alive || echo DEAD)"
	echo "heartbeat   : $((_now - _hb))s ago"
else
	echo "worker pid  : (none)"
fi
echo "restarts    : $(cat "$STATE/restarts" 2>/dev/null || echo 0)"
echo "last ok     : $(cat "$STATE/last_ok" 2>/dev/null || echo never)"
echo "zram comp   : $(cat "$Z/comp_algorithm" 2>/dev/null | tr '\n' ' ')"
echo "recomp algo : $(cat "$Z/recomp_algorithm" 2>/dev/null || echo '(missing node)')"
echo "zram used   : $(( $(awk 'NR==1 { print $4 }' "$Z/mm_stat" 2>/dev/null || echo 0) / 1048576 )) MB"
[ -f "$CONF" ] && {
	echo "-- config --"
	cat "$CONF"
}
tail -n 20 "$STATE/service.log" 2>/dev/null || true
