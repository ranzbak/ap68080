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

- 2026-12-24: the build on the VM ended with exit 0 and passes the gate; reports read, waivers added by name (a changed name still
  fails), `doc/BUDGET.md` sections 1, 3 and 4 have the measured image.

## Result

**Gate passed (2026-12-24).** The image routes, no clock fails: WNS +0.154 ns (`clk_148`, HDMI, not the core), `clk_114`
**+0.182 ns** (in the core), hold +0.040 ns, pulse width +0.122 ns. The +0.18 ns is the slack at the real constraint of
8.815 ns; Vivado stops when a path meets it, so this is no figure for how fast the core can go. **The core is still
incomplete** (no exceptions, cache modes, 64-bit accesses, snoop: about 7,100 LUTs) and the image cannot boot. It shows that
the clock holds in the real design with this much logic, not that the final core will.

| | Image | Core (`ap68080_minimig`) | Limit |
|---|---:|---:|---|
| LUTs | 37,054 (58.4 %) | 18,328 | 56,349 / 37,000 |
| Slices | 13,406 (84.6 %) | | |
| Registers | 32,025 | 10,568 | |
| Block RAM tiles | 113.5 (84.1 %) | 45 | 135 / 66 |
| DSP | 62 | 17 | |

The core's ten worst paths are all the same one, `decode/q_t` (operation word table) to the address of `decode/r_a` (attribute
ROM): 0.182, 0.201, 0.217, 0.279, 0.281, 0.331, 0.376, 0.377, 0.464, 0.466 ns; 7 levels, 5.06 of 7.92 ns is routing, 2.1 ns the
block RAM's output. Alone (T012) this path had +0.86 ns. The worst by module, in `clk_114`:

| From, to | Slack (ns) | Levels |
|---|---:|---:|
| `decode` to `decode` | 0.182 | 7 |
| FPU to FPU | 0.647 | 25 with the carry cells |
| `units` to `units` | 0.683 | 12 |
| `issue` to `issue` | 0.689 | 9 |
| `decode` to `issue` | 0.885 | 11 |
| `issue` to `agen` | 0.899 | 10 |
| `exec` to `exec` | 0.934 | 0 |
| `fetch` to `decode` | 1.014 | 2 |
| `agen` to `dcache` | 1.046 | 6 |
| `fetch` to `fetch` | 1.067 | 10 |

Outside the core the worst in `clk_114` are the SDRAM's data pins, +0.231 ns. No other clock has a path of the core
but `dll_28`: `vbr_reg` to the cartridge's NMI vector, +4.97 ns.

Test commands (B = `build/t025` of the superproject worktree; superproject commit 843ab304, core b996c4d):

```
syn/test/check_util_test.py                          PASS check_util: 17 reports
superproject: JOBS=2 sim/ap080_port/run.sh           === AP080 PORT BENCH OK
tools/cloud/hzsim.sh run <worktree MinimigAGA_TC64-080> . -- bash tools/vivado/image_080.sh       exit 0
grep -E 'ap680[48]0|AP68080|TG68K' $B/build.log > $B/cpu.log     # the chipset's old messages are not this task's
syn/check_log.sh $B/cpu.log                          LOG CLEAN, with this task's waivers
syn/check_util.py $B/util_hier.rpt syn/budget.json   UTIL OK, every cache RAM and ROM as built
```

Messages: 65 were left for the CPU before the waivers, all harmless: tied-off inputs of `TG68K.vhd` (snoop, Ethernet), its phase
marker, snoop holder and table walk removed, three variables in `ap68080_ammx.sv`. `Synth 8-3848` (no driver): 12 nets, all in
old modules, none in the core or the wrapper. DRC and CDC: the same kinds as `qs1`, no new crossing, nothing of `tg68k` in
the crossings to the DDR3 clock. New and harmless: `clocks.xdc:24` finds no `clk_38` (nothing uses it) and `sd_card.xdc:79` then
does without it, leaving its rule on the other two clocks; the two lines of `area_blocks.xdc` foretold below. `paths.txt` is
complete: it lists 400 paths per clock group, `**async_default**` first (`grep ' clk_114 '`).

