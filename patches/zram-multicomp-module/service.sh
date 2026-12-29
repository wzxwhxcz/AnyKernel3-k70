#!/system/bin/sh
# zram-multicomp companion: user-space trigger for zram background recompression.
#
# Kernel side (use_multicomp=true): CONFIG_ZRAM_MULTI_COMP +
# CONFIG_ZRAM_TRACK_ENTRY_ACTIME, primary lz4kd, secondary zstd.
# This script only asks the kernel to recompress cold pages while the screen
# is off and the CPU is idle, pinned to little cores at lowest priority.
#
# Failure policy: every missing kernel knob or failed trigger is logged and
# written to $STATE/status; the watchdog restarts a dead or stalled worker and
# logs it. There is no silent fallback to "running but doing nothing".

MODDIR=${0%/*}
CONF=/data/adb/zram-multicomp.conf
STATE=/data/adb/zram-multicomp
LOG=$STATE/service.log
Z=/sys/block/zram0

mkdir -p "$STATE"
log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
set_status() { printf '%s\n' "$*" > "$STATE/status"; }

# ---- config (user overrides live in /data/adb/zram-multicomp.conf) ----
[ -f "$CONF" ] || cp "$MODDIR/config.prop" "$CONF"
[ -n "$(tail -c 1 "$CONF")" ] && echo >> "$CONF"
for k in ZRAM_IDLE_AGE ZRAM_MIN_GAP ZRAM_MIN_USED_MB ZRAM_CPU_IDLE_PCT \
	 ZRAM_LITTLE_MASK ZRAM_TICK ZRAM_TICK_IDLE_SAMPLE ZRAM_STALL; do
	grep -q "^$k=" "$CONF" || grep "^$k=" "$MODDIR/config.prop" >> "$CONF"
done
ZRAM_IDLE_AGE=1800
ZRAM_MIN_GAP=1800
ZRAM_MIN_USED_MB=128
ZRAM_CPU_IDLE_PCT=80
ZRAM_LITTLE_MASK=7
ZRAM_TICK=60
ZRAM_TICK_IDLE_SAMPLE=2
ZRAM_STALL=900
. "$CONF"

# ---- kernel capability self-check: fail loud, never degrade silently ----
missing=""
[ -e "$Z/comp_algorithm" ] || missing="$missing comp_algorithm"
grep -qw lz4kd "$Z/comp_algorithm" 2>/dev/null || missing="$missing lz4kd"
grep -qw zstd "$Z/comp_algorithm" 2>/dev/null || missing="$missing zstd"
[ -w "$Z/recomp_algorithm" ] || missing="$missing recomp_algorithm"
[ -w "$Z/recompress" ] || missing="$missing recompress"
if [ -n "$missing" ]; then
	log "ERROR: kernel lacks zram multi-compression knob(s):$missing; module inactive"
	set_status "unsupported:$missing"
	exit 1
fi

# ---- wait for zram0 init (recomp_algorithm needs init_done) ----
i=0
while [ "$(cat "$Z/disksize" 2>/dev/null || echo 0)" = "0" ] && [ "$i" -lt 120 ]; do
	sleep 1
	i=$((i + 1))
done
if [ "$(cat "$Z/disksize" 2>/dev/null || echo 0)" = "0" ]; then
	log "ERROR: zram0 not initialised after 120 s; module inactive"
	set_status "unsupported:zram0-not-initialised"
	exit 1
fi

# ---- helpers ----
mem_used_bytes() {
	awk 'NR==1 { print $4 }' "$Z/mm_stat" 2>/dev/null || echo 0
}

screen_off() {
	# 0 = screen off, 1 = awake, 2 = unknown (never trigger on unknown)
	_s=$(dumpsys power 2>/dev/null | sed -n 's/.*mWakefulness=\([A-Za-z_]*\).*/\1/p' | head -n 1)
	[ -z "$_s" ] && return 2
	[ "$_s" = "Awake" ] && return 1
	return 0
}

