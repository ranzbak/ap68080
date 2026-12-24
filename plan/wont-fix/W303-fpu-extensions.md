# W303 FP8-FP31, three-operand FPU instructions

## Goal

68080 FPU extensions.

## Needs

none

## Reads

- `doc/ISA.md` section 7
- `doc/FEASIBILITY.md` N7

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

**Who notices:** no program found.

**Why not (undocumented; 68040):** listed, not specified. the BANK form is documented but Apollo has dropped it for future cores (`bank-prefix.md`). FSAVE and FMOVEM frames of the 68040 have no place for 24 more registers, so exec could not switch tasks correctly.

**Why Apollo managed:** their boot ROM and their own OS build know the extra registers (inferred); a stock Kickstart does not.

**What it would take:** their documentation and an OS patch like `Set68080`.
