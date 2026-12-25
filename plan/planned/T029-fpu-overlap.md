# T029 The FPU beside other instructions

## Goal

Integer, AMMX and load/store instructions run on while an FPU operation is under way, and FPU instructions follow each other at the rate of the pipelined unit. Exceptions stay as they are after T018.

## Needs

T018, T028

## Reads

- `doc/ARCHITECTURE.md` section 9 ("What overlapping the FPU needs") and section 3 ("Late results")
- `plan/*/T018-fpu-attach.md` and `plan/*/T028-overlapped-units.md`: Result

## Files to create or change

- `rtl/ap68080_issue.sv` (fixed `n` for the uops that need no wait), `rtl/ap68080_agen.sv` (busy bits of FP registers and FPSR, FPCR, FPIAR), `rtl/ap68080_units.sv`, `rtl/ap68040_fpif.sv`
- `study/model/skeleton.py`: the measured clocks

## Tests to write first

- `t_fpmove_clk` is red already; `t_overlap` loop 8 gets its limit (4 clocks, not 13)
- `t_fpu_dep.s`: every pair of producer and reader of an FP register, FPSR (FBcc, FScc), FPCR and FPIAR with 0 to 8 instructions in between; random operands, against the model in lock step
- Planted faults: a busy bit set too late, cleared too early, not cleared by a kill

## Acceptance

Step 1, the cheap part (GET, MVR, CRR, LIST and EAL with a fixed `n`), is a commit of its own; step 2 the overlap.
```
tb/run_tests.sh +cap=3 <sets fpu, sup, int_direct> t_overlap t_fpu_late t_fpu_dep t_fpmove_clk   # t_fpmove_clk needs T020 for its clock register: merge it when it is in main
tb/run_lock.sh t_irq_fpu +irq=rand +seeds=24            # and t_fpu_dep, t_fpexc, fpu set
FPU corpus as in T018                                   # 905/905 and 48/48, 0 mismatches
```
The model's Whetstone (`study/model/skeleton.py`) at least 1.9 with the measured clocks. Gate as T018's: at most 0.2 ns below it.

## If the gate fails

Keep step 1. Registers in front of the FPU cost a clock of latency, not the overlap: take that before a slower clock.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
