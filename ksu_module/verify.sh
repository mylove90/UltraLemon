#!/system/bin/sh
# Quick status check. Run as root:
#   su -c "sh /data/adb/modules/oc_mt6789_a155f/verify.sh"

M=/sys/module/overclock_mt6789/parameters

if grep -q '^overclock_mt6789 ' /proc/modules 2>/dev/null; then
    echo "module: loaded"
else
    echo "module: NOT loaded"
fi

for p in gpu_oc_result cpu_oc_result; do
    if [ -f "$M/$p" ]; then
        echo "$p=$(cat "$M/$p")"
    fi
done

echo "gpu OPP:"
[ -f "$M/gpu_opp_table" ] && head -4 "$M/gpu_opp_table"

echo "cpu max:"
for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_max_freq; do
    [ -f "$f" ] && echo "$(basename "$(dirname "$f")")=$(cat "$f")"
done
