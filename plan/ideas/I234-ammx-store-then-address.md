# I234 An AMMX instruction that writes memory costs 9 clocks more than the same through a register

**Seen** (the RiVA session, 2026-12-30, core simulator, commit log; not looked at in the RTL yet): `PACKUSWB Bn,Bm,(a0)` then `ADDA.L a6,a0`: 19 clocks for 3 steps, 8 times in a block of an inverse DCT:
128 of the 566 clocks of RiVA's IDCT + add.  The rest of that code is 250 instructions in 402 steps with 36 clocks of waiting.

**Who gains:** every AMMX program that packs straight to memory and steps its pointer by a stride; RiVA itself is changed (pack to a register, store later).

**First step:** a loop in `tb/asm` with four cases: with and without the ADDA, `(a0)+` instead, and STORE in the place of PACKUSWB; the commit log says who waits for what.  `doc/ARCHITECTURE.md` section 10 lets a result
come in T+3, so 16 clocks look like a replay (a store whose data a unit makes is killed before they exist, see S04), not like a wait for a result.  Only then decide whether it is worth logic.

## Measured (the RiVA session, 2026-12-30, core simulator, no slowack, warm pass; clocks per repeat)
Each repeat is `PADDW E16,E19,E16`, `PADDW E17,E19,E17` and:

| Behind them | Clocks |
|---|---:|
| `PACKUSWB E17,E16,(a0)`, `ADDA.L a6,a0` | 27.8 |
| the same without ADDA | 26.8 |
| `PACKUSWB E17,E16,(a0)+` | 26.8 |
| `PACKUSWB` to E18, `STORE E18,(a0)`, ADDA | 17.9 |
| `STORE E17,(a0)`, ADDA | 14.8 |
| `STORE E17,(a0)+` | 13.8 |
| `PACKUSWB` to E18, ADDA, no store | 11.8 |

So the ADDA is **not** the cause, as the title said at first.  Two questions are left:
1. PACKUSWB to memory costs 9 clocks more than the same through a register and a STORE (27.8 against 17.9).  Where from?  If it is only the way the microcode goes, that is cheap to repair and every program that packs to memory gains.
2. Four instructions without a store take 11.8 clocks; with a result in T+3 about 7 were expected.  Look at the commit log.
A STORE whose value was made about 10 instructions earlier waits 0 clocks; only a fresh one waits.  RiVA's IDCT + add with two rows interleaved: 433 clocks a block instead of 546, same pixels.
