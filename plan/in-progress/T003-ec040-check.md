# T003 Check the no-MMU behaviour against the Motorola manual

## Goal

`doc/ISA.md` section 4 was written from memory of the MC68040 user's manual. Every row is checked against the manual and corrected.

## Needs

none

## Reads

- `doc/ISA.md` section 4
- Superproject `doc/MC68040RC25A.PDF` and the MC68040 user's manual (appendix on the MC68EC040 and MC68LC040; sections on MOVEC, PFLUSH, PTEST, the access control registers)
- `~/work/amiga/ApolloKnowledgeBase/core/cpu-68080/core-at-a-glance.md` (third-party notes: cite, do not copy)

## Files to create or change

- `doc/ISA.md` section 4: each row gets the manual's section number; rows that were wrong are corrected
- `tb/asm/t_ec040.s` (new, the test for T020): for every row, the instruction in supervisor and in user mode with the expected result or vector

## Tests to write first

- `tb/asm/t_ec040.s` is the test; it is written here from the manual and run in T020

## Acceptance

Result holds a table: row, manual section, "confirmed" or the correction. `t_ec040.s` assembles:
```
tb/build_asm.sh t_ec040
```

## If the gate fails

If the manual says the EC040 leaves a case undefined (TC writes, PTEST), keep the row of `ISA.md` and mark it "undefined on the EC040; our choice".

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
