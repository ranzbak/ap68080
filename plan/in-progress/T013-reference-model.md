# T013 Reference model and lock-step bench

## Goal

An instruction-level model of the 68040 part of `doc/ISA.md` that the bench steps at every commit and compares. From here on no pipeline change is trusted without it.

## Needs

T002

## Reads

- `doc/VERIFICATION.md` section 3
- `doc/INTERFACES.md` section 3 (commit port)
- `tools/oracle/dump68k.cpp` (the seed)
- `doc/ISA.md` sections 1, 4
- `doc/TRAPS.md` B1-B9

## Files to create or change

- `ref/ap68080_ref.cpp`, `ref/ap68080_ref.h`: `step()` executes one instruction; state: registers, SR, FP registers, memory writes of the step; `inject_irq(level)`, `inject_berr(addr)`
- `tb/lockstep.cpp` (Verilator harness): at each `commit_valid` step the model and compare PC, written register and value, SR, stores; stop at the first difference and print both
- `tb/run_lock.sh <program> [plusargs]`

## Tests to write first

- The model alone on the imported directed programs: `ref/run_ref.sh <program>` must reach each program's PASS (the programs check themselves). Programs in `tb/dropped.txt` are skipped.
- A self-check of the comparison: `tb/run_lock.sh t_skel +corrupt=reg` (the harness flips one bit of a compared value) must stop with a difference

## Acceptance

```
ref/run_ref.sh all                  # every kept directed program: PASS (integer and FPU)
tb/run_lock.sh t_skel               # LOCK PASS on the skeleton of T012 (if T012 is not done: on the model against itself, and say so)
tb/run_lock.sh t_skel +corrupt=reg  # LOCK FAIL at a named commit
```

## If the gate fails

The model's FPU has a precision parameter: 64 mantissa bits for these programs, 53 for the core (`doc/VERIFICATION.md` section 2a). With 64: FPU programs that differ in the last bit between the model and the directed program's expectation: the program is right (it passed on the AP68040); fix the model, never the expectation.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
