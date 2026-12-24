# T026 The 64-bit FPU arithmetic on the full clock

## Goal

`rtl/ap68080_fpu.sv`: the arithmetic of `doc/ARCHITECTURE.md` section 9 (53-bit mantissa, 15-bit exponent) with the ports of `rtl/fpu/ap040_fpu.v`, meeting 8.815 ns. It comes before T012 because the clock decision needs the real FPU in the skeleton.

## Needs

T002

## Reads

- `doc/ARCHITECTURE.md` section 9
- `doc/VERIFICATION.md` section 2a
- `doc/BUDGET.md` section 4
- `study/README.md` E8, E12
- imported `rtl/fpu/ap040_fpu.v`, `tb/tb_fpu_pipe.sv`

## Files to create or change

- `rtl/ap68080_fpu.sv`: start from a copy of `ap040_fpu.v` (operand classes, NaN rules, status, frames stay); narrow the mantissa paths; one divide/root step per clock instead of two; cut the add, multiply, normalise and round stages until they meet the clock. `rtl/fpu/ap040_fpu.v` stays unchanged as a reference.
- `tb/unit/tb_fpu53.cpp` (Verilator): the new unit beside the old one, and the host references

## Tests to write first

- `tb_fpu53`: FADD, FSUB, FMUL, FDIV, FSQRT, FCMP, FMOVE from every source format, all four rounding modes, all three FPCR precisions, random operands weighted to the edges (equal exponents, one apart, ties, carries out of rounding, denormal, infinity, NaN). Compared with the three references of `doc/VERIFICATION.md` section 2a; the first disagreement prints operands and all results.
- Independent and dependent instructions back to back, so that forwarding inside the pipeline is exercised
- FMOVEM.X out and in: the register is bit for bit the same, for every operand class
- Planted faults the test must catch: the sticky bit forced to 0; rounding at bit 52 instead of 53; a forwarded operand taken one instruction too old

## Acceptance

```
tb/run_unit.sh fpu53 +seeds=8 +n=1000000      # PASS, split over 2 jobs; counts per reference printed, none is 0
tb/build_fpu_pipe.sh                          # PASS: the imported FPU is unchanged
tb/lint.sh
```
On the VM:
```
syn/ooc.sh fpu53 ap68080_fpu 8.815            # WNS >= +1.5 ns; LUTs <= 8,000
```
Result lists the clocks of each instruction. FADD, FSUB, FCMP, FMUL: at most 6, and one accepted per clock when independent.

## If the gate fails

Add a pipeline stage to the failing path first (7 clocks for FADD is acceptable; record it). If the clock is still missed after three sessions: `FPU_DIV=2` with the two-clock constraint, and Paul is told what it costs (`study/README.md` E12). Do not reduce the precision of FDIV or FSQRT to save time: they are not on the critical path when they do one step per clock.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
