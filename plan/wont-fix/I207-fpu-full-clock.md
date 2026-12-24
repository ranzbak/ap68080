# I207 FPU at the full clock

## Goal

Cut the FPU's mantissa loop into two stages so that it runs every clock.

## Needs

see Result

## Reads

- `doc/ARCHITECTURE.md` section 9
- `study/README.md` E8
- `doc/FEASIBILITY.md` N5, D6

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

Model row C10: Whetstone 1.32 to 2.10, Ink +9 to +17 %. The loop is 44 logic levels at 10.28 ns (E8); two stages of 22 levels. About 1,500 LUTs of registers (E). The result must stay bit-exact: the FPU bench and the corpus FPU groups are the proof. Decision D6 after the first board image.

**Closed 2026-12-24:** decision D6 replaces the 80-bit FPU by a 64-bit one on the full clock (T026).
