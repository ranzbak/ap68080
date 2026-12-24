# T025 The skeleton in the real image (timing only)

## Goal

The first full image with the new core in the CPU slot, to see the real timing at the real density. It need not boot.

## Needs

T012

## Reads

- `doc/BUDGET.md` sections 1, 4, 5
- `doc/INTERFACES.md` section 1
- superproject `rtl/soc/ap68040_minimig.sv` (the wrapper to copy)
- Superproject worktree on `openaars-080-114MHz`: `fpga/openaars`, `rtl/soc/`, `doc/` build instructions (`tools/vivado/viv`)
- project rules in `plan/README.md` (one Vivado at a time, on the VM, started by the main session)

## Files to create or change

- Superproject: `rtl/soc/ap68080_minimig.sv` (new, minimal: the core's memory port to the design's port, regions, interrupts; snoop input tied off until T022)
- Superproject: wrapper generic to choose it, CPU clock from `clk_114` (or the T012 clock)
- `syn/check_util.py` and `syn/budget.json` (LUT and block RAM ceilings of `doc/BUDGET.md`)

## Tests to write first

- `syn/check_util.py` must fail on a utilisation report with a merged cache RAM (trap V4): feed it the report of a known bad build if one exists in `~/build_vm`, else a hand-edited copy

## Acceptance

The main session runs the build on the VM. From its reports:
```
syn/check_log.sh <build>/vivado.log
syn/check_util.py <build>/util_hier.rpt syn/budget.json
```
Gate: the image routes; WNS >= 0 on `clk_114` and on every other clock; the ten worst paths are in Result by module. Total LUTs and slices recorded in `doc/BUDGET.md` section 1.

## If the gate fails

WNS between -0.3 and 0: one retry with the three worst CPU paths fixed in RTL. Worse: the 94.53 MHz row of T012 applies (T046). A failure of a non-CPU clock that passes today is reported, not fixed here.

## Plan

- One switch selects the core: `AP080` at the board top, `ap080` in `TG68K.vhd`, default 0 (today's CPU). The CPU clock is
  `clk_114` itself, the same net and buffer: `CPU_CLK_DIVIDE = 10`, which makes `cpu_clk_ratio` 1.
- `ap68080_minimig.sv` is wiring only: the core's bus unit speaks the port of `TG68K.vhd` already. The router, the unit
  sequencers, the 16-bit adapter and the chipset state machine stay as they are.
- Constraints: `cpu_r1.xdc` instead of `cpu.xdc` / `cpu_r2.xdc`, with no exception on the core, its port or the router. Every
  exception of the image `qs1` gets a verdict (Result), and the build writes a report that proves it on the netlist.
- `build_ap040.tcl` gets a mode (`AP080=1`), not a copy; everything else in the image as `qs1`. `image_080.sh` runs it on
  the VM and deletes the bitstream.
- Bench: the real `TG68K.vhd` as GHDL's Verilog with the wrapper and the core under Verilator, `t_skel` through each way to
  memory, and a program on the DDR3 ports.
- `check_util.py`: ceilings per core, image and module, and each cache RAM exactly as built; tests first, from T012's report.

## Progress

- 2026-12-24: superproject worktree, submodule `lib/AP68080` from 6880640 to b996c4d (main).
- 2026-12-24: `syn/test/check_util_test.py` written first (failed without the script), then `check_util.py` and `budget.json`. No
  known-bad build with a merged RAM is left in `~/build_vm`, so the bad reports are T012's with rows removed or changed
  (merged way, halved BTC way, ROM in LUTs, missing module, over a ceiling): 14 bad reports and a missing file fail, T012's
  report alone and inside an image pass.
- 2026-12-24: `TG68K.vhd` with `ap080 = 0` gives the same netlist as before from GHDL (ratio 2 with the faster core and
  ratio 3), but for its internal net numbers and source line numbers. Wrong combinations of switches stop the build.
- 2026-12-24: at ratio 1 the wrapper's clock enable may not be decided on every clock (it is a register, so the 16-bit
  adapter would step twice): it is decided every other clock. The bench shows it: with every clock (`mut_ph`) the
  program does not run. The core itself runs on every clock.
