# T041 On the board: Kickstart, 68040.library, SetPatch

## Goal

The first board image: Kickstart 3.1 and 3.2 boot to Workbench with the Commodore 68040.library, on a copy of the hard disk file.

## Needs

T040

## Reads

- `doc/VERIFICATION.md` section 7
- `doc/ISA.md` section 4 (software table)
- `doc/TRAPS.md` B7 and the project rules: test images run on a copy of the HDF; the board is left on the shipping image; no write to the SD card or the flash by an agent

## Files to create or change

- none in the core unless a defect is found

## Tests to write first

- The ILA or the debug port is armed before the action, not after (project note `vivado-lab-gotchas`)

## Acceptance

Checked by Paul or by the main session over JTAG, recorded in Result with the image name:
boot to Workbench (3.1 and 3.2); `cpu` and `ShowConfig` report 68040 with FPU; 68040.library loaded by SetPatch; ten cold starts and ten keyboard resets without a failure; `amiga_sw/Set68080` sets AttnFlags bit 10.

## If the gate fails

A boot failure: capture the last 1,000 commits through the debug port and replay the same code in `tb/run_lock.sh` before any theory.

## Notes from other tasks

From T003:
- exec 47.115 takes the FPU as present only if FSAVE after reset stores exactly 4 bytes (NULL frame).
- With the Commodore 68040.library and no MMU, data in the first 16 MB (Zorro II and slow RAM included) stays uncached: compare the speed there with today's core.

From the main session, 2026-12-25:
- The image for the first try is **b3** (T019; `~/.cache/ap080-images/b3_8898e1bb_5cb18fd.bit`), before it **b2** (superproject f6252a07, core 72923ba; every clock met, `clk_114` +0.59 ns; kept as `~/.cache/ap080-images/b2_f6252a07_72923ba.bit`). It is loaded only with Paul's yes, over JTAG, never to the flash,
  with the hard disk file unmounted or a copy.
- `sim/kick` with exactly this core and wrapper: Kickstart 3.2.3 to the boot screen, 225,816,109 clocks (1,990.67 ms); Kickstart 3.1 with DDR3 to the first disk access, 92,974,525 clocks (819.6 ms). Both KICK PASS.
  Before T040/T046 it was 225,815,949 and 92,974,525: the first instruction comes 32 clocks later (T040 holds the reset 32 clocks at least), nothing else changes.
- First: boot screen of 3.1, then Ctrl-Amiga-Amiga, then a ROM load from the OSD after fast RAM has been written; Workbench after that.

- **Images b1, b2 and b3 must not be loaded**: Vivado built the store buffer's choice of the youngest store wrong (TRAPS V10, fixed in ed4bd6a). The image for the first try is one with ed4bd6a or later that meets every clock,
  after T050's first pass (the netlist runs the directed programs of every area once).
- b4 (superproject 1946f173, core ed4bd6a): 42,832 LUTs, `clk_114` +0.594, but `clk_ddr` **-0.232**, 37 end points, all from `g_sched.u_core/wr_mode_q` of the DDR3 controller (unchanged; +0.10, +0.04, +0.14, +0.08 in the four images before).
  b5 (`IMPL_EFFORT=high`) and b6 (`OPT_DIRECTIVE=ExploreArea`) are the same source. If they miss as well, `wr_mode_q` needs a copy or a register: a change in the superproject, with the DDR3 benches.

- **The image for the first try is b6**: superproject 1946f173, core ed4bd6a, `OPT_DIRECTIVE=ExploreArea`; 42,240 LUTs, 14,256 slices (89.9 %), 115 BRAM, 66 DSP; every clock met, WNS +0.022 (`clk_ddr`), `clk_114` +0.435, WHS +0.036.
  `~/.cache/ap080-images/b6_1946f173_ed4bd6a.bit`, sha256 c8fd02a7. T050's first pass on this core: 157 of 157 programs equal on the netlist and the RTL (one memory mode; t_fpmove_clk waits for T068).
  b5 came out exactly as b4: `IMPL_EFFORT=high` is what the project does anyway.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

- 2026-12-25 21:59: **b6** loaded over JTAG, the backup copy of the SD card in the board. Paul: the core boots, xSysInfo shows 2.23 (same card and program: 1.11 with today's core, image qs1), so 2.01 times today's core; SysInfo's loop in simulation said 1.94.
  Console: both drives are found with the same ATA commands as with qs1.
  Not done yet: Ctrl-Amiga-Amiga, ten cold starts, ten keyboard resets, 3.1 and 3.2 (which one booted is not noted), `cpu`, ShowConfig, SetPatch with 68040.library, Set68080, a ROM load from the OSD.
- 2026-12-25, b6, the same session: TBL Starstruck (AGA, written for a 68060 with FPU) runs clean from start to end (Paul). Mesh (RTG, FPU) was started before it; its result is not noted yet.
- 2026-12-25, b6: `version 68040.library` says 46.3.
- 2026-12-25 22:17, b6: Ink runs at 20 fps (Paul), 12.0 with qs1: 50 ms a picture instead of 83. Ink finds AMMX by itself, so its AMMX code should be the one running (STATS not read). A run of half an hour was started. The console shows the drives set up a second time after the first boot: one reset or reboot that came back.
- 2026-12-25, b6, `Ink STATS TIME 60` (photo from Paul), Picasso96, SOFT; ms a picture:
  AMMX 19.6 pictures/s: flow 6, ink 39, to the screen 4, rest 0. NOAMMX (FPU) 12.2 pictures/s: flow 9, ink 67, to the screen 4, rest 0.
  So AMMX is found and used, and is worth 1.61. Which Ink build it is, and the same table on qs1, are not noted.
- 2026-12-25 about 22:28, b6: reset right after Ink, no problem (Paul; how many times is not noted). Then Mesh HIRES LOOP started as the long run.
  Picture and music in step (Paul); ended by Paul with F10 after about ten minutes, back in the system. So a long run is still open. Next: Settlers 2.

## Result

(test command, result, commit hash)
