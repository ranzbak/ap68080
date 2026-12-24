# T062 Two pipes: does it meet the clock and fit?

## Goal

Decide with measurements whether `PIPES=2` ships.

## Needs

T060

## Reads

- `doc/BUDGET.md`
- `doc/FEASIBILITY.md` D8

## Files to create or change

- `doc/BUDGET.md` (measured columns)

## Tests to write first

- none

## Acceptance

On the VM: `syn/ooc.sh core_p2 ap68080 <period> PIPES=2` and one image by the main session.
Gate: image WNS >= 0; CPU <= 37,000 LUTs; slices <= 99 %; xSysInfo on the board >= 1.08x the one-pipe image.
Pass: `PIPES=2` becomes the default. Fail: `PIPES=1` ships, the numbers go to `doc/BUDGET.md`, and this file moves to done with that result.

## If the gate fails

One retry on the three worst paths. The window shift (D1) is expected to be the worst; the remedy with the smallest loss is to allow the second slot only when the first instruction is 2 or 4 bytes long.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
