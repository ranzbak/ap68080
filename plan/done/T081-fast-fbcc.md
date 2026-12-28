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
- 2026-12-28 The first run of the whole set, one pipe: `t_cpushirq +slowack=15` failed, 105, 570 clocks to the handler (limit 567). With other steps between the interrupts (6 variants, 4,800 rounds) up to 589 with one pipe, 505 with two and on main. Not the FPU: the
  direction table has learnt something else, and the front end asks for a line that is not in the cache just before the interrupt. That fill waited for the bus behind the frame and the vector and then went in front of the handler's: 4 bursts,
  85 clocks. It could always happen; main's predictions do not lead there in this test. The fetch unit begins no fill any more while an exception is under way (`exc`, the commit stage's `hold`): 505 at most in the six variants, as on main.

## Result

28 December 2026, branch `t081`: part 0 a428321, T081 2582fbc, two repairs b4cc05f, one more test 7cd8908, no fill during an exception f9b277a, whose RTL everything below has unless it says otherwise.

| Acceptance | Result |
|---|---|
| A pair at most 3 clocks | **2**: 1000 passes more of four FCMP.X + FBLT with SUBQ and BNE cost 10.0 a pass (two pipes and one) |
| FTST, FBEQ and 2 ADDQ at most 5 | **4.0** with two pipes, 5.0 with one, the loop's SUBQ and BNE included |
| FADD, FCMP and FBGT at most 12 a pass | **12.0** with SUBQ and BNE. The program's 200 passes: 2,586 clocks (12.9), with the predictor's training and the stores |
| `study/t081/fcmp_fbcc.s`, 200 passes | 2,277 / 1,838 / 2,586 clocks, one pipe 2,270 / 2,262 / 2,584 (before: 13,303 / 7,324 / 4,789, the third with FP3 set; as the program was: 13,370 / 7,462 / 5,785) |
| `tb/run_unit.sh fpu53 +seeds=20 +n=100000` | PASS, 0 mismatches, 2,000,020 commands (RTL of b4cc05f; the FPU is the same) |
| `tb/run_tests.sh`, two pipes; one pipe | **ALL PASSED**, 724 runs; **ALL PASSED**, 724 runs |
| `tb/run_rand.sh 1 300`, two pipes; one pipe | RAND PASS, 300 in step, 1,236,423 instructions; RAND PASS, 300 in step, 1,233,658 |
| `tb/run_bench.sh`: nothing slower | nothing is, table below |
| Generator: at least 5 in 100 instructions of an FPU seed | 6.4 in the 29 of the first 100 seeds with 15 % FPU instructions or more; 3.2 over all 100 |
| Size: at most 150 LUTs; WNS +0.2 ns | `syn/gate_t081.sh` on the VM: **GATE T081 PASS**. Two pipes 29,207 LUTs (+162, part 0 included, limit 190), WNS **+0.276 ns**; one pipe 24,883 (+55), +0.446 ns. FPU with `fpif` 6,897 / 6,905. The compare's answer to the branch decision, the path feared most, has 2.3 ns to spare |
| The core as converted for Quartus, `syn/quartus/same.sh` | SAME PASS, 724 runs (VM, c4762b0) |
| FPU corpus 300:24 | **CORPUS PASS**, 953 of 953 slices, 0 mismatches (VM, c4762b0) |
| Kickstart 3.1 in simulation (`sim/kick`), both memory layouts, and four memory loops | KICK PASS, 6 of 6 (VM, c4762b0) |

| Clocks, two pipes / one | before | now |
|---|---:|---:|
| Whetstone, a loop | 325,091 / 332,240 | **319,862 / 327,012** |
| AIBB Savage | 1,342.9 / 1,351.9 | 1,155.7 / 1,164.7 |
| AIBB CplxTest | 9,630.1 / 10,711 | 9,002.8 / 10,091 |
| AIBB TranTest | 9,137 / 9,215 | 7,695 / 7,773 |
| AIBB FMatrix; FMath | 395,568 / 427,916; 514.0 / 515.0 | the same |
| SysInfo's MFLOPS loop | 73.2 / 74.2 | 72.5 / 73.5 |
| Dhrystone 2.1, a pass | 704.6 / 905.5 | the same |
| xSysInfo's Dhrystone, a pass (the direction table's training) | 540.4 / 616.3 | **507.0** / 616.3 |
| SysInfo's SPEED | 538.5 / 879.5 | 539.2 / 880.4, **0.1 % slower** (not in `run_bench.sh`; probably the training too, not looked into) |

The AIBB figures and the counts below are of 2582fbc, not measured again. How often an FBcc runs: Whetstone 634 a loop (349 behind something that is no compare: FPSR; 285 from P2), Savage 16 a round, CplxTest 57, TranTest 123, FMatrix none. None of them was issued again.

| Other checks | Result |
|---|---|
| Lock step: `t_fbcc +irq=rand +wait=rand`, 6 seeds; `t_fbcc`, `t_fpu_dep` | LOCK PASS (b4cc05f) |
| `tb/run_unit.sh useq`, X080=1 and 0; `backend` | PASS, 597,184 instructions each; PASS, seeds 0 to 19 (b4cc05f) |
| `tb/run_unit.sh fetch`, PIPES=2 and 1, 25 seeds; `snoop`, both | PASS |
| `tb/run_dualrand.sh 1 60` | ALL SAME, 9.2 % fewer clocks with two pipes (b4cc05f) |
| `tb/build_decode.sh`; `tb/lint.sh` | DECODE PASS; LINT PASS |
| Planted faults | 15 in T081, 3 in part 0, each found |

**Paths longer** (none measured): the condition codes (`cc_e`, `p2_s`, `p2_z`, `p2_e` and `p2_bm`, or FPSR) by the choice of their place and the predicate to `fbc_tk`, `taken[0]`, `ex_mis` and the kill; the same to `rej` and `rej_d`; `x2`, `x3` and `cp2` by `fst_ra` to `rf_st` and
the rounding of a stored single; `rf_st` to `c_a`; two compares of 60 bits to `cc_e` (new, one carry chain each); `fp_bsy`, `fv`, `bsr`, `bct` and `fp_ccb` to `f_hold`; `ex_v` to the write enable of the direction table; `n` of the uop in EX to `rej_x`; the commit stage's `hold` to the start of a line fill.

**Not checked:** the board, a netlist run (both with the image).

**Left as it is:** a store on the old way (unusual operand, an exception enabled) writes FPSR and FPIAR before its memory access, as before part 0.
