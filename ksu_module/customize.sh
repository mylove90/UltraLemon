#!/system/bin/sh
# KernelSU install-time script.
# Patches the bundled UNPATCHED oc_mt6789.ko exactly once, using CRC values
# harvested from the device it is being flashed on.

DEVICE_PROFILE="$MODPATH/config/device_profile.sh"

# Defaults; overridable by config/device_profile.sh.
EXPECTED_MODEL="SM-A155F*"
EXPECTED_ONEUI_MAJOR="9"
REQUIRE_ONEUI=1

[ -f "$DEVICE_PROFILE" ] && . "$DEVICE_PROFILE"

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
        "")     ui_print "- Device model property is empty"; return 1 ;;
        $EXPECTED_MODEL) ;;
        *)      ui_print "- Unsupported device: $MODEL"; return 1 ;;
    esac

    if [ "$REQUIRE_ONEUI" = "1" ]; then
        ONEUI="$(getprop_first \
            ro.build.version.oneui.release \
            ro.build.version.oneui \
            ro.system.build.version.oneui.release \
            ro.system.build.version.oneui)"
        if [ -z "$ONEUI" ]; then
            ui_print "- One UI version property not found"
            return 1
        fi
        case "$ONEUI" in
            "$EXPECTED_ONEUI_MAJOR"*) ;;
            *) ui_print "- Unsupported One UI: $ONEUI (expected major $EXPECTED_ONEUI_MAJOR)"; return 1 ;;
        esac
    else
        ui_print "- One UI version check disabled by config"
    fi

    return 0
}

ui_print "- OC MT6789 install-time CRC patch"

if ! check_target; then
    abort "Unsupported device or One UI version"
fi

if [ ! -f "$MODPATH/oc_mt6789.ko" ]; then
    abort "Missing unpatched oc_mt6789.ko"
fi

if [ ! -f "$MODPATH/bin/kopatch" ]; then
    abort "Missing bin/kopatch"
fi

chmod 0755 "$MODPATH/bin/kopatch"

if [ ! -x "$MODPATH/bin/kopatch" ]; then
    abort "bin/kopatch could not be made executable"
fi

ui_print "- Model: $(getprop ro.product.model)"
ui_print "- One UI: $(getprop ro.build.version.oneui.release || getprop ro.build.version.oneui)"
ui_print "- Kernel: $(uname -r)"
ui_print "- Harvesting CRCs from device modules"

"$MODPATH/bin/kopatch" patch "$MODPATH/oc_mt6789.ko" \
    --module-dir /vendor/lib/modules \
    --module-dir /vendor_dlkm/lib/modules \
    --extra-crcs "$MODPATH/config/extra_crcs.txt" \
    --output "$MODPATH/oc_mt6789.ko.patched" \
    --strict || abort "CRC patch failed; module was not installed"

mv -f "$MODPATH/oc_mt6789.ko.patched" "$MODPATH/oc_mt6789.ko"
chmod 0644 "$MODPATH/oc_mt6789.ko"

printf '%s\n' "$(uname -r)" > "$MODPATH/flashed_kernel"

ui_print "- CRC patch complete"
ui_print "- Patched kernel: $(cat "$MODPATH/flashed_kernel")"
ui_print "- Re-patch on boot if kernel changes"
