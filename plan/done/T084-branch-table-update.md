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

## Plan

1. A trace of the table in a copy of the fetch unit (every block read, every branch resolved, every write, every redirect), on the given programs: does the row, the history, the counter differ between reading and writing?
2. A small program for what comes out, red before the change. 3. The change. 4. Yardsticks, directed set, random programs, gate script.

## Cause

**The updates are lost.** Row and history are always the same: in 400,000 clocks of each of the four pictures not one of the branches' updates had another row than its block was read with, on both ways into the block.
But the direction table takes two clocks for an update (read, write), and a branch that is resolved in the clock between was thrown away, unless it was predicted wrong. "Predicted wrong" was read from `ex_v`, the
redirect. Since T061 a compare and its branch are a pair whose branch reports in WB, one clock *before* its redirect (`bres_t.was`). So of two such pairs in a row the second never trained the table, in either direction,
right or wrong. 5882040 had T081's repair of the same place, which has the same hole: it is right only for a branch in slot 0.

Squares at +0, second picture, one round (clock: event; row 0a8, history 0a1 throughout):

| Clock | Event |
|---|---|
| 9,795,551 | F2 holds the block at 10090, entered at 10094: row 0a8 read, d4d1: counter 3 for 1009e (last word 7), 0 for 10098 |
| 9,795,569 | 10098 resolved, not taken, right; its update begins |
| 9,795,570 | 1009e resolved, not taken, **wrong**; `ex_v` = 0, an update is under way: **thrown away** |
| 9,795,571 | `ex_v`, `was` = 1; row 0a8 written for 10098, d4d1 as before |
| 9,795,582 | the row is read again: counter 3 |

| In that window (400,000 clocks) | right, lost | wrong, lost | trained |
|---|---:|---:|---:|
| 1009e, entered at 10090 (row 1e8 mostly, counter 0) | 3,701 | 11 | 0 |
| 1009e, entered at 10094 (row 0a8, counter 3) | 98 | **3,729** | 1 |
| the same branch at +16 (100ae), both ways (counter 0 or 1) | 8,817 | 54 | 0 |

At +16 it is not trained either; its counters happen to be right. What turns a counter once is another branch with the same row and place, or the branch itself in a round in which an operand comes late and the two are
apart. In the wheel it is 10098, right behind 10092; 1009e is trained there. So a bad place was one where a stuck counter was on the wrong side, and a larger table did not help.

## The change

