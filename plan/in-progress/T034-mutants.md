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

1. `tools/mutants/run.sh`: each patch into a fresh copy, on `PIPES=2 FUSE=1`; it runs the one test that the patch names. Caught only if a check failed (not a build, not "no result"), and only if the same test
   passes without the fault. A patch without context lines (`diff -U0`), so that work beside it does not break it; each line that it takes away must be in the file once, else ERROR.
2. The ten of `doc/VERIFICATION.md` section 4. No place in the RTL any more: "a fused pair that keeps the first instruction's destination" (fusing is a compare and its Bcc as an ordinary pair, no uop with two
   sources of a destination): nearest, slot 1's result written to slot 0's destination. "An interrupt between the halves of a fused pair" is allowed now (the pair is cut in front of the Bcc);
   the fault is that the PC behind both is stacked, so that the Bcc is lost.
3. What survives: the missing test. 4. By hand: a patch that does not fit, one that changes nothing, one that does not build, a test that is red without a fault. 5. Acceptance on the VM, documents.

## Progress

- 2026-12-26: `run.sh` and ten patches written, first run on the VM.

## Result

(test command, result, commit hash)
