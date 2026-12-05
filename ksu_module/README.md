# OC MT6789 (SM-A155F) — KernelSU module

This module bundles an **unpatched** `overclock_mt6789.ko`. During KernelSU
installation, `customize.sh` patches its symbol-version CRCs using the CRCs
found on the device. After that, it auto-applies a conservative overclock.

## Supported target

- Device model: `SM-A155F*` (covers regional variants such as `SM-A155F/DS`)
- One UI major: `9`

The gate is **device model + One UI generation**, not a specific region or
kernel build. The module therefore works across regional kernels of the same
device/firmware generation.

Edit `config/device_profile.sh` to change:

```sh
EXPECTED_MODEL="SM-A155F*"
EXPECTED_ONEUI_MAJOR="9"
REQUIRE_ONEUI=1
```

## What happens

### At flash/install time

`customize.sh` runs as root:

1. Checks device model and One UI version.
2. Runs `bin/kopatch` on the bundled unpatched `.ko`.
3. Harvests CRCs from:
   - `/vendor/lib/modules/*.ko`
   - `/vendor_dlkm/lib/modules/*.ko`
   - `config/crcs.txt` as fallback
   - `config/extra_crcs.txt` as highest-priority overrides
4. Writes the patched `.ko` into the installed module directory.
5. Writes the current `uname -r` to `flashed_kernel`.

### At every boot

`service.sh`:

1. Checks device model and One UI version.
2. If `uname -r` differs from `flashed_kernel`, re-patches the `.ko` from the
   current device modules and updates `flashed_kernel`.
3. Waits for Android boot completion and `gpufreqv2`.
4. Loads the patched `.ko`.
5. Applies the profile from `config.sh`.

## Default profile

- GPU: `1100000 kHz @ 76250` raw (top vendor-signed OPP)
- CPU: `2100000 kHz little / 2300000 kHz big`

Edit `config.sh` and reboot to change it. Set `AUTO_APPLY=0` to load the module
but leave clocks stock.

## Verify

```sh
su -c "sh /data/adb/modules/oc_mt6789_a155f/verify.sh"
su -c "tail -n 80 /data/adb/modules/oc_mt6789_a155f/load.log"
```

Expected after a successful boot:

```text
module: loaded
gpu_oc_result=OK: idx0 freq=1100000 ...
cpu_oc_result=OK: little=2100000KHz big=2300000KHz ...
[ 0]* 1100000 KHz ...
policy0=2100000
policy6=2300000
```

`gpu_oc_apply` and `cpu_oc_apply` always read back `0` by design. Use the result
strings and OPP/LUT tables instead.

## Restore stock clocks for this boot

```sh
su -c "sh /data/adb/modules/oc_mt6789_a155f/restore_oc.sh"
```

## Remove

The loaded module is `[permanent]` and cannot be unloaded with `rmmod`. Reboot
to remove it from memory. Disable/remove the module in KernelSU Manager to stop
it loading again.

## Warning

This is a force-loaded module with rewritten symbol CRCs. CRC patching does not
prove that kernel ABI/struct layouts are compatible. It can crash, panic, or
cause instability. The bootloop guard stops after two failed attempts; delete
`boot_attempts` in the module directory to retry after fixing the problem.
