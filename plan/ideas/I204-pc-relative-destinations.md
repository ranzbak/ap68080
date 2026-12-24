# I204 PC-relative destination operands

## Goal

The 68080 allows some writes to d16(PC); the 68040 does not.

## Needs

see Result

## Reads

- `doc/ISA.md` C20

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

Conflicts with the 68040's illegal-instruction behaviour; the 68080's own implementation has a documented fault. Under `X080` only, if a program needs it.
