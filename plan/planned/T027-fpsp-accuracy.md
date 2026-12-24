# T027 FSIN, FETOX and the others through 68040.library on a 64-bit FPU

## Goal

Know early how accurate the functions are that a 68040 leaves to software. The FPSP inside 68040.library was written for a 64-bit mantissa: its argument reduction and tables use extended constants. On the 68080 this never shows, because its core executes these functions itself.

## Needs

T013

## Reads

- `doc/ARCHITECTURE.md` section 9
- `doc/ISA.md` C1, C3
- MC68040 user's manual, section 9 (unimplemented instructions, FSAVE frames)

## Files to create or change

- `sw/fpacc/`: a test program that runs every unimplemented function over its argument range and writes the results
- `tools/fpacc_ref.py`: the exact values and the comparison (error in units of a double's last bit)

## Tests to write first

- With the model at 64 mantissa bits the errors must be those of a real 68040 (under 1 unit). This proves the method before the 53-bit run counts.

## Acceptance

A table in Result: per function the largest and the typical error, at 64 and at 53 bits, for small, medium and large arguments; packed decimal input and output too (Amiga programs print numbers with it).
Pass: no function worse than 8 units in the last place for arguments below 2^20, no hang, no wrong exception.

The FPSP to run is the one in the 68040.library Paul uses. The main session supplies the file; the implementer does not fetch one from the internet.

## If the gate fails

The functions that fail are listed for Paul with the errors. Then I201 (the functions inside the core, as Apollo did) becomes a planned task for those.

## Notes from other tasks

From T013:
- The model has a precision parameter (64 or 53 bits) and runs FPU programs without a simulator: `ref/run_ref.sh`.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
