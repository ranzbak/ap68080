# T062 Two pipes: does it meet the clock and fit?

## Goal

Decide with measurements whether `PIPES=2` ships.

## Needs

T060

## Reads

- `plan/done/T010-fetch.md` Result: the fetch unit alone has +0.20 ns with two pipes
- `doc/BUDGET.md`
- `doc/FEASIBILITY.md` D8

## Files to create or change

- `doc/BUDGET.md` (measured columns)

## Tests to write first

- none

## Acceptance

On the VM: `syn/ooc.sh core_p2 ap68080 <period> PIPES=2` and one image by the main session.
Gate: image WNS >= 0; CPU <= 37,000 LUTs; slices <= 99 %; xSysInfo on the board >= 1.08x the one-pipe image.
Pass: `PIPES=2` becomes the default. Fail: `PIPES=1` ships, the numbers go to `doc/BUDGET.md`, and this file moves to done with that result.

## If the gate fails

One retry on the three worst paths. The window shift (D1) is expected to be the worst; the remedy with the smallest loss is to allow the second slot only when the first instruction is 2 or 4 bytes long.

Before that, in the fetch unit (the worst path of T010's two-pipe fit; none of this is built):

1. `rtl/ap68080_fetch.sv`, `u_q`: write enable `r_v` instead of `q_we`; only the pointer `q_w` keeps `q_we`. The two
   differ only when the queue is empty and the block goes straight to the window, and then the row written is not
   valid. The late signal (pointer, two lengths, add, row a free) then ends in the few bits of `q_w` instead of the
   write enables of the whole LUT RAM (160 LUTs). 78 % of that path is routing. No clock lost.
2. After that the clock enables of rows a and b are expected next (the same signal): duplicate the read pointer `rp`,
   one copy each.
3. Register "row a is free" and write the queue a clock later. This costs a clock whenever the queue is empty, or a
   bypass; only if 1 and 2 are not enough.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

**Passed: `PIPES=2` is the default (74d1bd4, 27 December 2026).**

| Point of the gate | Limit | Measured |
|---|---|---|
| Clock, image p6a (core 5b8594e) | WNS >= 0 | +0.013 ns, the CPU's clock +0.112 |
| CPU | 37,000 LUTs | 28,219 with the wrapper |
| Slices | 99 % | 92.9 % (47,291 LUTs in the image) |
| xSysInfo on the board | 1.08x one pipe | 1.152x (2.57 against 2.23, image p5a) |
| Half an hour on the board without a fault | | 30 minutes of the Mesh demo in a loop, hires, image p6a (Paul) |

With the new default, on the VM: `tb/run_tests.sh` ALL PASSED (708 runs); `tb/run_rand.sh 1 300` RAND PASS (1,280,852 instructions); `tb/run_dualrand.sh 1 60` ALL SAME, 9.2 % fewer clocks than one pipe.
On the PC: `tb/lint.sh` LINT PASS, all ten unit benches PASS. `tb_snoop` has its own default of one pipe.

Not checked: more than 30 minutes under load; why image p2b did not boot (`doc/TRAPS.md` B13).

## Progress

- 2026-12-26, board: image p2b (5ae450e, PIPES=2) does not boot (black, no disk access, every load; cause open: its core boots in `sim/kick`, also with DDR3). Image **p3a**
  (2e54cc2, PIPES=2 FUSE=1) boots. Paul: xSysInfo **2.37** against 2.23 with one pipe (b6): **1.063x, under this gate's 1.08**. Ink 20.5 fps, later in the demo 19.6 (b6: 19.6).
- `tb/tools/xsysinfo.py` runs xSysInfo's own code: 616 -> 581 clocks a pass, 1.061x, so the board does what the RTL does. `c/dhry.c` (vbcc) gives 1.20x: it pairs better.
  `+pairs` on the whole program, 29,464 clocks: 4,503 pairs; not paired: 4,630 a branch or store in slot 0, 2,531 both need the address stage, 1,571 registers,
  1,334 nothing in lane 1, 991 an instruction that goes alone, 941 next one not in the queue. First lever for T069: a store in slot 0.
- 2026-12-26, evening, board: image **p5a** (superproject 61b593d1, core b9eaefc, PIPES=2 FUSE=1, with T065, T067, T069, T074, T075) boots. Paul: xSysInfo **2.57**, 1.152x the one-pipe image (2.23): the gate's 1.08 is met;
  `tb/tools/xsysinfo.py` said 540.4 clocks a pass, 2.55. Image: WNS +0.090 ns, 47,028 LUTs, 90.2 % of the slices; the core alone 28,543 LUTs. So the clock, the size and the speed of the gate pass.
  Left before `PIPES=2` becomes the default: the end of p5a's netlist run and half an hour on the board without a fault.
