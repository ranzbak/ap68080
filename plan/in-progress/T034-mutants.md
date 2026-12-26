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

- 2026-12-26: `run.sh` and ten patches written, first run on the VM: 9 of 10. "The last-writer table is not updated on a double write" survived `tb_backend` seed 0: its MOVEA.L (A0)+,A0 follows a write of A0
  through the same port, so the old entry is right by luck. Two tests find it: `t_ea` in lock step, and `tb_backend` seed 4 (of seeds 1 to 20). The mutant names `t_ea`: directed, so it does not depend on a seed. No new test.
- 2026-12-26: 20 minutes at first: `tb/run_tests.sh` writes `rtl/gen/` again, so every one of its tests built the simulator again. Programs run directly now (`prog` in `run.sh`), which also shows the number of the check.
- 2026-12-26: `run.sh` itself, with patches made for it (not kept): a line that is not there, a line that is there more than once, a change that does not build: ERROR; a change without effect: SURVIVED; a test that is
  red without the fault (`t_m16u` in lock step, doc/VERIFICATION.md 3a): ERROR, though the mutant "fails"; last line MUTANTS FAIL, exit 1.
- 2026-12-26: `main` (7aa8bb3) merged; each line that a patch takes away is there once in the worktrees of T068 and T077 too, as they were at 23:40.

## Result

`JOBS=5 tools/mutants/run.sh` on the VM, at 37d73d5 (main 7aa8bb3 merged in), `PIPES=2 FUSE=1`: **10 of 10 caught, MUTANTS PASS**, 4 min 1 s. Every test passes without its fault.

| Mutant | Suite | First failing check |
|---|---|---|
| 01 forwarding: slot 1 gets slot 0's result for its own | `t_s1fwd` | test 12: NEG.L in slot 1, then a BMI on its result |
| 02 the Bcc of a pair looks at the flags before slot 0 | `t_fuse` | 32: ADDQ behind CMP and Bcc counted wrongly |
| 03 slot 1's result goes to slot 0's destination | `t_pair`, lock step | commit 11, pc $424: D6 is 1, model 3 |
| 04 a store into code invalidates nothing | `t_smc_near` | test 2: the instruction 2 bytes behind the store |
| 05 a store behind a wrong prediction is made | `t_fuse` | 64: ADDQ.L #1,(A2) on the wrong path |
| 06 a load takes a store of another size as it is | `t_stld` | test 15: the load right behind the store |
| 07 last-writer table not updated on a double write | `t_ea`, lock step | commit 4216, pc $2062: D6 (from A0) is $1012, model $1010 |
| 08 DBcc.L counts as DBcc.W | `t_dbccl` | test 1 |
| 09 predecoded lengths stay when a line is written again | `tb_fetch PIPES=2`, seed 1 | clock 3726, pc $107CA: 1 word, should be 2 |
| 10 an interrupt in front of the Bcc of a pair stacks the PC behind it | `t_irq_fuzz +irq=rand`, lock step | commit 24347: PC $5BA, model $5B8 (BTST, BEQ) |

03 and 10 stand for two faults that have no place in this RTL (Plan, 2). `t_fuse` ends with "timeout, last test <n>": it writes the number of the check that failed and stops there.
No defect of the core found; no RTL changed.

Not covered: with `+wait=0` only; one test for each mutant, not which others find it too; the cputest corpus and `tb_backend` have no mutant. `tb_backend` seed 0 does not see 07.
