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
  otherwise a chain of `FMOVE.S FPn,(An)` behind a NaN went from 19 to 26 clocks (found by `t_overlap`'s new loop 26 in front of loop 18).

## Result

(test command, result, commit hash)
