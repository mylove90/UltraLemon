# 6.12 port notes (Galaxy A15 / A155FXXUCFZJ4, kernel 6.12.69-android16-6, UNTESTED)

Changes made from verified Samsung 6.12 source + device config/kallsyms/lsmod:
1. mtk_fh_set_rate: resolve as "fhctl:mtk_fh_set_rate". clk_common has a same-named
   function-pointer VARIABLE; a bare lookup can return it and calling it crashes.
2. enum gpufreq_target reordered to 6.12 (DEFAULT=0, GPU=1, STACK=2). Only GPU=1 was used.
3. cpufreq_mtk_mirror gained last_index + sb_ch (matches 6.12 struct cpufreq_mtk).
4. patch_em_table(): 6.12 Energy Model uses RCU em_perf_table (pd->em_table->state[]).
5. Makefile: ccflags-y instead of deprecated EXTRA_CFLAGS.

Verified unchanged: gpufreq_opp_info layout, MFGPLL CON1 offset 0x26C / apmixed 0x1000C000,
posdiv/PCW constants, gpufreq_commit(target, oppidx), exported gpufreq_* / mtk_* symbols.

NOT yet verified / still open:
- Build: needs Samsung's matching tree, Module.symvers, and clang r536225 (MODVERSIONS=y,
  CFI_CLANG=y). The old CI (AOSP common-android12-5.10) cannot build this.
- CPU LUT: 6.12 driver reads pwr_tbl_ver from usram; if it is 2, freq mask is bits 13:0 and
  the module's LUT_FREQ(11:0)/LUT_VOLT(28:12) layout is wrong. Check dmesg first.
- CPU LUT is in CSRAM owned by CPUDVFS/MCUPM firmware; with fdvfs enabled the OS requests
  freq via fdvfs regs, so a LUT edit may not change real clocks. Use the read-only
  cpu_lut_table param before any apply.
- Limits (2600 MHz CPU / 1750 MHz GPU) were validated on POCO M5, not the A15.

## GitHub Actions
Fork -> new branch -> copy these files over the repo -> push. Workflow `Build` produces the
artifact `overclock_mt6789-ko`. First run builds vmlinux for Module.symvers (slow, ~1-2 h);
it is cached afterwards (key = manifest branch + config hash). Use "Run workflow" to change
the uname -r string / manifest branch / clang, or to force-refresh the cache.
The build tree is AOSP android16-6.12 + the phone's own config (config/a155f_6.12.69.config);
vermagic is forced to the phone's `uname -r`. If insmod says "disagrees about version of
symbol X", Samsung's kernel differs from AOSP for that symbol: send me the dmesg line.

6. strlcpy() removed from the kernel in 6.8+ -> replaced with strscpy() (CI compile error).

## Update from Samsung's real downstream source (a15_kernel_files_v2.zip)

7. **cpufreq_mtk_mirror struct was wrong, now fixed.** Samsung's actual
   drivers/cpufreq/mediatek-cpufreq-hw.c (SM-A155F, matches mainline almost
   verbatim) defines:
     struct mtk_cpufreq_data {
         struct cpufreq_frequency_table *table;
         void __iomem *reg_bases[REG_ARRAY_SIZE];   /* 6 entries, 0x0/0x84/0x88/0x8c/0x90/0x110 */
         struct resource *res;
         void __iomem *base;
         int nr_opp;
     };
   Our previous struct (adapted from AOSP's newer fdvfs driver) put `nr_opp`
   right after reg_bases[] and invented last_index/related_cpus/sb_ch, which
   don't exist here. reg_bases[] itself was always correctly placed (2nd
   field in both versions), so CPU register reads/writes never hit garbage
   memory and never crashed -- but c->nr_opp was silently reading the low 32
   bits of the real struct's `res` kernel pointer instead of the real OPP
   count. This feeds the `c->nr_opp >= 4` branch in patch_cluster_idx0()
   that decides whether to derive voltage from the LUT's own slope; with a
   garbage nr_opp that branch's outcome was unreliable. Fixed: struct now
   matches Samsung's real layout exactly.

8. **LUT_VOLT (bits 28:12) is NOT present in Samsung's real driver at all.**
   It only ever reads/writes LUT_FREQ (bits 11:0) from the 32-bit LUT row;
   there is no voltage field read anywhere in mediatek-cpufreq-hw.c. This
   module's LUT_VOLT field and the whole cpu_volt_follow feature are an
   UNVERIFIED carry-over from the original 5.10-era module and may be
   writing into bits that don't mean "voltage" at all on this SoC/kernel.
   It hasn't crashed the device so far, but that's not the same as being
   confirmed correct -- recommend setting CPU_VOLT_FOLLOW=0 until this is
   checked against a real voltage/regulator trace.

