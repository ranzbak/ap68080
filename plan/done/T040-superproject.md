# T040 Integration in the Minimig design

## Goal

The new core is a build option of the superproject on branch `openaars-080-114MHz`, and the superproject's own CPU benches pass with it.

## Needs

T019, T022, T025

## Reads

- `doc/MEMORY.md` sections 4, 5
- Superproject: `rtl/soc/`, `sim/ap040_bridge`, `sim/ddr3_cpu`, `doc/` build and bench instructions; project notes on the benches' traps (`doc/TRAPS.md` B1-B9)

## Files to create or change

- Superproject: `rtl/soc/ap68080_minimig.sv`, the CPU select generic, constraint files (the ratio constraints `cpu_r2.xdc` are not loaded for this CPU on `clk_114`)
- `amiga_sw/Set68080` unchanged

## Tests to write first

- The superproject benches run first with the old core (they must pass: baseline), then with the new one

## Acceptance

```
cd <superproject worktree>/sim/ap080_bridge && make          # PASS
cd <superproject worktree>/sim/ddr3_cpu && make CPU=080      # PASS (serial legs, one at a time)
```
One image built by the main session; `syn/check_log.sh`, `syn/check_util.py` pass; WNS >= 0.

## If the gate fails

No Agnus change (rule). If the chipset side needs a change, it is a new task with Paul's agreement.

## Notes from other tasks

From T021:
- A keyboard reset loses no dirty line only if the wrapper raises `rst_req`, waits for `rst_ack` (with a limit, 1 ms is plenty) and then pulls `rst_n` and resets the autoconfig chain.

From the main session, 2026-12-25:
- `TG68K.vhd`'s `cpuIPL` starts as "111" in simulation; check what the core sees in its first clocks on the board.
- **The core raises `mem_req` on any clock**, the AP68040 only where `clkena_r` is high. Comments in TG68K.vhd (at `q_req`) still say the latter. A registered decode without `x_req_q` started the 16-bit adapter
  for the wrong address and crashed Kickstart at 1,234 ms. After every change of the wrapper compare `sim/kick` event by event with the run before.
- Images on the VM (superproject `tools/vivado/image_080.sh`), one pipe:

| Image | Superproject, core | LUTs | Slices | BRAM | DSP | WNS / WHS |
|---|---|---|---|---|---|---|
| t022 | ded6dfab, 31305a3 | 42,373 | 14,330 (90.4 %) | 115 | 66 | **-0.569**, 17 end points / met |
| t024 | 9d741642, 5e2e655 (T023, T024, T036) | 42,948 | 14,344 (90.5 %) | 115 | 66 | **+0.026** / +0.032, every clock met |
| b1 | f6252a07, 57b7e44 (T031, resets of T040) | 42,931 | 14,468 (91.3 %) | 115 | 66 | **+0.042** / +0.055, every clock met |
| b2 | f6252a07, 72923ba (T046) | 42,949 | 14,416 (91.0 %) | 115 | 66 | **+0.098** / +0.007, every clock met |

  Worst in t024: Agnus's `beamcon0` to `sdram/sdaddr` (+0.03, not the core's); the core's worst +0.23, `exec/sel_q` through the FPU operand test (T046).
- `sim/kick` with 9d741642: Kickstart 3.1 to the boot screen 1,950.59 ms (2,792.4 with T022); with DDR3 the first disk access 819.61 ms (1,661.58). KICK PASS.
- `sim/sdram_coherency` reports 5 errors (P2C) with the background load and 68 without, with the controller before the change as well: its own notes say it must pass without the load. Older than this work.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

2026-12-25, superproject branch `t040-080` (68931608), merged into `openaars-080-114MHz` (37c767b4). The record with every command: superproject `findings/ap68080/t040.md`.

- Resets (`ap68080_reset` in the superproject's `rtl/soc/ap68080_minimig.sv`): keyboard, OSD, short button press and a ROM load by the firmware write the dirty lines first (0.04 to 0.59 ms), with a limit of 4.6 ms.
  Power-up, the JTAG hard reset and a reload of the FPGA do not.
- No false interrupt in the first clocks. The comments in TG68K.vhd are right now, and `sim/ap080_port/tg68k_rules.sv` checks five rules of the handshake at every clock.
- `sim/ap080_bridge` and `sim/ap080_port`: every documented leg as it should be. The memory test `sim/kick/memtest.sh` (in the place of `sim/ddr3_cpu CPU=080`): 12 of 12 legs PASS, 6 of 6 planted faults found.
- Kickstart 3.1 to its first disk access at the clock it had before: 1,052.88 ms, with DDR3 819.61 ms; with `AP080=0` the clock and the instruction count are the same as before.
- The image with these changes meets every clock: b1 and b2 in the table above. Not on the board yet (T041).