- 2026-12-24: superproject bench `sim/ap080_port/run.sh`: `t_skel` passes through the SDRAM port, the 32-bit chipset cycles and
  the 16-bit adapter; `t_port` (data and code in a DDR3 board's window, bursts, caches off and on) passes. Planted
  faults fail: the enable on every clock, line reads not marked, and the `addr` check given the wrong strobe. A burst
  answered without `mem_burst` still passes: the core then asks for the long words one by one, as the port allows.
- 2026-12-24: `tools/vivado/test/hostcpu_mock_test.tcl` (the build script without Vivado): 12 new checks for the mode pass; the
  same 11 of the other 494 fail as before the change (it compares with an old revision of the script).

## Result

**Waiting for the build on the VM.** Test commands so far:

```
syn/test/check_util_test.py                          PASS check_util: 17 reports
superproject: JOBS=2 sim/ap080_port/run.sh           === AP080 PORT BENCH OK
```

Superproject commit: 843ab304 (`openaars-080-114MHz`). The build, by the main session, with a VM that has Vivado:
`tools/cloud/hzsim.sh run <worktree MinimigAGA_TC64-080> . -- bash tools/vivado/image_080.sh`, then here

```
B=<worktree MinimigAGA_TC64-080>/build/t025
grep -E 'ap680[48]0|AP68080|TG68K' $B/build.log > $B/cpu.log     # the chipset's old messages are not this task's
syn/check_log.sh $B/cpu.log
syn/check_util.py $B/util_hier.rpt syn/budget.json
```

### What is in the image

Everything of `qs1` (chipset, SDRAM, DDR3 with the RTG ports, HDMI, OSD RISC-V, same switches) with the CPU replaced.
Not connected: `snoop_*` (tied off until T022; this also removes the core's 45-LUT snoop queue), `mem_berr` (no slave gives
one), `mem_cach`, `cacr_out`, `debug_fe`. The core has no exceptions, interrupts or RESET, so the image cannot boot.

Gone with the old wrapper `ap68040_minimig.sv` and its core: the 68040 bus and its bridge (TS, TA, TBI, TCI, TEA), posted
writes and the blitter window's posting, the page filter and the invalidations into the caches, the event counters, the
MMU, the global buffer of `clk_38` and that clock domain, the phase marker (`cpu_tgl`, `ph_sr`), the snoop holder (nothing
reads it), the table walk port and the master mux (constants).

The design is less full than the final one will be: about 37,500 LUTs expected (53,317 - 35,858 + 18,336 + about 1,600 for
the router), against 45,500 in `doc/BUDGET.md`. A pass here does not prove the margin at that size.

### Timing exceptions and the CPU

Numbers: position in `~/build_vm/qs1/exceptions.rpt`. CPU registers are in `clk_114` now, so every exception by clock on
`clk_114` was read again. `build/t025/cpu_exceptions.txt` counts the core's paths by clocks, requirement and exception.

| Exception | Touches the CPU | Verdict |
|---|---|---|
| `cpu.xdc` blanket `clk_38` to `clk_114`, 2 cycles | would relax nothing now (no `clk_38` cells) | file off in this build |
| 51, 52 `cpu_tgl` to `cpu_tgl_d`, 1 cycle | yes, the old phase marker | gone; the marker does not exist at ratio 1 |
| 53 to 56 `tg68k/addr*` to SDRAM, chipset, DDR3 cells and `dll_28`, 2 cycles | the register of the 7 MHz state machine in `TG68K.vhd`, not the core | still true: loaded only on `ena7WRreg`, whatever the CPU clock; the bench checks that. Pattern narrowed to `addr_reg*` so that no cell of the core can match |
| 10, 11 `dll_28` to `sdram/*`, 2 cycles | no, starts in `dll_28` | unchanged; the CPU's requests start in `clk_114` and have one period |
| 12, 13 `clk7_en`, `nresetLoc` to `clk_114`, 1 cycle | the CPU's reset | true, it relaxes nothing |
| 14, 15 `clk_114` to and from `clk_148`, max delay without skew | **could hide a CPU path** that did not exist for `clk_38` | no such path is expected; the report must show none |
| 38, 39 `clk_114` to and from `spi_sck`, 17.63 ns | could hide one | the same |
| 65, 66, 69, 70 SD card pins, 3 cycles | could hide a path from the core to a pin | the same |
| 45, 46 SDRAM input register to `clk_114` (`sdram.xdc`), 2 cycles | the controller's data register, not the core | unchanged; the core reads `x_rdata_r`, one period |
| 61, 72, 8, clock groups of the DDR3 controller, false paths of pins | no | unchanged |
| `area_blocks.xdc`, area strategy for the old FPU and AMMX | names cells that are not there | no effect, one critical warning in the log; the new units are synthesised for speed |

Not an exception but new: signals from `dll_28` into the CPU (configuration, `IPL`) have one 8.815 ns period as before.
