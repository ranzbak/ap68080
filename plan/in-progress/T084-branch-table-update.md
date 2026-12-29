# T084 A branch that is never taken stays mispredicted

From I231 (code costs more or less depending on where it lies) and the measurements of the Gravity session, 2026-12-29.

## What was measured (core 5882040, simulation)
- BHT_N 4096, 8192, 16384 give the same clocks (M clocks, squares / wheel): at +0 bytes 1.43/4.23, 1.44/4.20, 1.43/4.21; at +16 1.18/4.10, 1.19/4.09, 1.19/4.09.
- Squares, second picture, +0: `bne.s` at 1009e runs 28,481 times and is taken 179 times. The instruction behind it waits 17 clocks 13,973 times and 1 clock 14,325 times.
  14,000 x 16 clocks is the whole difference to +16, where the same branch is wrong about 40 times.
- Wheel: `bne.s` at 10098, about 6,000 of 21,000 wrong at +0, about 200 at +16. There another branch (100a8) has the same place in its block.
- 10092 bne.s / 10094 cmp.l -8(a0),d0 / 10098 bne.s / 1009a cmp.l -4(a0),d0 / 1009e bne.s / 100a0 clr.l d3. The block at 10090 is entered from 10080 in sequence, or at 10094
  by the bra.s at 100ce, about half each.

Reproduce: `~/.cache/intrinsic/tmp/tw/bhth.sh` (about 5 minutes), programs `bhth_0.hex` and `bhth_16.*` there. Use exactly these: the same code in a shorter program is fast.
Their bench checks address bits 23:16 of its registers too, ours only the low 16 (their first runs failed on that).

## Goal
Find out why, first: which row and counter is read and which is written for these branches, on both ways into the block. Then the smallest change that is right.
A guess, not tested: the update is lost or goes to another row than the one read, when a mispredicted branch is right behind another one (h_st, h_a, c_ghp in ap68080_fetch.sv).

## Acceptance
- A small program (tb/asm) that shows it, and fails before the change.
- Squares and wheel at +0 close to +16. Dhrystone, Whetstone, mpega, Ink and the FPU loops not slower; a table of all of them.
- Directed set, 200 random programs in lock step. At most 100 LUTs; fetch holds the core's tightest paths (+0.3 to +0.4 ns): no path longer. syn/gate_t084.sh.
