# T080 FMOVE to and from FPCR and FPSR, and FMOVE.L/.W/.B FPn,<ea>, without holding the CPU

## Goal

FMOVE.L <ea>,FPCR and back in 1 to 3 clocks instead of 17 and 19; FMOVE.B, .W, .L FPn to Dn or memory in a few clocks instead of 26. A C compiler sets the rounding mode around each conversion to an integer, so real programs gain.

## Needs

T068

## Reads

- `plan/ideas/I227-fpcr-and-integer-stores.md`; `plan/done/T066-one-step-exg.md` part B (what each costs in the benchmarks); `plan/done/T068-fpu-moves.md` (the short way of FMOVE.S and .D to memory)
- `doc/ARCHITECTURE.md` section 9: "Beside other instructions", "Stores beside the pipeline", FINT and FINTRZ

## Files to create or change

- `rtl/ap68080_fpif.sv`, `rtl/ap68080_iuop.sv`, the FPU, `tools/ucode.py` if the routines change
- T079 runs beside this task and has: the operand classes of the pipeline (NaN, infinity) and `fp_odd`. Leave those alone.

## Tests to write first

- `t_fpstore` for the integer formats: every rounding mode, the largest and smallest number that fits, one more, NaN, infinity, a denormal; to Dn (upper bits of .B and .W unchanged) and to memory at every place of a line; INEX2, OPERR, AINEX in FPSR
- FPCR changed between two operations that are still under way: each has the rounding mode and precision of its own place in the program; an exception switched on or off there
- FPSR read behind operations that are still under way; an interrupt and a bus error on the store
- clocks in `t_overlap`

## Acceptance

```
tb/run_bench.sh                              # Whetstone at least 10 % fewer clocks (374,146 with two pipes)
tb/run_tests.sh ; tb/run_rand.sh 1 300       # ALL PASSED, RAND PASS, with two pipes and with one
tb/run_unit.sh fpu53 +seeds=20 +n=100000     # PASS
```
FPU corpus 300:24 as before: 0 mismatches. Dhrystone, xSysInfo, Savage, FMatrix: not one clock slower; CplxTest and TranTest: report them.
Size: at most 250 LUTs more for the core. Gate on the VM by the main session: WNS at least +0.2 ns with two pipes.

## If the gate fails

The parts are independent: FPCR and FPSR first, FMOVE to an integer second. FMOVEM is not part of this task.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
