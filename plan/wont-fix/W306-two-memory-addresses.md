# W306 Two memory addresses per clock (three EA units)

## Goal

Paul's list: 3 EA units.

## Needs

none

## Reads

- `study/README.md` E2
- `doc/FEASIBILITY.md` section 2

## Files to create or change

- none

## Tests to write first

- none

## Acceptance

n/a

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

**Why not (value):** 0 to +2.4 % in the model (E2, row C5), for a second address adder, a second data cache read port (the block RAMs' second port is the write port) and a second store-buffer compare. The real 68080 has one memory address per clock (documented).
