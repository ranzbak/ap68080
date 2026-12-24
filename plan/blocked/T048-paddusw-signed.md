# T048 PADDUSW/PSUBUSW with signed saturation

## Goal

If a real 68080 saturates signed for codes 15 and 17, change ours.

## Needs

decision D5 in `doc/FEASIBILITY.md`; a log of `sw/ammxtest` from a real 68080

## Reads

- `doc/ISA.md` C16
- project note `ammx-068080-rule`

## Files to create or change

- `rtl/ap68080_ammx.sv`, `tb/tools/gen_ammx.py`

## Tests to write first

- the `ammxtest` rows for both instructions

## Acceptance

`ammxtest` log equal to the real 68080's.

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

**Waits for:** a run on real hardware. Nobody in the project has a 68080.
