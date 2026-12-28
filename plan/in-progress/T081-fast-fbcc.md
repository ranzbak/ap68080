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

### 0. The status of T068's stores (own commit)

FMOVE.S, .D and .X send their status through the pipeline with the CHK, because an operation in front may still be on its way to FPSR; the END is 2 to 4 clocks behind. The status stays in the pipeline and does not
get later, so nothing waits longer, but P6 writes FPSR only if the END has been there (a count `st_n`: up to two stores are on their way) and leaves the status in `i_st` for the END if not, as an integer's does. A
store that failed has no END: what it leaves in `i_st` goes with the next request that the FPU takes. FPIAR comes with the END. Tests: `t_berr_two` 309 to 314, .S, .D and .X with FPSR's exception byte set before, and a store behind each.

### 1. The clocks

Clock 0 = the compare leaves RR. EX 5, request registers 7, P1 8, P2 9. So a comparison in P1 is a register in clock 9, a branch that uses it in EX leaves RR in 4, and the pair takes **5**, not 3. That is the way for a compare whose
operands are just made (`late`): it costs nothing but the choice, for P2 has the answer already (`p2_s`, `p2_z`). For 3 the operands have to be read earlier (`early`): T068's third copy of the registers has a read port in
DC2 which no compare uses. FPn is read there in clock 3, FPm in clock 4 (no uop directly behind a compare reads that port), one carry chain compares in 5 and 6 (greater; greater or equal: with the carry in turned), the
answer is a register in 7, and the branch leaves RR in 2. This way only if both registers are in the register file (what a store asks for: `fp_bsy`, `fv`).

### 2. The branch

- FBcc is one uop (COND, `const` bit 3: alone, as FPCR's). RR knows what the last uop was that sets FPCC (`bs`) and holds the branch for it: `early` 1 clock, `late` 3, `late` of an integer operand 8, anything else until
  FPSR has it (`fs`, then a flag of the FPU, `ccb`: nothing left that writes FPCC later than in 5 clocks). A kill makes it "anything else": so an answer of a compare that was thrown away is never looked at.
- In EX the predicate is worked out from the early answer, P2 (or a copy of it), or FPSR, and goes into the branch decision of slot 0; prediction, redirect and branch cache as for Bcc.
- Issued again: `jam` (the compare or operation did not go into the pipeline), with the FPSR way then; a signalling predicate with NAN: the old way (`rej_d`, `frq`), which sets BSUN or traps.
- The old way, for `fp_slow` too: the uop blocks in EX, waits for all, does what the CHK did (a pending exception) and what the COND did.
- FScc, FDBcc, FTRAPcc, FNOP: unchanged.

### 3. Tests

`t_fbcc` as listed, results from a table worked out in the program with FScc (which does not change) and FPSR; loops in `t_overlap`; random generator; `useq` knows the new uop. Simulation checks in the RTL: the late answer is there when it is used.

## Progress

(dated lines, only added to)

- 2026-12-28 Part 0 done. Before: `t_berr_two` 309 fails for .S, .D and .X (each alone, main's RTL). After: `t_berr_two`, `t_fpstore`, `t_fpint`, `t_fpcr`, `t_fpu`, `t_fpu_dep`, `t_fpexc`, `t_fpiar_cc`, `t_fpmove`, `t_overlap`, `t_berr_sweep`
  ALL PASSED (four modes; one pipe: `t_berr_two`, `t_fpstore`, `t_fpint`, `t_overlap`), `run_lock.sh t_berr_two` LOCK PASS. Clocks as before: Whetstone 325,092, Dhrystone 704.6, Savage 1342.9, FMatrix 395,568, FMath 514.0.
  Planted: `st_n` not looked at (found by `t_berr_two` 309 and `t_fpstore`), the status of a failed store not thrown away (309), FPIAR written with the CHK (306). Left as it is: a store on the old way (unusual operand, an
  exception enabled) writes FPSR and FPIAR before its memory access.
- 2026-12-28 T081 built; `doc/ARCHITECTURE.md` section 9, "FBcc as a branch". Other than planned: `early` is one comparison in one clock ({exponent, mantissa} greater, and equal), its answer a register in the clock behind the
  compare's EX, so the branch may be directly behind the compare and a pair takes 2 clocks, not 3. The registers are read in DC2 and DC3 by `rf_st`. The gate decides whether the carry chain fits; if not, one clock more.
- Limitation of the fetch unit found by `t_overlap` 24: the direction table did not learn from a branch resolved within two clocks behind another one. A loop's DBRA right behind an FBcc stayed wrong for ever (19 clocks a round, not 4). Now only the
  clock directly behind is lost, and there a wrong prediction wins. xSysInfo's Dhrystone with two pipes: 540.4 to 507.0 clocks.
- The study program never set FP3 (a NaN after reset), so its third loop measured FBGT with BSUN: it sets it now. `t_overlap` has the three loops with their limits (24, 54 to 58).
- Planted faults, 13 (15 with the two below), each in a copy: a counter one clock short (`t_overlap`; without the check for it also `t_fbcc`), the way kept over a kill, an older operation's codes, BSUN not signalled, operands swapped for negative numbers, zeros of
  different sign, an unusual operand's answer used, FPSR read too early, a register read too early, a compare that waits not seen, the port of the second of two compares, a pending exception not taken. The last two passed at first; the test has a case for each now.
- 2026-12-28 `run_rand.sh 1 120` found two faults of T081 that the directed tests did not have (seeds 95 and 113). (1) An FCMP that the state machine does (a number that is large, but no NaN) and an FBcc a few clocks behind it: the branch waited
  until the state machine was done and then took what the last compare *in P2* had left. `cc_sm` in fpif says so now, the branch is issued again and reads FPSR. (2) An FBcc that waited in EX (exception enabled, FPU not used yet) and is taken has
  `cond` 0 in its last clock, as a store's CHK; with an odd condition and an FP0 that may trap EX rejected it for ever. The test for a store asks for `n` = 0 now. `t_fbcc` has both (each found when planted): an older compare with
  another answer in front of everything, operands of 2^257, a denormal in FP0.

## Result

(test command, result, commit hash)
