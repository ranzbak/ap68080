# T060 The second pipe

## Goal

`PIPES=2`: two instructions per clock under the issue rules of `doc/ARCHITECTURE.md` section 4.

## Needs

T061, T042

## Reads

- `doc/ARCHITECTURE.md` sections 3, 4, 8
- `doc/BUDGET.md` sections 2, 4
- `study/README.md` E3, E4, E6, E10, E11
- AP68040 project notes on dual issue (the cases that were wrong there: `doc/TRAPS.md` B-rows)

## Files to create or change

- `rtl/ap68080_issue.sv`, `ap68080_rf.sv`, `ap68080_exec.sv`, `ap68080_commit.sv`, `ap68080_fetch.sv` (two slots)

## Tests to write first

- Differential `PIPES=1` against `PIPES=2` on random programs: identical commit streams. It must fail first with rule 4 (slot 1 reads what slot 0 writes) switched off.
- Exception in slot 0 with slot 1 valid: slot 1 has no effect; interrupt between the two; trace bit set by slot 0

## Acceptance

```
tb/run_rand.sh 1 200 PIPES=2
DEFS="+define+PIPES=2" tb/run_tests.sh
tb/run_bench.sh PIPES=2                     # Dhrystone: at least 8 % fewer clocks than PIPES=1
```

## If the gate fails

Under 8 % on Dhrystone: print the model's loss table for the same run (`study/model/pipe.py`) and compare group sizes; the model expects 10 % of the clocks with two slots.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
