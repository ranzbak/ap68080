# T078 The netlist run takes the circuit of the image

## Goal

The core that is compared with the RTL is the one in the bitstream, not a synthesis of its own (doc/TRAPS.md B13, B14).

## Needs

nothing; goes into the next image

## Reads

- `syn/netlist_regress.sh`, `syn/netlist.tcl`, `syn/sim/prims.sv`, `syn/sim/ap68080_pair.sv`
- superproject `rtl/soc/ap68080_minimig.sv`, `tools/vivado/image_080.sh`

## Files to create or change

- superproject: `keep_hierarchy = "yes"` on the instance `core` in `ap68080_minimig.sv`; `image_080.sh` writes the core out of the final checkpoint
  (`write_verilog -mode funcsim -cell .../g_080.cpu/core`)
- `syn/netlist_regress.sh`: `NET=<file>` takes that netlist instead of a synthesis

## Tests to write first

- the pins of the cell are the ports of `ap68080`; fails on p2b's checkpoint
- a planted fault in the netlist is seen (as in T050)

## Acceptance

`NETLIST PASS` for the next image with its own netlist; at most 150 LUTs and 0.05 ns lost by the kept border.

## If the gate fails

The border costs too much: cut the netlist one level up, at `ap68080_minimig`, or keep the border only in a second build for the comparison and say so.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)
- 2026-12-27: not possible for p2b itself, its core has no border left. If a new image does not boot, this run is the first thing to look at.
- 2026-12-27: image p5a stops in the AMMX loops of a demo (`../demo-intrinic`, `src/ammx.S`): black screen, level 7 not taken; with NOAMMX it runs. The same code passes on the RTL of that core in all memory modes with
  random interrupts, on the netlist of the core alone, and in the whole Minimig (`sim/kick`, a ROM of its own). p5a's core has 979 pins, 3 of them with the name of a port: its circuit cannot be cut out either.
- 2026-12-27: `dont_touch` on the instance `core` (as `keep_hierarchy`, and kept by the placer and router too), `tools/vivado/core_netlist.tcl`, called by `image_080.sh`: `build/<IMG>/core_net.v`; `NET=` in
  `syn/netlist_regress.sh`. With p5a's netlist the simulator's build stops at the pins, as it must. Open: the first image with it (LUTs, slack, the run), and the planted fault.

## Result
