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

Only compare and branch, with two pipes (`PIPES=2 FUSE=1`): the only kind that reaches 2 % on Dhrystone (`study/results/fuse.txt`).

1. **No new uop.** An instruction that writes the flags in slot 0 and a Bcc that reads them in slot 1 are an ordinary pair with a mark (`uop_t.lb`, late branch).
   Rule 4 lets it pass.  So exceptions, replays, commit and cuts stay as they are for pairs.
2. **The branch is resolved in WB**, from the registered flags: four flags, condition and prediction, two or three levels (`lmis`).  ALU, flags, condition and
   kill in one clock do not fit.  The group behind it is in EX then; a wrong prediction takes its effect away as one in slot 0 does with slot 1 today: it does not
   commit, and its access has not been on the bus.  `ccr` comes back from `ccr_arch`.
3. **What a wrong prediction costs: nothing more than today.**  Alone, the compare is in EX in t and the branch in t+1, the redirect in t+2.  As a pair both are in
   EX in t, the branch is resolved in t+1, the redirect in t+2.  Against a branch resolved in the clock of its compare (the simulation with -4.4 %) it is one clock
   more for each wrong prediction of such a branch; the -4.4 % does not include that.
4. A uop for a unit right behind the pair waits one clock in RR: units start on `go`, which must not know of `lmis` (path to the FPU).
5. With an event under way (`x_any`: interrupt, trace, a store's error) the pair is cut in front of the branch, as pairs under trace are.
6. LUTs: about 60 to 150 (estimate, not measured): `lmis`, the gates in write back, the mark through the stages, rule 4.  units/lc -> exec/own_q is not touched.
7. Measure Dhrystone and Whetstone; under 2 % it goes out.  Tests: t_pair with wrong predictions of such pairs in front of a store, a load from a device, a unit, an
   exception, another such pair; random programs; planted faults: the group behind not dropped, its flags kept, RR's wait left out, the cut left out.

## Progress

(dated lines, only added to)

- 2026-12-26: parked, T060 first. No RTL. `study/model/fuse.py` gives the gain of each kind of pair with one and with two pipes; its run was not finished
  when this was parked, so there are no numbers yet. Dhrystone today: 944.5 clocks a pass, so the gate of 2 % is 19 clocks.
- 2026-12-26: `study/results/fuse.txt`: only compare and branch reaches the gate (Dhrystone 6.9 % of the clocks with one pipe, 6.7 to 11.5 with two); all pairs of the PRM
  together 2.1 to 2.7 %, on Whetstone and the other traces less than 1.  Measured in RTL simulation with two pipes (T060), the branch in slot 1 with the
  flags of slot 0 in the same clock: 824.5 -> 788.5 clocks a pass (-4.4 %).  That path does not fit in a clock (ALU, flags, condition, kill), so the plan is an
  ordinary pair whose branch is resolved from the registered flags one clock later, with the group behind it dropped in WB.
- 2026-12-26: built.  Dhrystone 819.5 -> 785.5 clocks a pass (-4.1 %), Whetstone 521,173 -> 518,745 (-0.5 %).  Lock step found one fault: `taken` of a pair cut in front
  of its late branch came from slot 0, so an interrupt there stacked the branch's target (t_s1irq).  `t_cutbr`: the same place with a BSR, right before and after.
- 2026-12-26: planted, each caught: group behind not dropped (`done`, `v`), its access error taken (`att`), its replay (`redir`), `target` not held, no cut with `x_any`,
  no wait in front of a unit, slot 0's older late flags not waited for (`frd`), DBcc as a late branch, `taken`.  Each by at least one of t_fuse, t_s1irq and 60 random programs; `att` only by t_fuse, `taken` only by t_s1irq.

## Result

(test command, result, commit hash)
