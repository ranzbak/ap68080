# T061 Fused pairs

## Goal

The pairs of `doc/ARCHITECTURE.md` section 5 become one micro-operation, with `FUSE=1`.

## Needs

T035

## Reads

- `doc/ARCHITECTURE.md` sections 3, 5, 6
- `study/model/pipe.py` function `fusable`
- `doc/VERIFICATION.md` sections 3, 4

## Files to create or change

- `rtl/ap68080_issue.sv`, `ap68080_exec.sv`, `ap68080_commit.sv`
- `tools/rand/gen.py` (pairs and near-pairs)

## Tests to write first

- Random programs with fusable pairs and with pairs that look fusable (other register, trace bit set, a branch target between them, an interrupt between them) fail first with a deliberately wrong fuse rule, then pass
- Differential `FUSE=0` against `FUSE=1`: identical commit streams except the `commit_fused` mark

## Acceptance

```
tb/run_rand.sh 1 200 FUSE=1
tb/run_tests.sh ; tb/run_bench.sh           # Dhrystone clock count: at least 2 % fewer clocks than FUSE=0
```
On the VM: core fit: WNS not more than 0.2 ns below the last recorded fit.

## If the gate fails

If the compare-and-branch pair costs the margin (it needs the flags in the same clock): leave that pair out, keep the others.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

- 2026-12-26: parked, T060 first. No RTL. `study/model/fuse.py` gives the gain of each kind of pair with one and with two pipes; its run was not finished
  when this was parked, so there are no numbers yet. Dhrystone today: 944.5 clocks a pass, so the gate of 2 % is 19 clocks.
- 2026-12-26: `study/results/fuse.txt`: only compare and branch reaches the gate (Dhrystone 6.9 % of the clocks with one pipe, 6.7 to 11.5 with two); all pairs of the PRM
  together 2.1 to 2.7 %, on Whetstone and the other traces less than 1.  Measured in RTL simulation with two pipes (T060), the branch in slot 1 with the
  flags of slot 0 in the same clock: 824.5 -> 788.5 clocks a pass (-4.4 %).  That path does not fit in a clock (ALU, flags, condition, kill), so the plan is an
  ordinary pair whose branch is resolved from the registered flags one clock later, with the group behind it dropped in WB.

## Result

(test command, result, commit hash)
