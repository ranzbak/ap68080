# T064 The V4 yardstick

## Goal

A table of clocks for each round of the same test on this core and on a real Vampire V4, for enough tests that tuning for one benchmark shows.

## Needs

nothing. Can run at any time, beside other tasks.

## Reads

- `study/README.md` E15: what is measured so far, how the V4's clocks are worked out from a published result
- `tb/tools/aibb.py`, `tb/tools/sysinfo.py`
- amiga.resource.cx/perf: AIBB results of real 68060/50 cards

## Files to create or change

- `study/README.md` E15: one row for each test
- `tb/tools/aibb.py`: Sort (too long for the default timeout), EmuTest

## Tests to write first

- none

## Acceptance

Every test of E15 has a value for this core. There is no V4 to measure on (Paul, 25 December 2026): V4 values come from published results only, with
source, core and clock. A test without one gets the clocks of a real 68060/50 from the database as its mark; check first which code (68000 or 68020) that result ran.

## If the gate fails

n/a

## Plan

1. AIBB's own data (hunk 2 of the program): the seconds of its A600, A1200, A3000 and A4000 for every test and code type. A published index is then seconds, and with the clock and the
   number of rounds clocks a round.
2. V4 results of the whole of AIBB: search; IMath against Apollo's figure as the check of the clock.
3. `tb/tools/aibb.py`: Sort and EmuTest, the 68000 code of the integer tests (what a 68060 result ran), "CP Math" (what the V4 result ran), InstTest, FTrace.
4. `tb/run_yardstick.sh`: one command for every row, so T068 and T070 only run it again. The table and what it says into `study/README.md` E15.

## Progress

- 2026-12-26: a video of all of AIBB 6.8 on a V4 at 85 MHz found, so every AIBB test has a V4 value and the 68060 is only a second mark. AIBB's data hunk has the seconds of its comparison machines.
- 2026-12-26: the 68060/50 results ran 68000 code (IMath), so the 68000 code of the integer tests is on the bench too. Savage, TranTest and FTrace with CP Math need FATAN, FETOX, FLOGN, FASIN: not on the bench.
- 2026-12-26: a first run of FTrace with CP Math failed (vector 11, FASIN); its 40 Math code runs.

## Result

Commit f902ec3, the core of e4c59db (main 7d7f90c has the same `rtl/`), on the VM, 3 cores, 6 minutes: `tb/run_yardstick.sh`. The table is in `study/README.md` E15.

- All 13 AIBB tests, SysInfo's two and xSysInfo have a value for this core. Sort: 7,654,211 clocks a round (V4 9,719,269), EmuTest 3,848 (V4 3,550). Added: InstTest, FTrace, the 68000 and CP Math variants.
- V4 values: SysInfo from 99.26 MHz, AIBB from 85 MHz; missing for xSysInfo. Three AIBB rows (Savage, FTrace, TranTest) compare other code; marked.
- Simulation against the board (p5a): IMath, FMath the same, Savage 0.7 %, SPEED 0.1 %, IMath with 68000 code 2 %, FMatrix 4 % (memory).
- Not done: Flops, BeachBall, MemTest, the graphics tests. The code of AIBB 6.8 was not compared with 6.5's.
- After T068: `tb/run_yardstick.sh`, then the columns of this core in E15.
