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

(dated lines, only added to)

## Result

(test command, result, commit hash)
