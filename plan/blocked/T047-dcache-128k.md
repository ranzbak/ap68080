# T047 128 KB data cache as the default

## Goal

Ship with `DC_KB=128` as Paul's list asked.

## Needs

decision D2 in `doc/FEASIBILITY.md`

## Reads

- `doc/BUDGET.md` section 3
- `study/README.md` E2c, E5

## Files to create or change

- the default of `DC_KB`

## Tests to write first

- none: the parameter is tested at 16 and 128 in T011

## Acceptance

Image builds with 34 tiles for the data cache; block RAM total <= 135; mpega and Ink measured against 64 KB on the board.

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

**Waits for:** Paul's decision D2. Recommendation: no. Under 3 % fewer misses (M), 16 of the 17 free block RAM tiles (T021 took 1.5 for the second copy of the instruction tags).