### What is in the image

Everything of `qs1` (chipset, SDRAM, DDR3 with the RTG ports, HDMI, OSD RISC-V, same switches) with the CPU replaced.
Not connected: `snoop_*` (tied off until T022; this also removes the core's 45-LUT snoop queue), `mem_berr` (no slave gives
one), `mem_cach`, `cacr_out`, `debug_fe`. The core has no exceptions, interrupts or RESET, so the image cannot boot.

Gone with the old wrapper `ap68040_minimig.sv` and its core: the 68040 bus and its bridge (TS, TA, TBI, TCI, TEA), posted
writes and the blitter window's posting, the page filter and the invalidations into the caches, the event counters, the
MMU, the global buffer of `clk_38` and that clock domain, the phase marker (`cpu_tgl`, `ph_sr`), the snoop holder (nothing
reads it), the table walk port and the master mux (constants).

The design is less full than the final one will be: 37,054 LUTs against 45,500 in `doc/BUDGET.md`. This pass does not prove
the margin at that size.

### Timing exceptions and the CPU

Numbers: position in `~/build_vm/qs1/exceptions.rpt`. CPU registers are in `clk_114` now, so every exception by clock on
`clk_114` was read again. **Proved on the routed netlist** (`build/t025/cpu_exceptions.txt`): all paths from the core (35,646 end
points in `clk_114`, 22 in `dll_28`) and to it (34,289) have one period of 8.815 ns and no exception; none is untimed, and none
goes to or comes from any other clock.

| Exception | Touches the CPU | Verdict |
|---|---|---|
| `cpu.xdc` blanket `clk_38` to `clk_114`, 2 cycles | would relax nothing now (no `clk_38` cells) | file off in this build |
| 51, 52 `cpu_tgl` to `cpu_tgl_d`, 1 cycle | yes, the old phase marker | gone; the marker does not exist at ratio 1 |
| 53 to 56 `tg68k/addr*` to SDRAM, chipset, DDR3 cells and `dll_28`, 2 cycles | the register of the 7 MHz state machine in `TG68K.vhd`, not the core | still true: loaded only on `ena7WRreg`, whatever the CPU clock; the bench checks that. Pattern narrowed to `addr_reg*` so that no cell of the core can match |
| 10, 11 `dll_28` to `sdram/*`, 2 cycles | no, starts in `dll_28` | unchanged; the CPU's requests start in `clk_114` and have one period |
| 12, 13 `clk7_en`, `nresetLoc` to `clk_114`, 1 cycle | the CPU's reset | true, it relaxes nothing |
| 14, 15 `clk_114` to and from `clk_148`, max delay without skew | **could hide a CPU path** that did not exist for `clk_38` | no such path in the netlist |
| 38, 39 `clk_114` to and from `spi_sck`, 17.63 ns | could hide one | the same |
| 65, 66, 69, 70 SD card pins, 3 cycles | could hide a path from the core to a pin | the same |
| 45, 46 SDRAM input register to `clk_114` (`sdram.xdc`), 2 cycles | the controller's data register, not the core | unchanged; the core reads `x_rdata_r`, one period |
| 61, 72, 8, clock groups of the DDR3 controller, false paths of pins | no | unchanged |
| `area_blocks.xdc`, area strategy for the old FPU and AMMX | names cells that are not there | no effect, one critical warning in the log; the new units are synthesised for speed |

In the rest of `tg68k` only paths from `addr_reg` have two cycles (104 end points in `clk_114`, 5,913 in `dll_28`). Signals from
`dll_28` into the wrapper (configuration, `IPL`) have one 8.815 ns period as before; worst +0.775 ns.