9. Newly available for deeper verification (not yet reviewed in depth):
   full gpufreq v2/v2_legacy + GED + Mali kbase_pm_policy source, and the
   exact a15 dts variant files. GPU path already matches observed behavior
   (verify.sh shows a real, working GPU OC), so this is lower priority than
   item 8 above.

## Separately, from the live debug session (not a source-code bug)
cpu_oc_result currently reads back exactly stock (little=2000000 big=2200000)
on the device. Given patch_cluster_idx0()'s own logic, "OK" is printed using
whatever cpu_*_target_khz module params hold *at that moment* -- it prints
the pure stock passthrough whenever a target is 0 (restore) rather than
whatever was last requested. Combined with apply_oc.sh's "already active"
guard (`grep -q '^OK:' cpu_oc_result`), which treats ANY prior "OK:" --
including one from a stock/zero-target call -- as "already correctly
configured" and skips re-applying: if restore_oc.sh (or a zero-target test)
ever ran after a real OC, apply_oc.sh will not reapply the real profile on
a later boot. Recommend tightening that guard to also check the actual
target values, not just the "OK:" prefix.

## KernelSU module packaging (ksu_module/)

Added `ksu_module/` as the flashable-package template: apply_oc.sh, config.sh,
customize.sh, restore_oc.sh, service.sh, verify.sh, module.prop, bin/kopatch,
config/{crcs.txt,device_profile.sh,extra_crcs.txt}.

Fixed a real install-failure bug in customize.sh: it checked `[ -x bin/kopatch ]`
BEFORE `chmod 0755 bin/kopatch`, so it rejected a freshly-unzipped kopatch
even when the zip preserved permissions correctly -- order is now chmod-then-
check. Root trigger was a packaging zip with every entry's Unix mode stored as
0 (not created with a Unix-aware zip tool), stripping the executable bit
entirely; the chmod-ordering fix makes the module resilient to that
regardless of what zips it in the future.

CI now also produces a ready-to-flash KSU module zip, not just the bare .ko:
after building overclock_mt6789.ko, a new "Package KernelSU module" step
copies it into ksu_module/ as oc_mt6789.ko, stamps module.prop's version to
`ci-<short-sha>` / versionCode to the run number, re-chmods every script and
bin/kopatch (never trust that bit survived checkout+copy), zips it, and
asserts the zip actually stored kopatch's executable bit before upload --
exactly so this class of bug can't ship silently again. Download artifact
`oc_mt6789_a155f-ksu-module` from the Actions run; it's the single zip to
flash in KernelSU Manager.

Reminder still open from the live debug session: config.sh ships with
CPU_VOLT_FOLLOW=1, writing into the module's LUT_VOLT bits that Samsung's
real driver never references (see item 8 above) -- still unverified, your
call whether to keep it on.

## Second install failure: missing kprobe/bus CRCs (fixed)

After the permission fix, kopatch ran but refused in --strict mode:
  missing CRC: register_kretprobe, unregister_kretprobe, register_kprobe,
  unregister_kprobe, platform_bus_type, device_match_name, bus_find_device
These 7 symbols aren't referenced by any stock vendor .ko, so on-device
harvesting can never find them, and the bundled static config/crcs.txt
fallback doesn't have them either. config/extra_crcs.txt already had the
correct values for exactly these 7 -- read from the real device during your
original successful force-load test -- just left commented out as a
"only uncomment if needed" template. Uncommented them; kopatch's append_map
strips '#'-prefixed lines so no format change was needed, just removing
the leading '#' on those 7 lines.

## CRITICAL: CPU LUT corruption, traced and fixed (2026-12-05)

Live testing confirmed a real, reproducible hardware-state problem: after a
"hard reboot" (warm reset), `cpu_lut_table` showed nr_opp=0 for BOTH CPU
domains -- the stock Samsung driver's own probe-time loop genuinely read
frequency=0 at LUT row 0 (prev_freq starts at 0; a real freq==0 readback at
i=0 makes it break immediately -- this is not a struct-offset bug, the
struct was already confirmed correct by this point). A full power-off/
power-on (not just a reboot) restored a complete, correct stock frequency
table on both clusters (cpu0: 24 entries to 2000000, cpu6: 16 entries to
2200000) -- so there was no permanent hardware damage, but something in
the apply path was corrupting that register in a way a warm reboot alone
didn't clear.

