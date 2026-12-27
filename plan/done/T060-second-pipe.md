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

## Notes from T011 (24 December 2026)

- **Longest path with one pipe:** `ccr[2]` (Z, not X) through the condition decode to the override of the ALU opcode for
  a DBcc whose condition holds, through the whole ALU and back to the flags (18 to 21 levels). It is a false path: a DBcc
  does not write the flags. Without a stall it goes away when the override acts on the ALU's result (take
  operand b) and not on its opcode, in `rtl/ap68080_exec.sv`. The next path in the fit at 7.315 ns has 0.42 ns more
  slack (load data to flags). Not tried in a fit.
- **With two pipes** the best fit is the one at 7.315 ns: -0.44 ns, so it reaches 7.76 ns, +1.06 ns against 8.815. Its
  longest path (13 levels) and that of the fit at 8.0 ns (18 levels) run from the condition field to the flags, so
  probably over the same override (their reports were not read). In the fit at 8.815 ns the longest path is another one:
  `wb_res[1]` through the forwarding and the ALU to the flags, +0.18 ns, 13 levels; the change above does not touch it.

## If the gate fails

Under 8 % on Dhrystone: print the model's loss table for the same run (`study/model/pipe.py`) and compare group sizes; the model expects 10 % of the clocks with two slots.

## Notes from other tasks

From T021:
- A store into code must be the last uop of its group: with the store in slot 0 the uop in slot 1 can be the instruction it changes, and today both commit (`ex_code` in `ap68080_commit.sv`
  stops behind the group). Either the group runs again with slot 0 alone (as for a mispredicted branch in slot 0, but slot 1 comes again), or issue puts a store in the last slot only.
  Run `t_smc_near` with two pipes; `tb_fetch` and `tb_backend` pass with `PIPES=2` but do not have this case.

From T020:
- `ex_flt` of slot 1's access kills the whole group and stacks the younger uop's PC: the older one must commit first (replay the pair alone, `solo`, then fault). See `flt` in `ap68080_commit.sv`.

From T028:
- Late results (`ARCHITECTURE.md` section 3) are written for two pipes: `FW` = 1 in `ap68080_agen.sv`, the lookups run over all slots, a late uop must be alone in slot 0. Not run: units exist with one pipe only. The forwarding inputs `S_R1` and `F_WB1` belong to the second pipe then.

From T017:
- `ap68080_commit.sv` handles two slots (`tb_backend` with `PIPES=2`), but the units (SR, MOVEC, RTE, CHK) exist with one pipe only, so no exception routine has run with two.

## Plan

Three branches: t060b the back half (its own task file, T060b), t062f the fetch unit, t060 (here) decode, issue and the top.  What the back half asks
of a pair is in T060b.

