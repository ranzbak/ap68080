# T063 Final verification and performance report (milestone M5)

## Goal

The complete corpus, the random runs, the netlist run and the board list on the configuration that ships.

## Needs

T062, T070, T034, T050, T051

## Reads

- `doc/VERIFICATION.md`

## Files to create or change

- `doc/BUDGET.md`, `README.md` (status)

## Tests to write first

- none

## Acceptance

On the VM: the full cputest corpus with `X080=0` and `X080=1`; `tb/run_rand.sh 1 10000`; `syn/netlist_regress.sh`. On the board: `doc/VERIFICATION.md` section 7 again. Result: a table of every suite with command, result and commit hash.

## If the gate fails

Anything failing is a task of its own; this file stays in progress until they are done.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
