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
