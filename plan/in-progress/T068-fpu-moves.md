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

## Result

(test command, result, commit hash)
