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
  build ends the run, each PASS of the netlist bench says `netlist_cycles=` and the script refuses any other; `netlist_test.sh nosim` tests it.

## Result

(test command, result, commit hash)