`ap68080_fetch.sv`: a branch that is resolved while an update is read waits in a register (`h_n`, 13 bits and a valid bit) and has the next two clocks. The newest gets the place, so of four or more in a row the third is
lost; one that was predicted wrong is always the last (nothing is resolved in the clock behind it). `ex_v` is no longer looked at. yosys on this piece alone: 11 LUTs and 14 flip-flops more.
Paths: `res` to `h_q` has one multiplexer more (in the exclusive-or's LUT for the row). Nothing on the read address of the table, the queue or the window is touched.

`tb/asm/t_brpair.s`: a branch behind none, one, two others, taught one direction while the branches are apart (data cache off), then turned, 256 rounds; both directions. On main: test 2 fails (63.5 clocks a round, limit 50),
and without tests 2 and 3 test 5 (61.5), all four modes of the memory port; now 41 to 46.

## Progress

- 2026-12-29 Trace on the given programs, cause found; `t_brpair` red on main, green with the change, one pipe and two. RTL and test 0155c90, main merged 0c9d5b2.
- 2026-12-29 Yardsticks. A narrower variant measured beside it: only a branch that was predicted wrong is kept (needs `res.was` and the same register). It is slower on both demos and saves next to nothing, so every branch is kept.

## Result

Clocks, two pipes, `slowack` 10 for the demo and Ink (M clocks a picture, shapes and picture):

| | before | only the wrong ones | now | |
|---|---:|---:|---:|---:|
| Squares, first / second picture, +0 | 2.726 / 1.435 | 2.716 / 1.174 | 2.716 / **1.171** | -0.4 / **-18.4 %** |
| ... +16 | 2.718 / 1.183 | 2.711 / 1.178 | 2.711 / 1.175 | -0.3 / -0.7 % |
| ... +48 | 2.723 / 1.187 | 2.716 / 1.180 | 2.716 / 1.177 | -0.2 / -0.8 % |
| Wheel, first / second picture, +0 | 4.764 / 4.232 | 4.630 / 4.094 | 4.621 / **4.084** | -3.0 / **-3.5 %** |
| ... +16 | 4.651 / 4.100 | 4.632 / 4.090 | 4.624 / 4.083 | -0.6 / -0.4 % |
| ... +48 | 4.651 / 4.083 | 4.629 / 4.083 | 4.620 / 4.075 | -0.7 / -0.2 % |
| Dhrystone; Whetstone | 704.6; 319,862 | the same | the same | 0 |
| xSysInfo; SysInfo speed, MFLOPS | 507.0; 539.2, 72.5 | the same | the same | 0 |
| Ink C; Ink AMMX (`c8`, `a0` of the Ink bench) | 11,077,231; 13,774,077 | 11,075,456; 13,775,055 | 11,075,443; 13,770,929 | -0.02 % |
| `kern`, `bench_fpu`, `bench_loop`, `bench_kern`, `bench_mis`, `t_overlap`, `study/t081` | | the same | the same | 0 |
| AIBB CplxTest.CP | 7,523.6 | 7,151.9 | 7,152.1 | -4.9 % |
| **AIBB EmuTest; .000** | 3,455.5; 3,971.3 | 3,517.6; 3,988.6 | 3,498.4; 4,003.0 | **+1.24; +0.80 %** |
| the other 19 of AIBB (FMath, FMatrix, FTrace, Savage, TranTest, Sort ...) | | | | 0 to -0.02 % |
| Masagin cb64ee6 at +0, the picture at 291.25 s (run on this PC) | 7,986,983 | not run | 7,884,545 | -1.3 % |
| ... c31395e, with an instruction put between its two branches | 8,020,280 | not run | 7,989,196 | -0.4 % |
| mpega, wrong conditional branches in 1000 instructions (trace, `study/model/brupd.py`; not run) | 21.6 | 14.7 | 14.2 | (-34 %) |

Spread of the three places now: squares 0.5 %, wheel 0.2 % (second pictures; before 21 % and 3.7 %).

The mpega row is an upper bound: the model takes every two branches with at most one instruction between them for neighbours, in every round. It also gives Dhrystone 6.3 before and 3.2 now, and the simulation of
Dhrystone does not change by a clock.

**Masagin's 8,988,481 clocks are not main's.** Their simulator is 0547e19, before T081; the same program run on it gives exactly that number again. main has T081's change of this place and the other work since, and needs
7,986,983. So most of what they found was gone before T084 (not traced which part is T081's). The instruction between the two branches costs clocks now, on main 0.4 % and with T084 1.3 %: it can go.

**EmuTest is slower.** Three of its branches (33578, 33648, 336fe) go the other way every time with the same history of taken branches. A two-bit counter that learns goes 1, 2, 1, 2 and is wrong every time; the counters that were
stuck at 1 were wrong every second time: 677 wrong branches instead of 577 in 59 rounds. That is what this kind of table does with such a branch, not a fault of the change; only outcomes of branches in the history would help.

| Acceptance | Result (VM, 0c9d5b2) |
|---|---|
| `tb/run_tests.sh`, two pipes; one pipe | **ALL PASSED**, 736 runs; **ALL PASSED**, 736 runs (`t_brpair` in them) |
| `tb/run_rand.sh 1 200`, two pipes; one pipe | RAND PASS, 200 in step, 843,926 instructions; RAND PASS, 200 in step, 838,764 |
| `tb/run_unit.sh fetch`, `snoop`, PIPES=1 and 2; `tb/lint.sh`; `tb/build_decode.sh` | PASS, all four; LINT PASS; DECODE PASS |
| `t_brpair` fails before the change | yes, tests 2 and 5 |
| Squares and wheel at +0 close to +16 | yes: 0.4 % better, 0.03 % |
| Nothing of the list slower | yes; AIBB EmuTest, not on the list, +1.24 and +0.80 % |
| LUTs, timing at 8.815 ns | two pipes 29,321 LUTs (+94), WNS +0.146: **under the gate's 0.2**, so compared as below; one pipe 24,925 (+42), +0.361 |

**Timing against main.** `gate_t084.sh` failed on one path inside the FPU, which T084 does not touch. So main and t084 were fitted with the same three placement settings, the rule set before the
figures: the middle WNS at most 0.1 ns below main's, none of T084's own paths under 0.3 ns. It holds, and WNS of one fit says little: placement alone moves it by 0.4 ns.

| WNS (ns), two pipes / LUTs | default | ExtraNetDelay_high | AltSpreadLogic_high | middle |
|---|---:|---:|---:|---:|
| main (504ffc3) | +0.426 / 29,227 | +0.193 / 29,231 | +0.050 / 29,252 | +0.193 |
| t084 | +0.146 / 29,321 | +0.042 / 29,333 | +0.516 / 29,342 | +0.146 |

None of T084's own paths is among the 400 worst of a fit (the 400th has +0.97 ns or more).

**Not checked:** the corpus; Kickstart; the converted core for Quartus; `slowack` 28 (the board's memory); mpega in simulation (a third-party program, only its trace); the board.
