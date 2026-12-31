# T089 The sound unit gets its answer during long pushes and slow reads

From Natty's measurements (31 Dec 2026, `sim/kick/natty.sh wait` of MinimigAGA_TC64, core 59c18d3), `snd_req` to `snd_ok` in clocks: 197,054 in a CPUSHA of 64 KB, 531,821 behind a blit with BLTPRI while the CPU reads chip RAM, 9,222 at a push for the 3D engine, 8,110 in a CPUSHP, 1,708 at a flip.
`doc/MEMORY.md` section 4 has the rules.

## Goal
Under 750 clocks in all of these; more at STOP and in a loop of CPUSHL is harmless up to about 1,200. A changed line is in memory before its `snd_ok`; CPUSH loses nothing; with `EXT_SOUND=0` nothing changes; with it at most 60 LUTs more.

## Plan
One mechanism for both cases (`ins` in `ap68080_dcache.sv`): the engine that pushes, `ks`, takes the line of the question in between, as a push of one line that stays valid, and answers when the bus is free (`K_ANS`).
- In a push of everything or of a page: at the start of a set, and between two ways of a set (`K_PART` ends the ways that are done, then the set comes again). Set and kind are kept (`ksv`, `kall`); the page of a CPUSHP is still in `cm_addr`. Count, round and interrupts of the push do not notice.
  At least one way is done between two answers.
- While the CPU waits for a read that takes no line (`W_BUS`): `ks` is free then. If it is still at work when the read ends, the access waits (`W_LINE`).
- In front of a fill (`f_rdy`): the fill waits for the look at the line. Misses one behind the other, each with a victim to write, took the port again and again otherwise.
- The fetch's answer moves into a register (`iok`): the unit that asks no longer waits until the fetch gets the bus.

## Limits
- A dirty line while the CPU waits for such a read: it leaves when the read ends, up to 5.6 ms. The core has one memory port. What a program can do: `doc/MEMORY.md` section 4.
- What was on its way before the question goes first, as before: stores that wait in the store buffer, and those that the same MOVEM still brings; a fill or a fetch that is on the bus. In `fill` that makes 1,119 clocks once in 107,564 questions
  (a fill 410, then a fetch that held the bus for 506, then the line's 16 long words), and up to 1,033 with an interrupt's MOVEM to chip RAM. Harmless for the sound: it reads one line ahead.

## Result
The longest answer in the whole machine (`sim/kick/natty.sh wait`), clocks. Before: core 59c18d3. After: this one, on MinimigAGA_TC64 cc-a03 b76b6d2f, ROM nattyco (md5 e79e9fd1); on e5848973 with the ROM before (9bad6e51) the same, but 426 at the CPUSHP.

| step | 59c18d3 | T089 |
|---|---|---|
| 13 CPUSHA of 64 KB | 197,054 | 214 |
| 14 a loop of CPUSHL | 858 | 222 |
| 16 a blit with BLTPRI | 531,821 | 810 (1 of 1,568 over 750: stores for the chipset in front) |
| 19 flips | 1,708 | 556 |
| 1a the 3D engine's jobs | 9,222 | 608 |
| 1b STOP | 1,402 | 11 |
| 1c CPUSHP | 8,110 | 170 |

All others 682 at most; no line read without an answer.

A stream of stores into the card kept a question waiting 48,460 clocks: a fetch waited in `I_CHK` for an empty store buffer, and the question behind it. Repaired, mutants 57 and 58.

`natty.sh fill` (nattyfill, md5 05c2a457), the same on e5848973 and on b76b6d2f: 107,564 questions, 402,087 samples, 4 wrong in step 11, for one line was read without an answer. The core's answer is not the cause: the question for another channel ended 14 clocks behind
the turn of the channel that had missed the first line of its loop; its next turn came 242 clocks later, and in that same turn Natty's time limit struck, 2 clocks behind the question. With one line changed in `natty.v` (a channel that asks in its own turn does not raise the limit in that turn; sent to A03, not committed): none without
an answer, none wrong, on b76b6d2f. The event is one in 107,564, so the count proves little; the trace does.

## Checks
- Lint. `tb_extw` with the sound: 3,200 seeds in three variants, 400 without it. Mutants 45 to 60: all caught. 1 to 44 again on this RTL: all caught.
- `tb/run_tests.sh` with the map and the sound: all passed. `tb/run_h01crit.sh SOUND=1`: 1,080 directed runs, 497 real ones.
- Without `EXT_SOUND`: proven equal for the engine and the questions (yosys `equiv_*`), and the same at every clock (`syn/same_core.sh`, 48 runs, 84,649,813 clocks).
- Size (yosys, the engine and the questions, no fit): with `EXT_SOUND` 299 -> 360 LUTs; longest path 4 LUTs in both. No Vivado, no board.
