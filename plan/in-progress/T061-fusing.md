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

`FUSE=1` is the default; it has an effect with `PIPES=2` only.  `rtl/` is 1fbef03's but for that default; `t060-latex` (BCD without the late X) is in it.

| Command (on 1fbef03, `FUSE` given) | Result |
|---|---|
| `DEFS="+define+PIPES=2 +define+FUSE=1" tb/run_rand.sh 1 1000` | 1000 seeds in step, 0 failed, 4,242,013 instructions |
| `DEFS="+define+PIPES=2 +define+FUSE=1" tb/run_tests.sh` | ALL PASSED (t_fpmove_clk waits for T068) |
| the same with `PIPES=1 FUSE=1` and `PIPES=2 FUSE=0`, `MODE=+wait=0` | ALL PASSED, clocks as T060's in all 168 programs of each |
| `tb/run_dualrand.sh 1 100` with FUSE; `UNITS=0`, `UNITS=1` with 101 100 | ALL SAME; ALL IN STEP, 11,926,950 instructions |
| `tb/run_unit.sh` fetch, backend (PIPES=1, 2), alu, slow | PASS |
| `tb/run_bench.sh PIPES=2` | Dhrystone 819.5 -> 785.5 clocks a pass, -4.1 % (gate 2 %); Whetstone 520,753 -> 518,745, -0.4 % |
| `syn/gate_t061.sh` on 501289e, without t060-latex | FUSE=1 +0.457 ns, 28,887 LUTs; FUSE=0 +0.281 ns, 28,783: +104 LUTs, no clock; its log is clean with the waiver for `x[lb]` |

With the defaults changed: lint, 60 random seeds with two pipes (the three points of the late branch covered), t_fuse, t_cutbr, t_s1irq, t_overlap, t_bcd.

Not done: a fit of the merged state (with t060-latex); the netlist bench with FUSE; the board.  The other pairs of the manual: under the gate.

2026-12-26, main session: merged (2e54cc2). Running on the VM: `syn/gate_t061.sh` on the merged state, the whole image and the Kickstart boot with PIPES=2 FUSE=1. Then its
own netlist run.

2026-12-26, main session: `syn/gate_t061.sh` on the merged state (2e54cc2, with t060-latex): GATE T061 PASS. FUSE=1 28,847 LUTs, WNS +0.595 ns; FUSE=0 28,766 LUTs,
+0.462 ns (before t060-latex +0.218 to +0.281); FUSE costs 81 LUTs; the log is clean.

2026-12-26, main session, core 2e54cc2 with PIPES=2 FUSE=1:
- Kickstart 3.1 (`sim/kick`): KICK PASS, first disk access at 951.57 ms.
- Whole image p3a: every clock met, clk_114 +0.285 ns, the tightest +0.048 (clk_148); 47,407 LUTs, 95.30 % of the slices, 117 block RAMs, 66 DSP; UTIL OK; against p2b's log one new
  message, the waived `x[lb]`.
- Netlist run: log clean, 200 random programs in step (715,936 instructions). The directed set runs in six parts.
