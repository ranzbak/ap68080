# T033 Reference model: 68080 groups

## Goal

The model knows the 68080 additions, written from the manual by an agent that has not read the RTL of those instructions.

## Needs

T013

## Reads

- `doc/ISA.md` sections 1, 2, 6
- `doc/VERIFICATION.md` section 3
- the manual pages named in `doc/ISA.md`. **Do not read `rtl/ap68080_ammx.sv`, `rtl/ap68080_exec.sv` or the tests of T030/T032.**

## Files to create or change

- `ref/ap68080_ref.cpp` (groups: bank and registers; 64-bit integer; AMMX; FPU additions)
- `ref/test_x080.cpp`: the examples that the manual pages give, as unit tests

## Tests to write first

- `ref/test_x080.cpp` first, from the manual's own examples

## Acceptance

```
make -C ref test                 # all unit tests pass
tb/run_lock.sh t_x080_* ; tb/run_lock.sh t_ammx*     # every difference is listed in Result with the manual's sentence; each is resolved as "RTL wrong", "model wrong" or "manual unclear"
```

## If the gate fails

"Manual unclear" cases go to Paul as a list; the instruction stays as the RTL has it if it matches the AP68040 build that already runs real AMMX programs.

## Notes from other tasks

From T013:
- The model has only PADDB on the low halves of the data registers from the 68080 part.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