1. **Decode: two lanes** (`ap68080_dlane.sv`, the present decoder's body; `ap68080_decode.sv` around them).  The two block ROMs are read
   by both (second port).  Lane 1 runs one clock behind lane 0: its table address is a register then, so the fetch unit needs no new output and no path of D1
   gets longer.  Lane 1 has whole instructions of at most 4 words.  A redirect of lane 1 kills lane 0's record of the same clock, which is younger.
2. **Queue: one for each lane**, no multiplexer in front of them.  A bit in lane 0's record says that the next instruction is in lane 1; `turn` says whose head is
   the oldest.  A pair is (lane 0, lane 1) or (lane 1, lane 0), so any two neighbours can go together.
3. **Rules.** `tools/ucode.py` makes a table from the microcode (`gen/ap68080_pair.svh`): which first uops are the only one of their instruction and need the ALU
   for one clock at most, and which registers and flags they use.  Registers and the rest are worked out as a record enters the queue; at the heads only
   compares are left.  Rule 6 is the back end's.
4. **I1, I2 for each slot** (`ap68080_iuop.sv`, the second half of the present `ap68080_issue.sv`), slot 1 without what no pair needs.  A second port of
   the microcode ROM.
5. First conservative: only a pair whose two records wait in the queue, no branch and no store in slot 0.  Then wider, each step measured with Dhrystone.
6. Tests: PIPES=1 clock for clock (programs, Dhrystone, Whetstone); PIPES=2 in lock step with the reference model and against PIPES=1 on random programs,
   with rule 4 off as the planted fault; exception, interrupt and trace between the slots.

## Progress

(dated lines, only added to)

- 25 Dec: two lanes, two queues, `turn`, the pair table from the microcode; first pairs without a branch or a store in slot 0.
- 25 Dec: a Bcc predicted not taken in slot 0; ADDQ and SUBQ to An beside an address (`aq`: 4.5 -> 12.6 % on the clock model).
- 25 Dec, first gate (a1dee4d): +6,008 LUTs.  Lane 1 gets a small decoder: the predecoder says which instructions it can take (`lane1()`).
- 26 Dec: random programs found ADDQ to A7 in supervisor mode as `aq` (its bank has the registers 8 to 15): not for ISP and MSP.
- 26 Dec, second gate (fa736df): WNS +0.500, +5,503 LUTs.  For size: slot 1 without bit operations, Scc, sign-extended words, X; lane 1 without PC-relative
  operands; no way around lane 1's queue.  No clock lost with it on Dhrystone and Whetstone.
- 26 Dec: random seed 205 (seeds 1 to 200 had passed): an update of ISP took `aq`'s sum away from A0.  Fixed, 56 cases in `t_pair`.
- 26 Dec: 08b2006: WNS +0.182, +5,132 LUTs.  ad11333: WNS +0.218, 28,792 LUTs against 24,547 with one pipe (+0.498): +4,245, the budget of 4,700 is met.  `rtl/` frozen there.
- 26 Dec: on ad11333's `rtl/`: 1,000 random seeds in step (4,244,731 instructions), all directed programs in all memory modes (t_fpmove_clk waits for T068).
- 26 Dec: coverage points of pairs, waivers for both logs, the netlist bench with `PIPES=2`.  Side branch `t060-latex` (fcefff9): BCD without the late X, not merged.

## Result

`rtl/` is that of ad11333; the commits after it have tests, waivers and documents.  Back half: T060b.

| Command | Result |
|---|---|
| `tb/run_rand.sh 1 1000 PIPES=2` | 1000 seeds in step, 0 failed, 4,244,731 instructions |
| `DEFS="+define+PIPES=2" tb/run_tests.sh` | ALL PASSED (t_fpmove_clk waits for T068, with one pipe too) |
| `tb/run_tests.sh` | ALL PASSED; clocks as in main (0b9757e) in all 664 runs |
| `tb/run_bench.sh PIPES=2` | Dhrystone 819.6 clocks a pass, 944.5 with one pipe: -13.2 % (gate 8 %); Whetstone 520,753 against 522,166 |
| `tb/run_dualrand.sh 1 100`; `UNITS=0`, `UNITS=1` with 101 100 | ALL SAME; ALL IN STEP, 11,927,041 instructions |
| `tb/run_unit.sh` fetch, backend (PIPES=1, 2), useq; `tb/build_decode.sh` | PASS |
| `syn/gate_t060.sh` (ad11333) | PIPES=2: WNS +0.218 ns, 28,792 LUTs; PIPES=1: +0.498, 24,547; second pipe +4,245 (budget 4,700) |
| image p2b (main session), `syn/check_util.py` | 47,181 LUTs, 95.2 % of the slices, CPU 28,170 LUTs, every clock met, CPU +0.184 ns; UTIL OK with the ceilings for two pipes |

Planted faults (class, bank, bank0, rule 4, long1, pe, gs): all caught.  `tr_pc`'s cannot be: the register always has the same address as `x_ipc`.

Not checked here: Kickstart, the netlist and the board (main session).  The core alone has more than the 9 levels the rules ask for: 14 to 15 on units/lc -> BCD -> exec/own_q, agen/ag_o; it
meets the clock.  The cut for it is on `t060-latex` (fcefff9), not merged and not fitted.

**After the hand-back** (26 December, main session):
- Kickstart 3.1 in the superproject (`sim/kick/run.sh AP080=1`, core ad11333 with PIPES=2): KICK PASS, all eight milestones in the same order, first disk access at 951.66 ms
  (one pipe, 107cd78: 951.39 ms; this part of the boot waits for ROM, chip registers and delays). Pairs commit in the same clock in its trace.
- Whole image (`tools/vivado/image_080.sh`, 5ae450e, PIPES=2): every clock met, clk_114 +0.184 ns, the tightest (clk_ddr or another) +0.053; 47,181 LUTs, 95.15 % of the slices, 117
  block RAMs. An image of fa736df, with the ADDQ fault, met them too (+0.005); it is not for the board.
- Open: the netlist run with two pipes (`PIPES=2 NAME=two syn/netlist_regress.sh`, started 03:22), the board (T062).

2026-12-26, main session: netlist run (`PIPES=2 NAME=two bash syn/netlist_regress.sh`, checkout at 831b855, `rtl/` identical to main cb055a7 and to image
p2b's 5ae450e): 664 directed runs and 200 random programs (713,248 instructions, 34.9 M clocks) with no difference between netlist and RTL. The script's last
line was NETLIST FAIL only because its checkout had the older `log_waivers.txt`; the same log is clean with main's. Open: the board (T062).
