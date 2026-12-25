# T050 Netlist regression and build checks

## Goal

What synthesis changes is caught before the board: the synthesised netlist runs the tests.

## Needs

T019

## Reads

- `doc/VERIFICATION.md` section 6
- `doc/TRAPS.md` V1-V7

## Files to create or change

- `syn/netlist_regress.sh`, `syn/check_util.py`, `syn/budget.json`

## Tests to write first

- A known trap put back on purpose (an implicit net in a generate block, V1): the netlist run must fail while the RTL run passes

## Acceptance

On the VM:
```
syn/netlist_regress.sh          # directed set and 200 random seeds on the post-synthesis functional netlist: all pass
```

## If the gate fails

If the netlist simulation is too slow for the whole set, run the directed set on the netlist and state the reduced random count.

## Plan

- Vivado synthesis of the core with the image's options, `write_verilog -mode funcsim`; the netlist takes the core's place in `tb/tb_ap68080.sv`.
- The RTL runs beside it on the same inputs and every output is compared at every clock: no difference means the same clock counts.
- Verilator with own models of the few primitives in the netlist (it refuses Vivado's), those checked against the vendor's under iverilog.
- Planted faults first: V1 and V10 must fail on the netlist and pass on the RTL. Then the directed set, then random programs in lock step.
- Every kind of synthesis message that means "may differ from simulation": harmless with a reason, or fixed; missing kinds into `syn/check_log.sh`.
- `syn/check_util.py` and `syn/budget.json` are there since T025.

## Progress

- 2026-12-25: script, primitive models and pair bench; first five programs in all four modes equal. V10 planted: RTL passes, netlist fails 4 of 4
  (`t_sbyoung`, new; `t_stld` does not see V10).
- 2026-12-25: `check_log.sh` knows 13 more kinds. The core's log had 6 messages of two of them (implicit nets `n_class`, `n_fmt`, `n_opm` in
  `rtl/ap68040_fpif.sv`, declared after their use): declarations moved, no logic change.
- 2026-12-25: **a false pass in this task's own script, found and fixed.** The first 24 random seeds were reported as NETLIST PASS but had run on
  the RTL alone: the netlist bench with lock step did not compile, the script went on without a simulator, and `run_rand.sh` then builds the RTL's.
  Those 24 do not count. The directed runs had a netlist simulator (no failed build in their logs, seen in the running processes). Now a failed
  build ends the run, each PASS of the netlist bench says `cycles=<n>/netlist` and the script refuses any other; `netlist_test.sh nosim` tests it.
- 2026-12-25: the netlist of the moved declarations is bit-identical to that of ed4bd6a (md5 without the header), log clean.
- 2026-12-25: **V1 took three plants.** Declared later in the same block, and as a select `.we(we[g])` behind the block: Vivado builds both right
  (same cell counts, the netlist run rightly passes). Only a plain name declared behind the block is undriven. `syn/test/implicit_net.sv` had
  the select form and gave no message at all; corrected, with V1 in `doc/TRAPS.md`. `netlist_test.sh` asks for failed programs, not
  only for a failed log: without that the first plant would have counted as caught.
- 2026-12-25: a seed with `+irq=rand` and `+snoop` ran differently on the two simulators: both drew from one `$urandom` in different `always`
  blocks, the order was Verilator's choice. Predicted which seeds may differ (2, 4, 21, 23 of 24), found exactly those; with its own generator
  for the interrupts all 24 have the same clocks on RTL and netlist. First try, `$random(variable)`, was no cure: it seeds the shared one.

## Result

The netlist is that of the core of ed4bd6a (image b6) and of this branch: bit-identical. No difference to the RTL was found, in no clock of no run.

| Run on the VM | Result |
|---|---|
| directed set, 158 programs, `+wait=rand +noburst +slowack=6` (two parts) | 157 PASS; `t_fpmove_clk` WAITS (T068), as on the RTL |
| the same, `+wait=0` | 157 PASS, 1 WAITS; 80.9 M clocks |
| the same, `+wait=1 +snoop=40` | 157 PASS, 1 WAITS; 92.4 M clocks |
| the same, `+wait=rand` | 157 PASS, 1 WAITS; 93.1 M clocks |
| random programs 1 to 200 in lock step (they are on branch t035: tree merged from t050 and t035 of about 19:45) | 200 PASS, 0 failed |
| tree merged with t035 f95de75 (its fixes in `ap68080_commit`, `ap68080_dcache`, `ap68040_fpif`): 13 programs around them, four modes | 52 PASS |
| the same tree, random programs 1 to 200 | 200 PASS, 0 failed, 671,238 instructions, 30.5 M clocks |
| `syn/test/netlist_test.sh` (nosim, V1, V10) | PASS: with a broken netlist nothing runs; V1 and V10: the RTL alone passes 8 of 8 and 4 of 4, the netlist fails 8 of 8 and 4 of 4 |
| `syn/test/prims_test.sh` | 463 option sets, 9,985 clocks, 0 differences; 5 planted faults seen |
| `syn/test/check_log_test.sh` | PASS, 24 messages |

Not run: the whole set in one command (the modes ran as four batches with `MODE=`), and the directed set on the tree with t035's fixes beyond the 13.

When t035 is merged: `tb/cov_tap.sv` must say `` `DUT. `` (of `tb/lock_tap.sv`) for `tb_ap68080.dut.`, or the netlist's simulator with lock step does not
compile (`sed -i 's/tb_ap68080\.dut\./`DUT./g' tb/cov_tap.sv`; done so in the runs above).
