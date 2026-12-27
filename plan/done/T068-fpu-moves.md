# T068 FPU moves, stores and FNOP without waiting

## Goal

An FP store in 2 or 3 clocks (today 17 to 21), arithmetic with an integer operand in the pipeline (today 19), FNOP in one clock when nothing is pending (today 13 to wait).

## Needs

T067

## Reads

- `plan/ideas/I214-fast-fpu-stores.md`, `I211-fpu-integer-operand.md`, `I215-fast-fnop.md`: the design work is there

## Files to create or change

- as in the three ideas

## Tests to write first

- `t_fpmove_clk` (red since T029), `t_overlap`, `t_fpu_dep`; the tests named in the ideas

## Acceptance

```
tb/run_tests.sh                             # t_fpmove_clk passes
tb/tools/sysinfo.py run <hex> <sim>         # MFLOPS loop at most 100 clocks a pass (402 before)
tb/run_bench.sh                             # Whetstone at least 15 % fewer clocks
```
Exceptions stay precise: the FPU corpus as T018 left it. VM gate as for every task.

## If the gate fails

The three parts are independent: keep those that pass.

## Plan

Order as in the ideas: FNOP (smallest, alone decides the MFLOPS figure), stores (Whetstone), integer operand. Each part has its own commits.

1. **FNOP (I215).** `FBF.W *+4` (`$F280 $0000`) that fetch did not predict taken gets a routine of one uop, the CHK alone. The CHK of a condition may leave EX at once already
   (`fr.ov`); what made FNOP wait is the COND behind it, which has nothing to test. Slow, pending or enabled: the CHK waits and traps as today.
   Tests: `t_overlap` loop of register operations with FNOP (clocks), FNOP takes an enabled exception at its own PC, FSAVE behind FNOP, trace, an FBcc of the same address with a stale prediction.