cpu_idle_pct() {
	_t1=$(head -n 1 /proc/stat)
	sleep "$ZRAM_TICK_IDLE_SAMPLE"
	_t2=$(head -n 1 /proc/stat)
	printf '%s\n%s\n' "$_t1" "$_t2" | awk '
		NR == 1 { for (i = 2; i <= NF; i++) a[i] = $i; next }
		{
			tot = 0; idle = 0
			for (i = 2; i <= NF; i++) {
				d = $i - a[i]
				tot += d
				if (i == 5 || i == 6) idle += d
			}
			if (tot > 0) printf "%d", idle * 100 / tot; else print 0
		}'
}

do_recompress() {
	# 0 = ran ok, 1 = trigger failed, 2 = skipped (gap/usage)
	_now=$(date +%s)
	_last=$(cat "$STATE/last_ok" 2>/dev/null || echo 0)
	[ $((_now - _last)) -lt "$ZRAM_MIN_GAP" ] && return 2
	_used=$(mem_used_bytes)
	[ "$_used" -lt $((ZRAM_MIN_USED_MB * 1048576)) ] && return 2
	# Mark only cold pages idle, then ask the kernel for an idle recompress.
	echo "$ZRAM_IDLE_AGE" > "$Z/idle" || return 1
	if command -v taskset >/dev/null 2>&1; then
		taskset "$ZRAM_LITTLE_MASK" sh -c \
			"ionice -c 3 -p \$\$ 2>/dev/null; echo 'type=idle' > $Z/recompress"
	else
		sh -c "ionice -c 3 -p \$\$ 2>/dev/null; echo 'type=idle' > $Z/recompress"
	fi
	_rc=$?
	[ "$_rc" -eq 0 ] || return 1
	date +%s > "$STATE/last_ok"
	return 0
}

worker_loop() {
	echo $$ > "$STATE/worker.pid"
	while :; do
		date +%s > "$STATE/heartbeat"
		# ROM may reset zram after boot; keep the secondary algorithm in place.
		if [ "$(cat "$Z/recomp_algorithm" 2>/dev/null)" != "zstd" ]; then
			if echo zstd > "$Z/recomp_algorithm" 2>/dev/null; then
				log "recomp_algorithm re-set to zstd"
			else
				log "WARN: recomp_algorithm write failed, will retry"
				set_status "warn:recomp_algorithm-write-failed"
			fi
		fi
		screen_off
		if [ $? -eq 0 ]; then
			_idle=$(cpu_idle_pct)
			if [ "$_idle" -ge "$ZRAM_CPU_IDLE_PCT" ]; then
				do_recompress
				_rc=$?
				if [ "$_rc" -eq 0 ]; then
					log "recompress ok (cpu_idle=${_idle}%, mem_used=$(mem_used_bytes))"
					set_status "ok last=$(cat "$STATE/last_ok") idle=${_idle}%"
				elif [ "$_rc" -eq 1 ]; then
					log "ERROR: recompress trigger failed (rc=$_rc)"
					set_status "error:recompress-trigger-failed"
				fi
			fi
		fi
		sleep "$ZRAM_TICK"
	done
}

start_worker() {
	( worker_loop ) &
	echo $! > "$STATE/worker.pid"
	date +%s > "$STATE/heartbeat"
}

# ---- supervisor: liveness check on the worker (heartbeat + pid) ----
[ "$(cat "$Z/recomp_algorithm" 2>/dev/null)" != "zstd" ] && \
	echo zstd > "$Z/recomp_algorithm" 2>/dev/null || true
: > "$STATE/restarts"
restarts=0
start_worker
log "started: tick=${ZRAM_TICK}s idle_age=${ZRAM_IDLE_AGE}s min_gap=${ZRAM_MIN_GAP}s mask=${ZRAM_LITTLE_MASK}"
set_status "starting"

while :; do
	sleep 30
	_hb=$(cat "$STATE/heartbeat" 2>/dev/null || echo 0)
	_now=$(date +%s)
	_age=$((_now - _hb))
	_pid=$(cat "$STATE/worker.pid" 2>/dev/null || echo 0)
	if ! kill -0 "$_pid" 2>/dev/null || [ "$_age" -gt "$ZRAM_STALL" ]; then
		restarts=$((restarts + 1))
		echo "$restarts" > "$STATE/restarts"
		log "WARN: worker pid=${_pid} dead/stalled (heartbeat age=${_age}s), restart #${restarts}"
		kill -9 "$_pid" 2>/dev/null
		start_worker
	fi
done
