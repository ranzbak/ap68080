# I232 MOVEC from the clock counter ($809), later the counters $80A, $80B, $00C

A 68080 counts clocks in CCC (`$809`), readable in user mode too; programs time themselves with it (`dc.w $4E7A,$7809`). Here it is an illegal instruction: `movec_ok()` in
`ap68080_dlane.sv` and `ap68040_decode.sv` takes `$000`-`$007` and `$800`-`$807` without `$802`. Seen 2026-12-29 in an assembler example for Maggie 3D: it would stop at its first
`movec`.

- Behind X080, as ACC0 and ACC1 (`$81C`, `$81D`), which already read in user mode. Read only.
- 32 bits, +1 every clock, wraps (Apollo's guide: after about 43 s at 99 MHz). Estimate 50 to 80 LUTs, not measured.
- Not PCR (`$808`): the 68040.library on the board takes a CPU whose PCR can be read for a 68060 (C11 in `doc/ISA.md`).
- After T082, which works in the same decoder.
Tests: difference of two reads equals the clocks counted by the bench; user mode; a write traps as before; the 68040 set unchanged.
