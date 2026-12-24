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

(test command, result, commit hash)
