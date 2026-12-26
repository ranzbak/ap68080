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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
