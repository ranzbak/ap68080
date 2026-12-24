# T030 68080 integer additions

## Goal

The rows of `doc/ISA.md` section 2 marked "build" for the integer unit: BANK prefix, E and B registers, the 64-bit forms, the extended branches and DBcc.L, and the others listed there.

## Needs

T019

## Reads

- `doc/ISA.md` sections 1, 2, 6
- `doc/ARCHITECTURE.md` section 8
- `~/work/amiga/ApolloKnowledgeBase/core/cpu-68080/prm/` (third-party notes: cite, do not copy) and the official manual named in `doc/ISA.md` section 0
- AP68040 `doc/AMMX.md` (what exists already)

## Files to create or change

- `tools/isa.py` (new rows), `rtl/ap68080_decode.sv`, `ap68080_issue.sv` (these instructions issue alone), `ap68080_rf.sv`, `ap68080_exec.sv`
- `tb/asm/t_x080_*.s`, one per row

## Tests to write first

- One program per row of the table, written from the manual page before the RTL; each must FAIL (illegal instruction) first
- With `X080=0` every one of these opcodes traps exactly as on the 68040: `tb/asm/t_x080_off.s`

## Acceptance

```
tb/build_decode.sh                                  # DECODE PASS with the new rows
tb/run_tests.sh t_x080_*
DEFS="+define+X080=0" tb/run_tests.sh t_x080_off
```

## If the gate fails

A manual page that leaves a result undefined (flags, upper halves): do not guess. Mark the row "trap" in `doc/ISA.md` and list it in Result for Paul.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
