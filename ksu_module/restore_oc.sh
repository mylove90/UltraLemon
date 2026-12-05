#!/system/bin/sh
# Restore stock GPU and CPU clocks for the current boot.
# This does not disable auto-apply on the next boot; edit config.sh for that.

MODDIR=${0%/*}
M=/sys/module/overclock_mt6789/parameters
LOG="$MODDIR/load.log"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [restore] $*" >> "$LOG" 2>/dev/null
}

if [ ! -d "$M" ]; then
    log "module parameters are missing; not loaded"
    exit 1
fi

echo 0 > "$M/gpu_target_khz"
echo 1 > "$M/gpu_oc_apply"
log "GPU: $(cat "$M/gpu_oc_result" 2>/dev/null)"

echo 0 > "$M/cpu_little_target_khz"
echo 0 > "$M/cpu_big_target_khz"
echo 1 > "$M/cpu_oc_apply"
log "CPU: $(cat "$M/cpu_oc_result" 2>/dev/null)"

if [ -d "$M" ]; then
    echo 1 > "$M/cpu_stats_refresh" 2>/dev/null
    echo 2 > "$M/cpu_stats_refresh" 2>/dev/null
fi

exit 0
