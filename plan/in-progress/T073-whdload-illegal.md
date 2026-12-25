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

## Open

Random interrupts and chipset writes; the same two programs on Vivado's netlist; the core dump of WHDLoad.

## Result
