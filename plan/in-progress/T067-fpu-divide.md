# T067 Faster FDIV and FSQRT

## Goal

FDIV and FSQRT in about 20 clocks, correctly rounded (today 67 and 66; the 68080 10 and 22). First goal: no test slower than on today's core.

## Needs

T042

## Reads

- `plan/ideas/I210-fast-fdiv-fsqrt.md` (what was considered); `doc/ARCHITECTURE.md` section 9
- `study/README.md` E15: AIBB's FMath is slower on this core than on the AP68040 at half the clock, 1,314 clocks a round against 552

## Files to create or change

- `rtl/ap68080_fpu.sv` and the FPU's divide unit

## Tests to write first

- The FPU corpus of T018 (905 and 48 tests, 0 mismatches) and random operands against the host, all rounding modes, denormals
- Planted: one missing correction step in the last bit

## Acceptance

```
tb/tools/aibb.py run <dir> <sim> FMath      # at most 1,100 clocks a round: today's core's time; target 750
```
The corpus as T018 left it. VM gate: margin not below +1.0 ns, at most 800 LUTs more, DSP blocks free to use.

## If the gate fails

Two bits a clock (about 40 clocks) if its path fits in 8.815 ns; if not, tell Paul that FDIV-heavy code stays slower than today's core.

## Plan

(Not written first, as the rules ask: put down here on 26 December after the unit, its proof and its bench were built and committed, 63a6e36. So it describes what was done; it is not a plan that the result can be held against.)

**Method.** A digit recurrence with an exact remainder: three digits of 18 bits, each an estimate from the remainder and a table, then taken out exactly. The other ways were weighed only roughly (E): two bits a clock is
about 40 clocks; Newton steps on the FPU's multiplier need its pipeline and one more long product for the last bit. Here the remainder is the last bit's proof and the sticky bit at once.

- Unit `rtl/ap68080_fdiv.sv` in the FPU, in place of the one-bit divider. The state machine, classes, exponents, exceptions, S_INJ and everything behind it stay: the unit only delivers 55 bits and "inexact".
- Steps: E estimate, M products, S remainder; a root has A (2 q + d) between E and M. 9 and 12 clocks.
- Table 1024 x 36, one RAMB36: 23 bits of value, 13 of slope; read while the state machine classifies, so it costs no clock.
- Tests: `tools/fdiv.py` (proof, integer model against exact arithmetic), `tb/run_fdiv_old.sh` (new and old FPU side by side), `fpu53`, the corpus, lock step.

**Proof that the last digit is right.** Notation as in `tools/fdiv.py`; u = 2^-18j is the place of digit j, a and b in [1,2) the mantissas, x in [1,4) the radicand, f = 1/a or 1/(2 sqrt x).

1. The remainder is exact. Divide: R = (b - a Q)/u, next R = 2^18 R - d a. Root: R = (x - Q^2)/u, next R = 2^18 R - d (2 Q + d u). All are integers with 54 places, held in 58 bits; `bound` asserts |R| <= 8 in front of
   each digit, the integer model that every remainder and digit fits. So behind the third digit R < 0 if and only if Q is above the true value, and R = 0 if and only if it is that value.
2. Let rho = (true value - Q)/u behind a digit: its error in its own last place. Wanted are the 55 bits floor(true value). If -1 <= rho < 1 for the last digit, they are Q if R >= 0, else Q - 1. That is the correction
   `p2_bo`. With R /= 0 as the sticky bit P5 then rounds as from the infinite result, in every mode, to 53 or 24 bits or at a denormal's place.
3. The estimate is d = floor((floor(RT rh 2^21 + C) + floor(RT rl 2^21)) / 8), with RT the remainder cut to 21 places, r = rh + rl the table's interpolated value in 17 + 7 bits, C = 637010 / 2^20.
   Each floor loses [0, 1), RT loses [0, 2^-21). Together: 2^18 R f - d lies in -C/8 + [0, 1 + 1/8 + r/8) - 2^18 R (r - f).
4. For a divide the next rho is 2^18 rho - d, and 2^18 rho = 2^18 R f: 3. is the next error. For a root R = rho (2 sqrt x - rho u), so 2^18 rho = 2^18 R f + 2^18 rho^2 u f: one more term, at most 0.363 for the second digit and
   2.5e-6 for the third (the first digit is formed from 2 x f, twice the root, without it). |R| is at most |rho| a, or |rho| (2 sqrt x + |rho| u).
5. r - f: f is convex and r a line, so over an entry's cell the difference is smallest at an end and largest where the slopes agree; both are computed with 50 digits, plus what the mantissa's bits below dx and the cut of r to
   24 places add. For all 1,024 entries as they are in the ROM: -5.75e-7 to +5.41e-7.
