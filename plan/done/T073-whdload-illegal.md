# T073 WHDLoad on the board: "Illegal Instruction" behind CPUSHA BC (Frontier)

## Goal

Find and fix what stops Frontier (WHDLoad 18.3) on image b6.

## Evidence (Paul, 2026-12-25 23:47, two photos)

- WHDLoad: Exception "Illegal Instruction" ($10) at $57EEC8EC (Resload $48EC).
- HRTmon, afterwards: $57EEC8E8 NOP; EA CPUSHA BC; **EC NOP**; EE MOVEC D2,CACR; F2 NOP; F4 CINVA BC; F6 NOP; F8 MOVEC CACR,D2. CACR = 80008000.
- So memory holds a legal instruction where the core took vector 4. The address is in the last DDR3 board (57000000).

## Not known

Whether the address is the same every time, whether other WHDLoad titles start, whether this Frontier starts with today's core on the same card.

## Tried, all PASS (branch `frontier`, and sim/kick/memtest.s test 07 in the superproject's t040 worktree)

- `t_cpushcode`: the sequence at all 32 places of a line, 14 cache modes, the four memory modes
- `t_cpushpatch`: the word behind CPUSHA was ILLEGAL in memory and is patched to NOP before (six ways, five modes)
- the whole machine (wrapper, SDRAM and DDR3 controllers): all 9 memories, 32 places, 32 or 1,024 dirty lines, without interrupts
  (with interrupts the test itself is wrong: CINVA drops what the handler stored, as on a 68040)

- `t_cpushcode` with random interrupts (3 seeds), `t_cpushpatch` with chipset writes: PASS

## Heat (Paul, 2026-12-26 00:05)

- With better cooling the machine runs stable; without, about 68 C and errors. So timing, supply or an interface, not wrong logic.
- XADC over JTAG, 00:09, cooled: 64.6 C, highest since the load 69.1 C; VCCINT 0.992 V, lowest 0.983 (slow samples, fast dips are not seen); VCCAUX 1.786. All inside
  what the timing analysis covers (85 C, 0.95 V).
- No path from or to the core has a timing exception; clk_114 +0.435. So a slow path in the FPGA does not explain it.
- First suspect: the DDR3 read point. `ddr3_top.v` looks for it once, at start-up; the window was 4 samples of 1.10 ns in simulation and the lower middle is taken; the DDR3 runs with its
  DLL off. `findings/ddr3/step1-clk114.md` lists temperature drift as not checked. The code that failed lies in DDR3. Not proven. Second: the SDRAM read path; third: fast dips of VCCINT.
- Test: load b6 again while the chip is hot (the calibration runs again, hot). Stable then without the fan = it is the read point.

## Closed

2026-12-26 00:20, Paul: with a fan the chip is at 46 C; the search stops here, the core goes on. No defect of the core was found. The netlist run of the two programs was stopped, WHDLoad's core
dump was not made, and Frontier's start with the fan is not noted. What stays: why 68 C is too much for a machine that is specified for 85 C. See the idea I216 (the DDR3 read point follows the temperature).

## Result

No change to the core. Tests `t_cpushcode` and `t_cpushpatch` stay in the directed set.
