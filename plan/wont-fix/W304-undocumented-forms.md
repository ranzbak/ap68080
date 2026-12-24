# W304 Instructions known only from the decoder sheet; the Line A set

## Goal

SPLAT, PABS, new MOVE8/16/32 forms, MOVS/MOVZ at $0E00, CLR32, HINT, RPC, BGND, Line A instructions.

## Needs

none

## Reads

- `doc/ISA.md` section 7
- `doc/FEASIBILITY.md` N8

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

**Why not (undocumented):** encodings without behaviour. Building them would be inventing instructions, which the project rule forbids. Line A opcodes are the 68040's Line A exception and must stay so.

**Why Apollo managed:** Line A is in no released core (documented). The others are recent or planned.

**What it would take:** a manual page for each; then they are rows for T030.
