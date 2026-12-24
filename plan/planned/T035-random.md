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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
