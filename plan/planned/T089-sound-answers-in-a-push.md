# T089 The sound unit gets its answer during long pushes and slow reads

From Natty's measurements (31 Dec 2026, `sim/kick/natty.sh wait` of MinimigAGA_TC64, core 59c18d3), `snd_req` to `snd_ok` in clocks: 197,054 in a CPUSHA of 64 KB, 531,821 behind a blit with BLTPRI while the CPU reads chip RAM, 9,222 at a push for the 3D engine, 8,110 in a CPUSHP, 1,708 at a flip.
`doc/MEMORY.md` section 4 has the rules.

## Goal
Under 750 clocks in all of these; more at STOP and in a loop of CPUSHL is harmless up to about 1,200. A changed line is in memory before its `snd_ok`; CPUSH loses nothing; with `EXT_SOUND=0` nothing changes; with it at most 60 LUTs more.

## Plan
One mechanism for all cases (`ins` in `ap68080_dcache.sv`): the engine that pushes, `ks`, takes the line of the question in between, as a push of one line that stays valid, and answers when no write is on the bus (`K_ANS`).
- In a push of everything or of a page: at the start of a set, and between two ways of a set (`K_PART` ends the ways that are done, then the set comes again). Set and kind are kept (`ksv`, `kall`); the page of a CPUSHP is still in `cm_addr`. Count, round and interrupts of the push do not notice:
  the sound's line does not count as work done (`kmay`), and a part has written one way at least. Ways that stay dirty (`EXT_MAP`) do not count, or with a question every few clocks the set would never end (found by the critic).
- While the CPU is held (`cpu_w`): it waits for a read that takes no line, for room in the store buffer, for a miss or in front of its fill, or stands still for the question (`I_STOP`). What it waits for waits for `ks` (`s_in`). Not in front of a line that must leave for an access that is not cached: `ks` would not know it any more.
- Stores in front (from the critic's measurements): a question waits only for those into its own line. The compare is the one that loads have with the store buffer (`sl`): the look has the line on that address. While the line is written the buffer is shut (`shut`), so its long words are not
  behind a store each. Nothing can enter the buffer meanwhile, for the CPU is held. A push may overtake stores into other lines: a copyback line may leave at any time.
- The fetch's answer moves into a register (`iok`): the unit that asks no longer waits until the fetch gets the bus.

## Limits
- A dirty line while the CPU waits for a read that takes no line: it leaves when the read ends, up to 5.6 ms behind a blit with BLTPRI. The core has one memory port. What a program can do: `doc/MEMORY.md` section 4.
- What is on the bus ends first: a store, a fill, a fetch. Stores into the line itself go first, behind those that stand in front of them.

## Result
The longest answer in the whole machine (`sim/kick/natty.sh wait` of MinimigAGA_TC64), clocks. First version: 00b0c28, which waited for all stores. All with cc-a03 8bb41f5b, the first version with b76b6d2f; ROM nattyco (md5 e79e9fd1).

| step | 59c18d3 | first version | now |
|---|---|---|---|
| 13 CPUSHA of 64 KB | 197,054 | 214 | 653 (behind a fill and a fetch) |
| 14 a loop of CPUSHL | 858 | 222 | 569 (behind a fetch) |
| 16 a blit with BLTPRI | 531,821 | 810 | 7 |
| 19 flips | 1,708 | 556 | 91 |
| 1a the 3D engine's jobs | 9,222 | 608 | 204 |
| 1b STOP | 1,402 | 11 | 28 |
| 1c CPUSHP | 8,110 | 170 | 164 |

All others 443 at most; 32,092 questions, no line read without an answer.

The critic's steps, 16 channels at 60 kHz beside stores into chip RAM (his nattyco.c, ROM md5 2c1d8d41):

| step | first version (his figures) | now |
|---|---|---|
| MOVEM.L | 1,147, 197 of 450 lines without an answer | 124, none |
| MOVEM.L on an odd word | 1,594, 278 of 414 | 187, none |
| a copy to chip RAM | | 140, none |

Beside a unit that fills the memory's time (`natty.sh fill`, the same ROM): 106,817 questions, none of 399,282 samples wrong, no line read without an answer; two answers took more than 750 clocks, 782 at most, behind a push's writes and a fetch of 525 clocks.

A stream of stores into the card kept a question waiting 48,460 clocks: a fetch waited in `I_CHK` for an empty store buffer, and the question behind it. Repaired, mutants 57 and 58.

## Checks
- `tb_extw` on the final core: 1,973 random programs in 10 forms (map and sound; with a screen; sound alone, `PIPES=1`; a question 0, 3 or 20 clocks behind each answer; CINVP; resets; long pushes), no wrong byte in memory or at an answer. (The bench asked for 100 jobs that write the start only, whatever the number of programs: with a screen half of the groups of 50 programs had 85 to 93. It asks for one per program now.)
- Mutants 1 to 70, each caught by the test in its head. `tb/run_h01crit.sh SOUND=1` (dir, real): 1,080 and 497 runs, all pass.
- `EXT_SOUND=0`: formally the same machine as 1ca0cc7 (193 of 193 cells). With `EXT_SOUND=1` and nobody asking: all outputs the same over 45 million clocks (`syn/same_core.sh`, six programs).
- Size of the push engine with the questions (yosys, no fit): 294 LUTs before T089, 361 in the first version, 353 now.
- All programs of `tb/run_tests.sh` with map and sound: 772 runs, all pass. With `+sndq=60`: 753 pass, none reads old data; the 19 others are t_cache2, t_cbsplit, t_cmodes, t_fpmove_clk and t_overlap, which failed beside the questions with the first version too (the critic looked into each: they count beats or clocks; `doc/VERIFICATION.md`).
- Not done: a build for the chip, the board. FMOVEM.X on an odd word beside the sound in the whole machine: 171 clocks at most (the critic's second run, first version 1,562).
