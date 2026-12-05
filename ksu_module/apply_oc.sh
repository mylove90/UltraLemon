#!/system/bin/sh
# Apply the configured overclock to the already-loaded module.
# This script is idempotent: it skips a GPU/CPU profile that is already active.

MODDIR=${0%/*}
M=/sys/module/overclock_mt6789/parameters
CONFIG="$MODDIR/config.sh"
LOG="$MODDIR/load.log"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [apply] $*" >> "$LOG" 2>/dev/null
}

is_uint() {
    case "$1" in
        ''|*[!0-9]*) return 1 ;;
        *) return 0 ;;
    esac
}

if [ ! -d "$M" ]; then
    log "module parameters are missing; not loaded"
    exit 1
fi

[ -f "$CONFIG" ] && . "$CONFIG"

if [ "${AUTO_APPLY:-1}" != "1" ]; then
    log "AUTO_APPLY=0; leaving clocks stock"
    exit 0
fi

# ---------------- GPU ----------------
if [ "${AUTO_GPU:-1}" = "1" ]; then
    if head -4 "$M/gpu_opp_table" 2>/dev/null | grep -q '^\[ 0\]\*'; then
        log "GPU OC already active: $(cat "$M/gpu_oc_result" 2>/dev/null)"
    elif ! is_uint "${GPU_TARGET_KHZ:-}"; then
        log "invalid GPU_TARGET_KHZ; skipping GPU"
    elif ! is_uint "${GPU_TARGET_VOLT:-}"; then
        log "invalid GPU_TARGET_VOLT; skipping GPU"
    else
        vsram="${GPU_TARGET_VSRAM:-$GPU_TARGET_VOLT}"
        is_uint "$vsram" || vsram="$GPU_TARGET_VOLT"
        echo "$GPU_TARGET_KHZ" > "$M/gpu_target_khz"
        echo "$GPU_TARGET_VOLT" > "$M/gpu_target_volt"
        echo "$vsram" > "$M/gpu_target_vsram"
        echo 1 > "$M/gpu_oc_apply"
        log "GPU: $(cat "$M/gpu_oc_result" 2>/dev/null)"
    fi
fi

# ---------------- CPU ----------------
if [ "${AUTO_CPU:-1}" = "1" ]; then
    if grep -q '^OK:' "$M/cpu_oc_result" 2>/dev/null; then
        log "CPU OC already active: $(cat "$M/cpu_oc_result" 2>/dev/null)"
    elif ! is_uint "${CPU_LITTLE_TARGET_KHZ:-}"; then
        log "invalid CPU_LITTLE_TARGET_KHZ; skipping CPU"
    elif ! is_uint "${CPU_BIG_TARGET_KHZ:-}"; then
        log "invalid CPU_BIG_TARGET_KHZ; skipping CPU"
    else
        echo "${CPU_VOLT_FOLLOW:-1}"        > "$M/cpu_volt_follow"
        echo "${CPU_VOLT_MAX_DELTA_RAW:-20000}" > "$M/cpu_volt_max_delta_raw"
        echo "${CPU_VOLT_ABS_MAX_RAW:-112000}"  > "$M/cpu_volt_abs_max_raw"
        echo "${CPU_VOLT_REASSERT:-1}"      > "$M/cpu_volt_reassert"
        echo "${CPU_VOLT_WRITE_ENABLE:-0}"  > "$M/cpu_volt_write_enable"
        echo "$CPU_LITTLE_TARGET_KHZ"       > "$M/cpu_little_target_khz"
        echo "$CPU_BIG_TARGET_KHZ"          > "$M/cpu_big_target_khz"
        echo 1                              > "$M/cpu_oc_apply"
        log "CPU: $(cat "$M/cpu_oc_result" 2>/dev/null)"

        if [ "${CPU_STATS_REFRESH:-1}" = "1" ]; then
            echo 1 > "$M/cpu_stats_refresh"
            echo 2 > "$M/cpu_stats_refresh"
            log "CPU stats: $(cat "$M/cpu_stats_refresh" 2>/dev/null)"
        fi
    fi
fi

exit 0
