# T035 Random programs, differentials, coverage

## Goal

Random programs in lock-step with the model find what directed tests cannot; coverage shows what was never exercised.

## Needs

T019, T033

## Reads

- `doc/VERIFICATION.md` sections 3, 5
- `tools/dualrand/gen.py`
- `study/README.md` (instruction mix of the traces)

## Files to create or change

- `tools/rand/gen.py`, `tb/run_rand.sh [first seed] [count]`, `tb/cov_points.txt`, `tb/cov_check.py`

## Tests to write first

- Before the first real run: `tb/run_rand.sh 1 20` with one mutant of T034's list applied by hand must fail within 20 seeds

## Acceptance

```
tb/run_rand.sh 1 200                      # local: LOCK PASS for all
tb/cov_check.py                           # every point of tb/cov_points.txt hit; the ones not hit are listed and fail the gate
```
On the VM: `tb/run_rand.sh 1 10000` and the differentials `FUSE=0/1`, caches on/off (and `PIPES=1/2` once T060 exists).

## If the gate fails

A failing seed is kept as `tb/asm/rand_<seed>.s` and becomes a directed test with the fix.

## Plan

2026-12-25.

1. `tools/rand/frame.s`: vectors, handlers, tables, once for all programs. A trap whose stacked PC is the instruction's own is left over the
   instruction: a table has the length of every one, so any instruction may stand anywhere, whatever the options and the mode are.
2. `tools/rand/gen.py <seed>`: the instructions come from the rows of `tools/isa.py`, the 68080's from `gen_x080_rnd.py`'s functions, FPU and AMMX
   from their field lists; groups around them: loops, calls, forward branches, stores into the code ahead, bad addresses, SR, CACR, DTT, RTE,
   fresh pointers. Address registers A0-A3 only drift, so nothing needs tracking. `--drop` leaves groups out (to make a failing seed small).
3. `tb/run_rand.sh`: seeds in lock step, the options and the port mode by the seed; memory compared at the end.
4. Mutants in copies before the first real run, then triage.
5. Coverage: a tap in the bench; `tb/cov_check.py` over the logs of a run.

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
