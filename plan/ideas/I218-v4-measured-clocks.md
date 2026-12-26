# I218 Pairs that a real 68080 is measured to make

Source: section 1 of `OPTIMIZATION_68080.md` in github.com/Rudi7503/mpega_Rudi_combo (read 2026-12-26). The author measured with the CPU's own counters on an Apollo A6000, core 12900, interrupts off. One author's numbers, not checked by us. Clocks without the loop:

| Instructions | Clocks | Pipes |
|---|---:|---|
| `move.l (a3)+,d3; move.l (a3)+,d4` | 0.99 | both in pipe 1, one 64-bit load |
| `move.l (a3)+,d3; move.l 4(a3),d4` | 0.99 | 1 and 2 |
| `macl (a0)+,d3,acc0; macl (a2)+,d4,acc1` | 0.99 | 1 and 2 |
| `macl d0,d3,acc0; macl d1,d4,acc1` | 0.99 | 1 and 2 |
| the fused double load and one register MACL | 0.99 | three instructions |
| `movec acc0,d0; movec acc1,d1` | 1.99 | 1; does not pair with MOVEA.L either |
| `asr.l d2,d0; asr.l d2,d1` | 1.00 | 1 and 2 |
| `asr.l #8` and `#2` on two registers, four instructions | 2.00 | 1 and 2 |
| MOVE and ADD twice, OR, CMP, BHI | 3.99 | 7 instructions |
| `adda.w #n` beside a load or MACL | 0 more | 2 |

What it says for us:

- Two shifts and two loads pair on the 68080. Measure the same lines on this core first (T069's loss table), then decide.
- Two MACL in one clock need a second multiplier path, and two loads. Only the MP3 library is known to gain. Not before the pairs that all programs use.
- The fused double load is the cheap one: one address, one 64-bit read, two register writes. The write ports are the question.
- A MOVEC from an accumulator clears it there too (ISA.md section on MACL).

Take it up when T069's result is in and T070 is still missed.
