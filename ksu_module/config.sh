# OC MT6789 auto-apply configuration.
#
# This file is sourced by apply_oc.sh as root.
# Edit it at:
#   /data/adb/modules/oc_mt6789_a155f/config.sh
# then reboot.
#
# AUTO_APPLY=0 loads the kernel module but leaves all clocks stock.
AUTO_APPLY=1

# GPU profile.
# 1100000 kHz / 76250 raw (762.5 mV) is the top entry in this phone's
# vendor-signed GPU OPP table.  It is the safest real overclock.
AUTO_GPU=1
GPU_TARGET_KHZ=1100000
GPU_TARGET_VOLT=76250
GPU_TARGET_VSRAM=76250

# CPU profile.
# Stock is 2000000 kHz little / 2200000 kHz big.
# This profile is a mild +5% / +4.5%.
# Set AUTO_CPU=0 for GPU-only.
AUTO_CPU=1
CPU_LITTLE_TARGET_KHZ=2100000
CPU_BIG_TARGET_KHZ=2300000
CPU_VOLT_FOLLOW=1
CPU_VOLT_MAX_DELTA_RAW=20000
CPU_VOLT_ABS_MAX_RAW=112000
CPU_VOLT_REASSERT=1
CPU_STATS_REFRESH=1

# DANGEROUS, default 0. CPU_VOLT_FOLLOW above only computes/logs a candidate
# voltage; it is never written to hardware unless this is also 1. Confirmed
# by live testing to corrupt CPU LUT row 0 (table read back as empty/nr_opp=0
# at next boot) in a way that only cleared with a full power-off/power-on,
# not a warm reboot. Samsung's own driver never writes this field at all --
# what it actually controls on this firmware is unconfirmed. Leave at 0.
CPU_VOLT_WRITE_ENABLE=0
