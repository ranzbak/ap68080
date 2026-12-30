# I234 An AMMX instruction that writes memory, with a change of its address register behind it

**Seen** (the RiVA session, 2026-12-30, core simulator, commit log; not looked at in the RTL yet): `PACKUSWB Bn,Bm,(a0)` then `ADDA.L a6,a0`: 19 clocks for 3 steps, 8 times in a block of an inverse DCT:
128 of the 566 clocks of RiVA's IDCT + add.  The rest of that code is 250 instructions in 402 steps with 36 clocks of waiting.

**Who gains:** every AMMX program that packs straight to memory and steps its pointer by a stride; RiVA itself is changed (pack to a register, store later).

**First step:** a loop in `tb/asm` with four cases: with and without the ADDA, `(a0)+` instead, and STORE in the place of PACKUSWB; the commit log says who waits for what.  `doc/ARCHITECTURE.md` section 10 lets a result
come in T+3, so 16 clocks look like a replay (a store whose data a unit makes is killed before they exist, see S04), not like a wait for a result.  Only then decide whether it is worth logic.