6. Largest |rho| over all entries behind digits 1, 2, 3: **divide 0.943, 0.785, 0.761; root 1.014, 1.215, 0.956**. The last is below 1 for every entry, which is the claim; `tools/fdiv.py` stops if it is not. With one place less in
   the halves of the estimate (G = 2) the root's is 1.054 and the proof fails; with one more (G = 4) 0.724 and 0.906. The root's margin is small (0.044): whoever changes a width there must run the script.

The proof is a computation in 50-digit decimals, not interval arithmetic with directed rounding; the smallest margin, 0.044, is far above what that can lose.

## Progress

(dated lines, only added to)

2026-12-26, 07:13 to 07:50, from 31f9f2e, written down at 07:50:
- Unit, table, proof, pair bench. Two faults of mine on the way: a negative constant extended with zeros; an assertion too sharp by its end point.
- **The task's premise is wrong.** With the divide alone FMath stayed at 1,314. Counted in a copy of the RTL: AIBB's FMath divides by its loop counter, which starts at 0; from then on nearly all of its 84 FPU operations a
  round have an infinity or a NaN as operand. Each takes the state machine, 14 clocks from one to the next. `study/README.md` E15 corrected.
- So the way behind the state machine got shorter: `soon` lets RR issue 5 clocks before it is done (EX still checks and replays), and `fp_odd` keeps the next one back after a replay for that reason. This helps every FDIV by 5 clocks, too.
- Two other rules for `fp_odd` (the last operation, the last two went to the state machine) made FMatrix slower (531,600 and 530,728 against 516,184 with none) and are gone. `fp_odd` holds back only operations that write a register:
  otherwise a chain of `FMOVE.S FPn,(An)` behind a NaN went from 19 to 26 clocks (found by `t_overlap`'s new loop (33) in front of loop 18).

2026-12-26, midday:
- Merged main with T065 (cc0960d). Both tasks had added loops 25 and 26 to `t_overlap`; this task's are 32 and 33 now.
- **First gate (main session, cc0960d): FAIL, timing.** PIPES=2 at 8.815 ns WNS -0.747; one pipe reaches 9.58 ns alone, 9.61 in the full device; main before the merge 7.18. Cost in it: +46 LUTs, +27 FF, +1 block RAM, +7 DSP. Cause:
  y2's product was 21 x 24 bits; a DSP block takes 25 x 18, so Vivado chained two with an adder in LUTs. Only the simulator and yosys had seen the unit; yosys' 7 DSP blocks for 6 products would have shown it, and I did not look.
- Fix: y2 has 17 bits of the multiplicand, and its 6 upper bits times the digit, of which 7 bits count, have a register of their own (y3). Same clocks, same results: the unit before and now with the same inputs, 100,000,006 clocks
  (3,638,652 operations as the state machine drives them, between them random control lines and operands): every output and the whole remainder equal at every clock; with one bit less in y3 they differ at clock 13. So
  the corpus and the seeds from before stay valid. yosys: 6 DSP blocks.
- After the fix: `tools/fdiv.py check` PASS; `tb/run_fdiv_old.sh +n=3000000 +seed=11` 0 mismatches; `fpu53 +n=400000` PASS; lint PASS. Planted again, all FAIL: one bit less in y3, no y3, the digit without its last bit, no
  correction of the last bit, no sticky bit.
- `syn/gate_t067.sh` fits the FPU alone first (7.815 ns, minutes) and stops there if it is too slow.

## Result

**Gate** (main session, 26 December, cdab174): `syn/gate_t067.sh` GATE T067 PASS, log clean, no path of T067 among the ten worst.

| Fit | Result |
|---|---|
| fpu_128, the FPU in its shell at 7.815 ns | WNS +0.461 ns |
| skel_137, the core with one pipe | reaches 7.18 ns; main with T065 but without T067 7.18 |
| full_128, one pipe in a full device | reaches 7.65 ns, 1.17 ns left at 8.815 (wanted 1.0) |
| skel2_113, two pipes at 8.815 ns | WNS +0.467 ns, 28,372 LUTs |
| Cost, one pipe | +77 LUTs (at most 800), +63 FF, +1 block RAM (at most 2), +6 DSP |
| `syn/check_util.py` on skel2_113 | UTIL OK; the FPU with `fpif` has 6,457 of 6,600 LUTs |

The gate before it, on cc0960d, had failed at -0.747 ns (Progress).

Commits 63a6e36 (unit, table, bench, the way behind the state machine), 2983bfd and the ones after it (tests, gate, documents).

**Clocks** (unit bench, start to end, new (old)): FDIV, FSDIV, FDDIV, FSGLDIV 21 (67); FSQRT, FSSQRT, FDSQRT 24 (66); overflow one more, underflow 8 more, both as before; integer operand 28 and 31 (74, 73); a divisor that is a power
of two 12 (12); infinities, NaNs, zeros 7 (7). In the core the next FPU instruction comes 5 clocks sooner on top. FTAN 184 (234), FSIN and FCOS 152 (157), FSINCOS 179 (184).

| Clocks a round | one pipe, before | now | two pipes, before | now |
|---|---:|---:|---:|---:|
| **AIBB FMath** (at most 1,100: reached; target 750: **missed**) | 1,314 | 1,014 | 1,313 | 1,013 |
| AIBB FMatrix | 531,230 | 516,301 | 500,474 | 484,883 |
| AIBB CplxTest | 13,290 | 12,663 | 13,185 | 12,557 |
| AIBB Savage | 2,057 | 1,632 | 2,048 | 1,623 |
| AIBB TranTest | 13,731 | 11,324 | 13,645 | 11,238 |
| Whetstone, clocks a loop | 522,166 | 470,484 | 518,746 | 467,064 |
| Whetstone, MWIPS at 113.44 MHz | 21.72 | 24.11 | 21.87 | 24.29 |
| Dhrystone, clocks | 944.5 | 944.5 | 785.6 | 785.6 |

FMath is now 1.09 times as fast as on the AP68040 (552 clocks at 56.72 MHz). What is left of it is the state machine's time for infinities and NaNs (ideas I210).

| Check | Result |
|---|---|
| `tools/fdiv.py check`; `tools/fdiv.py model 60000` | FDIV PASS (bounds above); MODEL PASS |
| `tb/run_fdiv_old.sh +n=3000000 +seed=7` (VM) | PASS: 0 mismatches; 2,614,196 inexact, 222,543 trapped, 158,093 underflows, 155,170 overflows |
| `tb/run_unit.sh fpu53 +n=400000` (VM) | PASS, 0 mismatches |
| `sw/fpacc/run.sh 400` with `SIM=`, one and two pipes (this PC: the VM has no mpmath) | FPACC RUN PASS both; the core gives the model's results bit for bit; FTAN at most 1.5 units, next to k pi/2 as before |
| `tb/lint.sh`; `syn/test/check_util_test.py` | LINT PASS; PASS |
| yosys, the FPU alone (E for the cost) | LUTs 5,885 to 5,876, FF +86, DSP 9 to 16 (15 after the timing fix), RAMB36 3 to 4 |
| `tb/build_fpu_pipe.sh`; `tb/run_unit.sh backend` with PIPES=1 and 2 | PASS; PASS, PASS |
| `tb/run_fdiv_old.sh`, seeds 101, 102, 103, 3,000,000 each (VM) | PASS, 0 mismatches each |
| FPU corpus, `tb/vm_corpus.sh` with 300:24, X080=0, FINT_HW=0, FBASIC FILLG FINT FPACK and FBASIC2, PIPES=1 and PIPES=2 (VM) | 905 / 905 and 48 / 48 PASS with each, 0 mismatches between corpus and model |
| `tb/run_tests.sh`, all programs in all modes, PIPES=1 and PIPES=2 (VM and this PC) | 672 PASS with each; `t_fpmove_clk` WAITS (T068) in 4 runs, as before |
| `tb/run_rand.sh 1 1000` with PIPES=2 (VM, in blocks of 50) | 1,000 seeds in step, 0 failed, 4,223,677 instructions |
| the same after the timing fix: `t_overlap`, `t_fp*`, `t_ft*`, `t_irq_fpu`, PIPES=1 and 2 (this PC) | 76 PASS with each |
| **Merged state** (T065, timing fix; the RTL of the gate, cdab174): `tb/run_tests.sh`, all programs in all modes, PIPES=1 and PIPES=2 (VM) | 676 PASS with each; `t_fpmove_clk` WAITS (T068) in 4 runs |
| the same, `tb/run_rand.sh 1 200` with PIPES=2 (VM) | 200 seeds in step, 0 failed, 841,535 instructions |

The corpus and the 1,000 seeds ran on the branch before T065 was merged and before the timing fix, which changes no output at any clock (Progress).

**Planted faults** (each in a copy). `tb/run_fdiv_old.sh`'s bench, 300,000 operations, stops with FAIL for: no correction of the last bit (`p2_bo` 0); no sticky bit from the remainder; one table entry with another leading digit;
the estimate's constant 0; the digit without its last bit. `rej` without `jam` in `ap68080_units.sv` (an operation leaves EX while the state machine is busy): `t_fpu_dep`, `t_fpu_opnd` and `t_overlap` FAIL. A first plant there, `fp_jam` in
place of `jam`, passed everything: by the time the uop is in EX the two differ in no case found; it may be no fault at all. It showed that `t_fpu_opnd` did not cover a denormal result and an early reader; it does now, and only
with that part does it find the fault.

**Not checked:** the board; a netlist run (`syn/netlist_regress.sh`) with the new unit; Quartus (only `syn/quartus/check.py`'s list has the table). The corpus was not repeated on the merged state.
