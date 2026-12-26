# T034 Mutants: prove the checkers

## Goal

Ten planted faults, each caught by the suite named for it.

## Needs

T035

## Reads

- `doc/VERIFICATION.md` section 4
- `doc/TRAPS.md` B4

## Files to create or change

- `tools/mutants/*.patch`, `tools/mutants/run.sh`

## Tests to write first

- The task is the test.

## Acceptance

```
tools/mutants/run.sh           # 10 of 10 caught; the table (mutant, suite, first failing check) goes into Result
```

## If the gate fails

A mutant that survives is a missing test: write it, in this task.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
