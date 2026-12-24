# T032 The complete 64-bit AMMX

## Goal

Every instruction of the AMMX list in `doc/ISA.md` section 2 marked "build", with all operand forms (register, memory, immediate, B registers as base).

## Needs

T030

## Reads

- `doc/ISA.md` section 2 (the list with its documentation status)
- `doc/ARCHITECTURE.md` section 10
- AP68040 `doc/AMMX.md`, imported `rtl/ap68040_ammx.sv`, `tb/asm/t_ammx*.s`, `tb/tools/gen_ammx.py`, `sw/ammxtest`
- project rule: AMMX code must run unmodified on a real 68080; no invented instruction

## Files to create or change

- `rtl/ap68080_ammx.sv`, `tools/isa.py`, `tb/tools/gen_ammx.py` (new rows)
- `sw/ammxtest` (new rows; this program also runs on a real 68080)

## Tests to write first

- `gen_ammx.py` computes the expected result of each instruction from its definition for 1,000 random operands; the generated programs fail first
- An encoding check against a second assembler: assemble each instruction with vasm (`-m68080`) and compare the bytes with `tools/isa.py`'s pattern

## Acceptance

```
tb/run_tests.sh t_ammx*
tb/run_lock.sh t_ammx_rand +seeds=50          # needs the model's AMMX group from T033; until then PASS of the self-checking programs is the gate
```
On the VM: `syn/ooc.sh core_ammx ap68080 <period>`: WNS not below the last recorded core fit by more than 0.2 ns; AMMX unit <= 2,800 LUTs.

## If the gate fails

PADDUSW/PSUBUSW: unsigned (decision D5); the signed variant is blocked task T048.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
