# T077 The instruction cache uses all four ways

## Goal

Code in sequence uses the whole 32 KB. Today `fl_rr` in `rtl/ap68080_fetch.sv` moves on with every fill, whatever the set: a loop body over 8 KB misses on every line (idea I221, found in T075).

## Needs

T075

## Reads

- `plan/ideas/I221-code-way.md`, `plan/done/T075*` (the same fault in the data cache: its rule, its planted faults), `rtl/ap68080_fetch.sv`, `doc/ARCHITECTURE.md`, `study/README.md` E2d

## Files to create or change

- `rtl/ap68080_fetch.sv`, one directed test, the unit bench of the fetch unit if it needs it, `doc/ARCHITECTURE.md`

## Tests to write first

- A loop of 4, 8, 12, 16, 24 and 30 KB of straight code; the fills of the second round counted. Red today above 8 KB.
- Code whose lines are 128 bytes apart (every other set), so that a rule that only looks at the last set fails.

## Acceptance

- No fill in the second round of a loop up to 30 KB, with either step.
- Clocks before and after: dhry.c, xSysInfo, AIBB, SysInfo; none slower by more than 0.5 %. Misses per 1000 instructions on the trace of mpega.
- run_tests.sh, run_rand.sh, run_lock.sh, the fetch unit bench, with PIPES=1 and PIPES=2 FUSE=1.
- syn/gate_t077.sh: WNS >= 0 with one and two pipes, at most 20 LUTs more than main, no path that touches the way over 9 levels.

## If the gate fails

Read the turn a clock earlier into a register, as T075 did. If that costs a clock for each fetch or fill, stop and report.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