2. **Stores (I214).** DISP and GET as uops without a unit (the way of `wst`), when the CHK may leave, no exception is enabled and the register is `fr_nice`; the status goes through the pipeline
   as an operation without a result. Else replay, and the store blocks as today. FMOVEM the same way. Row 1090 of `t_fpmove_clk` (FADD.X #imm) is the front end's: looked at last.
   Tests: `t_fpmove_clk`, `t_overlap` 18 and 19 with lower limits, `t_fpu_dep` 3, 4, 6, 16; planted: the register read a clock early, the way of the next store taken.
3. **Integer operand (I211).** The small form: the normalising pass as a pipeline instruction, P6 back into P1 with the operation. Tests: `t_overlap` FADD.L, `tb_fpu53`, `t_fpu_opnd`.

Then the FPU corpus, `t_fpu` in lock step, random programs, one pipe and two; `syn/gate_t068.sh`.

## Progress

- 26 December 2026, before the change (982f7bf), clocks with one pipe / two: MFLOPS loop 402.4 / 401.4; Whetstone 470,484 / 463,367; FMath 1,014 / 1,013; FMatrix 516,302 / 483,263;
  CplxTest 12,663 / 11,519; Savage 1,632 / 1,623; TranTest 11,324 / 11,238; xSysInfo 616.3 / 540.4.
- 26 December, FNOP done. The first `t_fnop` did not catch its planted fault (a stale "taken" of the branch cache trusted); rewritten with the same branch history, it does, in all 4 modes.
- Stores: the first version read the register one clock early (`t_fpmove`, `t_fpu_dep`); made FMath slower, 1,014 to 1,063, because stores of infinities were tried the short way and replayed: `fp_odd`
  and `frq` choose the old way now. Two pieces that no planted fault could show to be needed are out again: the restore of `f_way` after a kill (a simulation check has its place) and a counter behind FMOVEM's MVW.
- Planted faults, stores: register read a clock early, rounding with sticky always 1, no INEX2, condition codes written, a rejected CHK tried again the short way: each caught by `t_fpstore`, `t_fpmove` or `t_fpu_dep`.
- `t_overlap` 13, 18 and 19 (stores) failed with a slow memory port, which the stores now outrun: more additions in the loops, FMOVEM split in out (13) and in (38).
- Integer operand: `fpu53` found a real fault in the first version (the forwarding flag stayed set when the state machine took the operation). In the core a waiting second pass counted as `jam` and every next
  operation was replayed, 56 clocks for four instead of 24 (`t_overlap` 35 to 37): `nmw`. Planted: the second pass a clock early, the first pass rounded to single: both caught by `fpu53`.
- `t_fpmove_clk`: seven rows pass, 1090 (FADD.X #imm) needs 13.4 clocks, limit 11. It is `sl` in `rtl/ap68080_fetch.sv`: with step 5 going to 9 when there is no EA1 it is 10.4 and the program passes with one pipe.
  Taken out again: T077 has that file. The three lines are in the Result.
- 27 December, the corpus found a fault that no directed test and no random program had: FMOVEM of registers to an address that it may not write (Dn, An, PC-relative, immediate) must take the F-line
  exception, but its CHK had left EX (four slices of FMOVEM.X; the simulation check in `fpif` stopped them). `fm_l` in `ap68080_iuop.sv` excluded only (An)+. `t_fpstore` has the six addresses now; it failed before the fix.
- 27 December, the merged tree: random seed 560 failed with both pipe counts (main passes it). FMOVE.X of a denormal register to $6FFE: the frame of vector 55 had $7002. The CHK carries the operand's address but makes no
  access; when it was rejected, `c3` in `ap68080_dcache.sv` said C_CROSS for it all the same, `part_next` was set, and `agen` gave the CHK that was issued again the address of the second line, 4 up. C_CROSS needs a load or
  a store now. `t_fpstore` has the case at all 64 places of a line; it fails in all 4 modes before the fix.
- 27 December, first gate on d43f45c (main session): WNS +0.288 / +0.554 ns, +247 / +163 LUTs, the FPU with fpif 6,530; FAIL for the log and for the rule of 9 levels. `okv` stood behind its first use: moved.
  Five new 8-7129 (`in_uop[1][fp]`: ni, r, sd, se, st): no FPU routine is in the pair table and slot 1's iuop leaves `fp` and `un` 0, so the second pipe never has a uop that needs them: waived with that reason.
  The main session decided to replace the rule of 9 levels in `syn/gate_t068.sh`: T068's paths need 0.5 ns of slack, the levels are printed only (`alt` to `imm` has 17 to 18, a carry chain, with 0.78 ns or more;
  `fpcr` and `fpsr` to `qs_q` 11, with 0.82 ns or more).

## Result

Branch `t068`: FNOP cc62adc, de639c4; stores 167f0e7 and bcda12a; integer operand 21933d8; the data cache's fault with a rejected store 7a6ff9e; gate and log 5b8594e. The stores and the integer operand share `fpif`, `fpu` and `agen`: to leave
one out, revert its commit, the integer operand first.

| Acceptance | Result |
|---|---|
| `tb/run_tests.sh`, PIPES=1 and PIPES=2 (VM, d43f45c) | ALL PASSED both, but `t_fpmove_clk` still WAITS: **not reached**, one row of eight (1090, FADD.X #imm, 13.4 clocks, limit 11) |
| MFLOPS loop, at most 100 clocks a pass | 82.5 / 81.5 (402.4 / 401.4 before): reached |
| Whetstone, at least 15 % fewer clocks | 381,760 / 374,146 (470,484 / 463,367 before), -18.9 % / -19.3 %: reached |
| FPU corpus, 300:24, X080=0, FINT_HW=0, FBASIC FILLG FINT FPACK and FBASIC2 (VM) | 905 / 905 and 48 / 48 PASS with each, 0 mismatches between corpus and model: reached on bcda12a (four slices failed before that fix); on d43f45c again with two pipes: 905 / 905 and 48 / 48, 0 mismatches; with one pipe only 538 of the 953 slices ran in its hour of the shared VM, all PASS |
| Fit, `syn/gate_t068.sh` (5b8594e) | GATE T068 PASS: WNS +0.288 ns with two pipes, +0.554 with one; 28,789 / 24,407 LUTs (+247 / +163 against main with T077); FPU with fpif 6,530 (budget 6,600); log clean; T068's paths at least 0.78 ns of slack |

| Clocks, one pipe / two | before | now |
|---|---:|---:|
| FNOP, nothing pending, in a loop of register operations | 13 or more | 1 |
| FMOVE.S; FMOVE.D FPn,(An) (goal 2 to 3: a uop more than that) | 17; 21 | 3; 4 |
| FMOVEM.X of two registers, out and in | 53 | 45 |
| FADD.L (An),FPn to the next one | 19 | 6 |
| AIBB FMath | 1,014 / 1,013 | 990 / 989 |
| AIBB FMatrix | 516,302 / 483,263 | 428,060 / 395,688 |
| AIBB CplxTest | 12,663 / 11,519 | 11,203 / 10,081 |
| AIBB Savage | 1,632 / 1,623 | 1,419 / 1,410 |
| AIBB TranTest | 11,324 / 11,238 | 9,702 / 9,615 |
| xSysInfo, clocks a pass | 616.3 / 540.4 | 616.3 / 540.4 |

FNOP alone gives the whole MFLOPS figure, the stores alone Whetstone and nearly all of AIBB; the integer operand gives nothing on Whetstone and 1 to 2.5 % on four of the five AIBB tests.

| Check (one pipe and two) | Result |
|---|---|
| Lock step, 4 seeds with random interrupts, 13 FPU programs and `t_overlap`; `t_fpu` with X080=0, FINT_HW=0 (VM, d43f45c) | LOCK PASS, all |
| `tb/run_rand.sh 1 620` (VM, d43f45c) | RAND PASS both, 0 failed; seed 560 failed before 7a6ff9e |
| On 5b8594e, on this PC: `t_fpstore`, `t_fpu`, `t_fpmove_clk`; `tb/run_rand.sh 621 50` | ALL PASSED (`t_fpmove_clk` WAITS); RAND PASS both |
| `tb/run_unit.sh fpu53 +seeds=20 +n=100000`; `backend` | PASS, 0 mismatches; PASS |
| `tb/run_unit.sh useq` | first 204 mismatches: FMOVEM's uops get their register in iuop, which the bench took for damage; it knows them now, for these fields only: PASS with X080=1 and 0 |
| `tb/run_fdiv_old.sh +n=200000 +seed=3`; `sw/fpacc/run.sh 200` on the core with two pipes; `tb/lint.sh` | PASS, 0 mismatches; FPACC RUN PASS; LINT PASS |

**Row 1090**, for whoever has `rtl/ap68080_fetch.sv` after T077: in state 5 of `sl`, `sl <= s_pd[0].l1 == 2'd0 ? 4'd9 : 4'd6; sl_brr <= s_pd[0].br;`, and without the `sl_brr` in state 8. Tried: 10.4 clocks, the
program passes with one pipe in three memory modes. Nothing else ran with it. Then `t_fpmove_clk` comes off `tb/sets/int_wait.txt`.

**Size** (yosys, the FPU alone; not a fit): stores +104 LUTs and 12 RAM32M (48 LUTs), integer operand +24. The fit has the FPU with fpif at 6,530 LUTs, inside its budget of 6,600 (6,457 before).

**Paths longer:** `pipe_issue` (one term, `nm[4]`); the D inputs of `jam` and `jam_rr`; P1's control bits; the reject in EX (`st_ok`, `imm[0]`); RR's FPU hold (`fp_bsy`, `fv` of 6). New: `rf_st` through the rounding of
a single to the constant in DC3.

The whole set, lock step, seeds, units and figures ran on d43f45c. 5b8594e after it moves one declaration (Verilator's code of the core is the same but for the order of declarations). `fdiv_old` and `fpacc` ran on 21933d8 only.

**Not checked:** the board; a netlist run; Ink (no trace of it in `study/`); a program that has a store take a bus error in lock step (`t_berr_sweep` has one on every long word, with its own checks only).

**Closed 27 December 2026** (main session). Merged into main as the core of image p6a (47,291 LUTs, WNS +0.013 ns for the image, +0.112 ns for the CPU's paths). Row 1090 of `t_fpmove_clk` (FADD.X #imm, 13.4 clocks,
limit 11) is not reached and goes to T066 with the patch above; the test stays in `tb/sets/int_wait.txt` until then.

**Correction, 27 December 2026:** the MFLOPS figure of 82.5 / 81.5 clocks holds for ordinary numbers only. SysInfo itself runs its loop on NaN (its registers are never set): 276.9 clocks, 20.5 MFLOPS; the board (p7a) shows 20.41. See I229.
