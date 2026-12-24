# W307 256 instruction bits per clock

## Goal

Paul's list: 256 instruction bits per clock.

## Needs

none

## Reads

- `study/README.md` E2, E6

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

**Why not (value; clock):** exactly 0.0 % on every trace (E2, row C6): two instructions are almost never longer than 16 bytes together. The window costs 4,662 LUTs instead of 2,329 and misses the clock by 2.48 ns (E6). The real 68080 feeds 16 bytes per clock (documented).
