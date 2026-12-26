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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
