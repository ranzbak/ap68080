# T001 Repository layout, build scripts, lint

## Goal

The empty tree that every later task fills: directories, one script per kind of run, a lint job that fails on warnings.

## Needs

none

## Reads

- `plan/README.md`
- `doc/TRAPS.md` (all of it, once)
- AP68040 `tb/build_sim.sh`, `tb/run_tests.sh`, `syn/vivado_ooc.tcl` as models (`/home/paul/work/fpga/Xilinx/artix7/AP68040-queue12`, read only)
- `study/vm/ooc.tcl`

## Files to create or change

- `rtl/`, `tb/`, `tb/unit/`, `tb/asm/`, `tools/`, `syn/`, `ref/` with a `.gitkeep`
- `rtl/ap68080_pkg.sv`: the parameters of `doc/INTERFACES.md` section 1, nothing else yet
- `tb/run_unit.sh <unit>`: verilates `tb/unit/tb_<unit>.sv` with `rtl/*.sv`, runs it, prints the bench's last `PASS`/`FAIL` line, exit code 1 on FAIL or on no result
- `tb/lint.sh`: `verilator --lint-only -Wall` on every top in `syn/tops.txt`; exit 1 on any warning not listed in `tb/lint_waivers.vlt`
- `syn/ooc.sh <name> <top> <period> [generic=value ...]`: wraps `syn/ooc.tcl` (copied from `study/vm/ooc.tcl`), writes `build/syn/<name>/result.txt`, `util.rpt`, `top20.rpt`, `vivado.log`
- `syn/check_log.sh <vivado.log>`: exit 1 on the messages of `doc/TRAPS.md` V1 to V4 (start with `Synth 8-3848`, `8-3332`, `8-327`, `8-6014`)
- `README.md`: copy-pasteable build steps with the toolchain setup (Verilator, m68k assembler `vasm`, Python 3)

## Tests to write first

- `tb/unit/tb_selftest.sv`: a bench that prints `PASS selftest`; and `tb/unit/tb_selffail.sv` that prints `FAIL`: `run_unit.sh` must return 0 and 1
- A file with an implicit net in a generate block (trap V1): `syn/check_log.sh` on a saved log line must return 1

## Acceptance

```
tb/run_unit.sh selftest            # PASS selftest, exit 0
tb/run_unit.sh selffail; echo $?   # 1
tb/lint.sh                         # exit 0
printf 'WARNING: [Synth 8-3848] Net x in module y does not have driver.\n' > /tmp/l.log; syn/check_log.sh /tmp/l.log; echo $?   # 1
```
No fit is run in this task.

## If the gate fails

Nothing here can fail a gate; if Verilator is older than 5.0 say so in Result and stop.

## Plan

One list of RTL sources (`tools/rtl_files.sh`, packages first) used by the unit runner, lint and the fits. The scripts
as listed; `run_unit.sh` also takes a C++ main (T026 needs it), parameters and plusargs. Fits are checked with a
stand-in for Vivado only, because Vivado does not run on this machine.

## Progress

- 2026-12-24: scripts written. Faults planted: a bench that dies after its PASS line (`selftest +fatal`: exit 1), a bench
  that does not exist (exit 1), a top with a lint warning in `syn/tops.txt` (`LINT FAIL`), each synthesis message alone
  (`syn/test/check_log_test.sh`).
- 2026-12-24: Verilator's lint does not warn about a net used before its declaration (trap V1, `syn/test/implicit_net.sv`),
  so only `check_log.sh` finds it.
- 2026-12-24: Vivado 2023.2 prints 8-7129 where `doc/TRAPS.md` says 8-3331; `check_log.sh` knows both. Real AP68040 logs
  have hundreds of 8-7129, 8-3332 and 8-6014 lines for unused bits: `syn/log_waivers.txt` holds the reasons to skip a line,
  so far only for the imported units. `syn/ooc.tcl` raises Vivado's limit of 100 messages per kind for these numbers.
- 2026-12-24: build directories are per host: `hzsim.sh` copies the VM's `build/` back over the local one.

## Result

Commit: the one titled `T001`. Verilator 5.032.

```
tb/run_unit.sh selftest             PASS selftest N=1, exit 0
tb/run_unit.sh selffail; echo $?    FAIL selffail, 1
tb/run_unit.sh selfcpp N=3 +expect=30   PASS selfcpp q=30 expected 30
tb/lint.sh                          LINT PASS, exit 0
syn/check_log.sh <8-3848 line>      LOG FAIL: 1 messages, exit 1
syn/test/check_log_test.sh          PASS check_log 10 messages
```

Not checked: `syn/ooc.sh` with a real Vivado (the first fit on the VM does that), including the `set_msg_config` line.
