# I206 Resolve a branch in the clock of its compare

## Goal

Save one clock on every mispredicted compare-and-branch.

## Needs

see Result

## Reads

- `study/README.md` E2, E3
- `doc/ARCHITECTURE.md` section 3

## Files to create or change

- not decided

## Tests to write first

- not decided

## Acceptance

not decided

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

Model row C7: +10 % Dhrystone, +4.5 % mpega, +1 to +3 % Ink. Cost: the flags-to-redirect path in one clock: the two-pipe execute trial lost 0.33 ns with it (E3). Try after T062, only with margin in hand.
