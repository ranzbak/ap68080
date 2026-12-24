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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
