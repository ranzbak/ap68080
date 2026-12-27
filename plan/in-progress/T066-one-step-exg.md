# T066 Instructions the 68080 does in one step

## Goal

EXG in one micro-operation instead of three, and a list of every other instruction that takes more steps here than on the 68080, each with its decision.

## Needs

T042

## Reads

- `tools/ucode.py` (`EXG_DD`, `EXG_AA`, `EXG_DA`); `doc/ARCHITECTURE.md` sections 3 and 4
- ApolloKnowledgeBase `core/cpu-68080/prm/instruction-timing.md`, `decoder/`
- `study/README.md` E15: 40 EXG in a pass of SysInfo's loop

- `plan/done/T068-fpu-moves.md`, "Row 1090": the change in `rtl/ap68080_fetch.sv` that FADD.X #imm waits for (its own commit)

## Files to create or change

- `tools/ucode.py`, `rtl/ap68080_exec.sv`, `rtl/ap68080_issue.sv` (the second result can use the write port of the address update)

## Tests to write first

- EXG of every register pair, the same register twice, A7 with both stack pointers, each result used by the next instruction as data and as address; a bus error and an interrupt on both sides

## Acceptance

```
tb/run_tests.sh ; tb/run_rand.sh 1 200
tb/tools/sysinfo.py run <hex> <sim>         # at most 940 clocks a pass with one pipe (1,011 before)
```
`t_fpmove_clk` passes and leaves `tb/sets/int_wait.txt` (row 1090).
VM gate (27 December 2026, main after T068: 28,789 LUTs / +0.288 ns with two pipes, 24,407 / +0.554 with one; the image has 93 % of its slices in use and +0.013 ns): slack of the core alone not below +0.2 ns with
either pipe count, at most 150 LUTs more. (The 1,011 clocks are from before T061; measure both pipe counts first and write them here.)

## If the gate fails

EXG in two steps.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
