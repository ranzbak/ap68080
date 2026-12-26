# T076 WHDLoad: "Illegal Instruction" at Resload $48EC, again (T073 closed too early)

## Goal

Find and fix what stops WHDLoad 18.3 programs in the same place on every image.

## Evidence

- 25 December, image b6 (one pipe), Frontier: vector 4 at $57EEC8EC, Resload $48EC (T073).
- 26 December, image p5a (two pipes), NopAGA: vector 4 at $57FF88EC, Resload **$48EC**. Memory holds $57FF88EA CPUSHA BC, EC NOP, EE MOVEC D2,CACR, F2 NOP, F4 CINVA BC, F6 NOP, F8 MOVEC CACR,D2, FC MOVE.L D2,($D9C,A4). CACR 80008000 afterwards.
- Chip 43 C, 46.4 C at most since the load. So **not heat**: T073's first suspect is out, and I216 loses its reason.
- The same instruction in two programs, at two addresses, with two versions of the core: logic, or what WHDLoad does there, not a weak signal.

## Not known

Whether every WHDLoad title fails; whether the option NoMMU changes it (WHDLoad uses the MMU of a 68040 unless told not to; this core has none; SysInfo shows "68040 (NOT IN USE)"); the registers at the exception (WHDLoad's CoreDump).

## Ruled out by reading

- A BANK prefix left over from what was fetched behind CPUSHA (vector 4 too): the PC in the frame would be the prefix's.

## Progress

- 26 Dec: `x_whd0` to `x_whd3` (branch t076): t_cpushcode with all 256 combinations of DTT0, ITT0, CACR before and CACR after; T073 had 14 of them and none with the caches off before.
  All 16 runs PASS on the VM (+wait=rand, with and without +irq=rand, one pipe and two): the cache modes alone are not it. Eleven places in a line, not 32.
- 26 Dec: Paul is asked to try WHDLoad's NoMMU and to send .whdl_register.
- 26 Dec 22:4x, Paul on image p5a: **with WHDLoad's option NoMMU the demos run.** So what stops them is WHDLoad's use of an MMU this core does not have. HOW that ends in vector 4 behind CPUSHA is not
  shown: reading WHDLoad's MMU setup would need its unpacked program, which we leave alone.
- WHDLoad 18.7's manual: without the MMU its default setup turns BOTH caches off for the program it starts; `DCache` turns both on, `Cache` the instruction cache only. Its memory protection is lost.
  It never uses the MMU of a Vampire (since 18.3), how it recognises one is not known. To try: `Set68080` (AttnFlags bit 10), then a title without NoMMU.

## Result
