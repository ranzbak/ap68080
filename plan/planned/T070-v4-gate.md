# T070 Do we match the V4?

## Goal

Decide with measurements whether this core does as many instructions per clock as a Vampire V4 (Paul, 25 December 2026).

## Needs

T064, T065, T066, T067, T068, T069

## Reads

- `study/README.md` E15

## Files to create or change

- `study/README.md` E15, `doc/BUDGET.md`, `doc/FEASIBILITY.md`

## Tests to write first

- none

## Acceptance

Clocks a round, not seconds, at most those of the V4 (E15; published results, 99.26 MHz):

| Test | V4 | this core before the stage, one pipe |
|---|---:|---:|
| SysInfo SPEED | 547 (1.55 instructions a clock) | 1,011 |
| SysInfo MFLOPS | 52.5 | 402 |
| AIBB IMath | 194 | 408 |

Every other AIBB test: at most the clocks of a 68060/50 (T064); a miss there is reported and does not fail the gate. No test slower than on today's core.

In simulation first, then the same programs on the board (SysInfo, AIBB). The image has to fit and meet 113.44 MHz: a match at a lower clock is not a pass without Paul.

## If the gate fails

Within 10 % on every test: report it as such. More: the loss table of T069 for the tests that miss, with what each remaining step would cost in LUTs and clock, and Paul decides. At 113.44 MHz this core reaches the V4's speed with 12.5 % fewer instructions per clock: show both columns.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