Root cause: the module writes bits 28:12 of the LUT row as a voltage field
(LUT_VOLT) that Samsung's real mediatek-cpufreq-hw.c driver never reads or
writes at all -- this was already flagged as unverified (see item 8
above), but there are actually TWO separate write paths into those bits:
1. patch_cluster_idx0()'s one-time apply/restore write.
2. guardian_reassert_voltage(), run by a background kernel thread every
   50ms (GUARDIAN_POLL_MS) for as long as any policy is "voltage-active" --
   this had NO gate tied to cpu_volt_follow being merely advisory; it writes
   unconditionally whenever cpu_volt_reassert=1 (the config.sh default) and
   a voltage-follow apply had happened. A background thread poking an
   unverified register ~20x/second is a far likelier corruption source than
   a single write.

Fix: added cpu_volt_write_enable (module param, default 0). Both write
sites now check it; with it off (the new default), only LUT_FREQ bits are
ever written -- whatever was already in the rest of the register is
preserved untouched, matching Samsung's own driver's behavior exactly.
cpu_volt_follow/override_volt still compute and log a candidate voltage for
visibility; they just no longer reach hardware unless cpu_volt_write_enable
is explicitly set to 1. Wired into ksu_module/config.sh as
CPU_VOLT_WRITE_ENABLE=0 and ksu_module/apply_oc.sh.

If you ever want to experiment with the voltage write again, do it
cautiously and alone (not alongside other changes), and know in advance
that a full power-off/power-on, not a warm reboot, is the recovery step if
the LUT table comes back empty again.

## WebUI control panel (ksu_module/webroot/)

Added a KernelSU WebUI (ksu_module/webroot/index.html) so the module can be
controlled from KernelSU Manager's built-in webview instead of a root shell.
Pattern confirmed from a working third-party example (a different MT6789
overclock module, "Miracles" by Abvcore/LofiA15/Mal1304 -- unrelated fork,
different vermagic/param names, bundled only for its webroot/ reference):
KernelSU exposes `window.ksu.exec(cmd, optionsJson, callbackName)`, a root
shell bridge; a module with a webroot/index.html gets a WebUI entry point in
KernelSU Manager automatically, no module.prop flag needed.

What it does:
- Reads live gpu_oc_result/cpu_oc_result and config.sh on load, shows a
  formatted readout per domain.
- GPU and CPU panels: target inputs, Apply/Restore buttons, an "apply on
  boot" toggle per domain that edits config.sh's AUTO_GPU/AUTO_CPU in place
  (grep+sed, or append if the key is missing).
- An Advanced section for the CPU LUT voltage write, collapsed by default,
  with the corruption warning inline and a JS confirm() dialog before it
  will flip cpu_volt_write_enable to 1 -- a second gate on top of the
  kernel-side default-off, not a replacement for it.
- Reboot button with a tap-twice arm pattern.
- Falls back to a read-only "preview mode" message if opened somewhere
  without the ksu.exec bridge (e.g. a plain browser).

No module.prop or workflow changes were needed -- CI's existing
`cp -r ksu_module/. "$STAGE"/` packaging step already picks up webroot/
automatically.

## nr_opp was STILL wrong after the struct fix -- root cause changed, fixed differently (2026-12-05)

With voltage writes fully disabled (cpu_volt_write_enable=0, confirmed on
device) and a genuine full power-off/power-on done, cpu_lut_table still
reported nr_opp=0 for both CPU domains -- while
`scaling_available_frequencies` (read straight from the OS, nothing to do
with this module) simultaneously showed the complete, correct stock table
on both clusters (24 entries little / 16 entries big). So this was never
about voltage corruption, and the earlier "struct now matches Samsung's
real source" fix did NOT fully resolve it: c->nr_opp, read from our
hand-cast struct, is apparently STILL wrong at its actual runtime offset
on this exact compiled kernel, even though the struct text is confirmed
identical to Samsung's published source. Possible causes (unconfirmed,
and no longer worth chasing further): a local Samsung patch not reflected
in the public source dump, a toolchain/padding quirk, or something else
specific to this exact build -- the published source is evidently not a
perfect guarantee of the real compiled layout.

Fix: stopped trusting c->nr_opp entirely. Added mirror_count_opp(policy),
which walks the kernel's own policy->freq_table (populated and maintained
by cpufreq core, not by this module's struct guess) counting entries until
CPUFREQ_TABLE_END -- exactly what the real driver does internally at probe
time. This is a source of truth that doesn't depend on our struct offset
being right at all. Replaced all three real uses of c->nr_opp (the
nr_opp<2 guard in quiesce_off_idx0, the nr_opp>=4 voltage-slope branch in
patch_cluster_idx0, and the diagnostic dump) with it. cpu_lut_table's
output now also prints what the old vendor-struct value would have been,
side by side, for visibility into whether this stays a live discrepancy.
