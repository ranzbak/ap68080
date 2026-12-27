# I228 Bit fields without holding EX

## Goal

BFEXTU, BFEXTS, BFFFO, BFTST of a register in 3 clocks instead of 8, of memory in a few instead of 16. The 68080 needs 3 (BFFFO Dn) and 1 (BFEXTU (An)).

## Needs

nothing

## Reads

- `plan/in-progress/T066-one-step-exg.md` (or `done/`), part B; `tools/ucode.py` (`BF_*`), `doc/ARCHITECTURE.md` section 3 (units that hold EX, late results)

## Files to create or change

- `tools/ucode.py`, `rtl/ap68080_units.sv`, `rtl/ap68080_iuop.sv`

## Tests to write first

- `t_bf`, `t_bitfield_cache`, `audit_bf*` cover the results; clocks in `t_overlap`

## Acceptance

not decided: none of AIBB's tests, SysInfo, Dhrystone or Whetstone has a bit field. Find a program first (the MP3 library, decompressors)

## If the gate fails

n/a

## Plan

Not worked out. With offset and width in the instruction the field of a register is a shift and a mask: one late uop of the shifter. Of memory: one load of 4 or 8 bytes when the field does not leave them.

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
