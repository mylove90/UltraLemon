#!/system/bin/sh
# KernelSU loader for oc_mt6789.ko.
#
# Design:
#   - customize.sh patches the .ko once at install time and writes flashed_kernel.
#   - This script loads that patched .ko.
#   - If uname -r changed, it re-patches from the device's current vendor
#     modules, updates flashed_kernel, then loads.
#   - Target gate is device model + One UI generation, not a specific region/kernel.

MODDIR=${0%/*}
KO="$MODDIR/oc_mt6789.ko"
KOPATCH="$MODDIR/bin/kopatch"
CONFIG="$MODDIR/config.sh"
LOG="$MODDIR/load.log"
COUNT="$MODDIR/boot_attempts"
FLASHED_FILE="$MODDIR/flashed_kernel"
DEVICE_PROFILE="$MODDIR/config/device_profile.sh"
EXTRA_CRCS="$MODDIR/config/extra_crcs.txt"

# Defaults; overridable by config/device_profile.sh.
EXPECTED_MODEL="SM-A155F*"
EXPECTED_ONEUI_MAJOR="9"
REQUIRE_ONEUI=1

[ -f "$DEVICE_PROFILE" ] && . "$DEVICE_PROFILE"

mkdir -p "$MODDIR" 2>/dev/null

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null
}

getprop_first() {
    for _p in "$@"; do
        _v="$(getprop "$_p" 2>/dev/null)"
        if [ -n "$_v" ]; then
            echo "$_v"
            return 0
        fi
    done
    return 1
}

check_target() {
    MODEL="$(getprop_first ro.product.model ro.vendor.product.model ro.product.system.model)"
    case "$MODEL" in
        "")     log "device model property is empty"; return 1 ;;
        $EXPECTED_MODEL) ;;
        *)      log "unsupported device model: $MODEL"; return 1 ;;
    esac

    if [ "$REQUIRE_ONEUI" = "1" ]; then
        ONEUI="$(getprop_first \
            ro.build.version.oneui.release \
            ro.build.version.oneui \
            ro.system.build.version.oneui.release \
            ro.system.build.version.oneui)"
        if [ -z "$ONEUI" ]; then
            log "One UI version property not found"
            return 1
        fi
        case "$ONEUI" in
            "$EXPECTED_ONEUI_MAJOR"*) ;;
            *) log "unsupported One UI: $ONEUI (expected major $EXPECTED_ONEUI_MAJOR)"; return 1 ;;
        esac
    else
        log "One UI version check disabled by config"
    fi

    return 0
}

apply_profile() {
    if [ -f "$MODDIR/apply_oc.sh" ]; then
        sh "$MODDIR/apply_oc.sh" >> "$LOG" 2>&1
    fi
}

# KernelSU/Magisk module flags.
[ -f "$MODDIR/disable" ] && { log "disabled flag present"; exit 0; }
[ -f "$MODDIR/remove" ] && { log "remove flag present"; exit 0; }

if [ ! -f "$KO" ]; then
    log "missing module file: $KO"
    exit 0
fi

if ! check_target; then
    exit 0
fi

CURRENT_KERNEL="$(uname -r)"

if [ "$(cat /proc/sys/kernel/modules_disabled 2>/dev/null)" != "0" ]; then
    log "modules_disabled is not 0"
    exit 0
fi

# If already loaded, just make sure the configured profile is active.
if grep -q '^overclock_mt6789 ' /proc/modules 2>/dev/null; then
    log "already loaded"
    apply_profile
    exit 0
fi

repatch_module() {
    if [ ! -x "$KOPATCH" ]; then
        log "kernel changed but $KOPATCH is missing or not executable"
        return 1
    fi

    rm -f "$KO.tmp"

    log "kernel changed; re-patching from current device modules"
    "$KOPATCH" patch "$KO" \
        --module-dir /vendor/lib/modules \
        --module-dir /vendor_dlkm/lib/modules \
        --extra-crcs "$EXTRA_CRCS" \
        --output "$KO.tmp" \
        --strict >> "$LOG" 2>&1
    rc=$?

    if [ "$rc" -eq 0 ] && [ -s "$KO.tmp" ]; then
        mv -f "$KO.tmp" "$KO"
        chmod 0644 "$KO" 2>/dev/null
        printf '%s\n' "$CURRENT_KERNEL" > "$FLASHED_FILE"
        log "re-patched OK for $CURRENT_KERNEL"
        return 0
    fi

    log "re-patch failed rc=$rc"
    rm -f "$KO.tmp"
    return 1
}

FLASHED_KERNEL="$(cat "$FLASHED_FILE" 2>/dev/null)"

if [ -z "$FLASHED_KERNEL" ] || [ "$FLASHED_KERNEL" != "$CURRENT_KERNEL" ]; then
    log "flashed_kernel='${FLASHED_KERNEL:-none}' current='$CURRENT_KERNEL'"

    if ! repatch_module; then
        log "cannot load: re-patch failed"
        exit 0
    fi
fi

# Wait for Android to finish booting.
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 90 ]; do
    sleep 2
    i=$((i + 1))
done
if [ "$(getprop sys.boot_completed)" != "1" ]; then
    log "boot not completed after 180s; skipping"
    exit 0
fi

# Wait briefly for the MTK gpufreq interface.
i=0
while [ ! -e /proc/gpufreqv2/gpufreq_status ] && [ "$i" -lt 60 ]; do
    sleep 1
    i=$((i + 1))
done
[ -e /proc/gpufreqv2/gpufreq_status ] || log "warning: gpufreqv2 not present; loading anyway"

# Bootloop guard: persist the attempt BEFORE insmod.
attempts="$(cat "$COUNT" 2>/dev/null)"
case "$attempts" in
    ''|*[!0-9]*) attempts=0 ;;
esac
if [ "$attempts" -ge 2 ]; then
    log "skipping after $attempts prior attempts; remove $COUNT to retry"
    exit 0
fi
attempts=$((attempts + 1))
echo "$attempts" > "$COUNT"
sync

log "loading $KO (attempt $attempts; kernel $CURRENT_KERNEL)"
chmod 0644 "$KO" 2>/dev/null

insmod "$KO"
rc=$?
loader="insmod"

if [ "$rc" -ne 0 ] && [ -x /data/adb/ksu/bin/ksud ]; then
    log "insmod failed rc=$rc; trying ksud insmod"
    /data/adb/ksu/bin/ksud insmod "$KO"
    rc=$?
    loader="ksud insmod"
fi

if [ "$rc" -eq 0 ] && grep -q '^overclock_mt6789 ' /proc/modules 2>/dev/null; then
    log "loaded OK via $loader"
    apply_profile
    sleep 10
    echo 0 > "$COUNT"
    sync
    log "stable for 10s; attempt counter cleared"
else
    log "$loader failed rc=$rc"
fi

exit 0
