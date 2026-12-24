# I202 Sequential prefetch into the data cache

## Goal

Fetch the next line when two misses in a row are sequential, as the 68080's memory controller does (documented).

## Needs

see Result

## Reads

- `doc/MEMORY.md` section 2
- `doc/FEASIBILITY.md` N13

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

Not measured. Needs T045's numbers. Risk: prefetch reads must never touch device regions (`mem_cach` only).
