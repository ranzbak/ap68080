# I205 Remove the SDRAM controller's second-level CPU cache

## Goal

Save 1,048 LUTs in the superproject once the 64 KB data cache makes it redundant.

## Needs

see Result

## Reads

- `doc/MEMORY.md` section 5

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

It also does write combining and chip RAM coherency (project note `lutsave-branch`). Measure after T042.
