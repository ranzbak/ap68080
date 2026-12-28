# T081 FCMP and FBcc in 2 to 3 clocks

## Goal

A float compare or test and the branch behind it in 2 to 3 clocks instead of 16.7. Compilers make this pair for every float decision: ray tracers, clipping, culling, Mandelbrot, minimum and maximum. Paul, 28 December 2026.

## Needs

T079, T080 (same files: `fpif`, `fpu`, `iuop`). Start from main with both merged.

## Reads

- `doc/ARCHITECTURE.md` section 9: "Beside other instructions" (`fv`, `fl`, `fc`, `fp_odd`, replay), "FNOP is one uop", "Everything else blocks in EX"
- `plan/done/T068-fpu-moves.md`: the choice of a way in RR and the replay back to the old one are the pattern to follow
- `study/t081/fcmp_fbcc.s`: the measurement (clocks between its writes to $F108)

## Where the clocks go

Two pipes, main at 22d4327, 200 passes a loop: four FCMP.X + FBLT.W 13,370 clocks (16.7 a pair); two FTST.X + FBEQ.W + 2 ADDQ 7,462 (18.7 a group); FADD.X + FCMP.X + FBGT.W 5,785 (29 a pass).
FBcc is two uops, CHK and COND. The COND blocks in EX until the queue, the state machine and P1 to P6 are empty (`fbusy`, `f_pbusy`), then takes its fixed clocks in `fpif`. FPCC comes from P6 only.

## Design to start from

1. **The compare's answer early.** FCMP and FTST of ordinary operands need no rounding: N, Z, I and NAN follow from sign, class and one comparison of {exponent, mantissa} as an integer. One comparator behind P1's
   forwarding, its result in a register. FPSR itself is still written in P6, in the order of the program: the early copy is for branches only.
2. **RR knows when the condition codes are ready.** One counter as `fv`: short behind FCMP and FTST, the full length behind any other operation (each sets FPCC). FBcc waits there, not in EX.
3. **FBcc as an ordinary branch.** One uop that gets its decision in EX from the early copy, or from FPSR when nothing is on its way; prediction and redirect as Bcc has them.
4. **All else goes the old way**, chosen in RR or by the replay: an exception enabled or pending, a frame waiting, the state machine busy or about to be (`fp_odd`, denormal), and a signalling predicate with NAN set
   (BSUN and AIOP in FPSR). FScc, FDBcc and FTRAPcc stay as they are.

A kill must take the early copy back too: a compare that is replayed or thrown away may not leave its answer behind for the next FBcc.

## Files to create or change

- `rtl/ap68080_fpu.sv`, `rtl/ap68040_fpif.sv`, `rtl/ap68080_iuop.sv`, `rtl/ap68080_exec.sv`, `tools/ucode.py`; `doc/ARCHITECTURE.md` section 9 (text and clock table)

## Tests to write first

- `t_fbcc`: all 32 predicates against less, equal, greater, unordered, both zeros, both infinities; behind FCMP and FTST, taken and not, predicted right and wrong; FPSR read afterwards (BSUN, AIOP, FPCC)
- the same behind FADD, FMUL, FMOVE, FDIV, FMOVE.L to FPSR, FRESTORE; two compares in a row (the branch sees the second); compare, FADD, branch (it sees the FADD)
- a compare whose operand is denormal, or whose memory operand takes a bus error; an interrupt between the compare and the branch; BSUN enabled; trace
- clocks of the three loops in `t_overlap`

Planted faults, each to be caught: the counter one clock short, the early copy kept over a kill, FPCC of the older operation used, BSUN not set, the two operands of the comparator swapped for negative numbers.

## Acceptance

```
tb/run_tests.sh ; tb/run_rand.sh 1 300       # ALL PASSED, RAND PASS, with two pipes and with one
tb/run_unit.sh fpu53 +seeds=20 +n=100000     # PASS
tb/run_bench.sh                              # nothing slower
```
- `study/t081/fcmp_fbcc.s`, two pipes: a pair at most 3 clocks; FTST, FBEQ and 2 ADDQ at most 5; FADD, FCMP and FBGT at most 12 a pass (the FCMP waits 5 clocks for the FADD, so 2 cannot be reached there).
- The random generator makes FCMP or FTST with FBcc often enough: at least 5 in 100 instructions of an FPU seed.
- FPU corpus 300:24 as before: 0 mismatches.
- Report Whetstone, Savage, FMatrix, CplxTest, TranTest and how often each runs an FBcc.
- Size: at most 150 LUTs more for the core. Gate on the VM by the main session: WNS at least +0.2 ns with two pipes.

## If the gate fails

First move the comparator one stage back (a pair costs one clock more). If the decision in EX is the path, FBcc waits one clock more in RR and gets a registered decision.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
