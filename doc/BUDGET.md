# Resource and timing budget

Marks: (M) measured, (P) published, (E) estimated with the range given.

## 1. The device and what is left for the CPU

XC7A100T-2: 63,400 LUTs (of which at most 19,000 as distributed RAM), 15,850 slices, 135 block RAM tiles, 240 DSP.

| | Today's image `qs1` (M, `~/build_vm/qs1/util_hier.rpt`) | Of that the CPU | Rest of the design | Image with the skeleton core (M, T025) | Of that the CPU |
|---|---:|---:|---:|---:|---:|
| LUTs | 53,317 (84.1 %) | 34,600 | 18,700 | 37,054 (58.4 %) | 18,328 |
| Slices | 97.4 % | | | 13,406 (84.6 %) | |
| Block RAM tiles | 103 | 34.5 | 68.5 | 113.5 (84.1 %) | 45 |
| DSP | 69 | 20 | 49 | 62 | 17 |

The skeleton lacks about 7,100 LUTs (task T012 lists them), so its image is emptier than the final one.

Slices are the hard limit. An image with 56,349 LUTs used 99.7 % of the slices and still routed (M, project note
`lutsave-branch`); nothing larger has been built. **Budget for the CPU: 37,000 LUTs at most, 66 block RAM
tiles.** Above 36,000 LUTs the fit warning of the project applies and Paul is told before the merge.

## 2. LUTs per module (E, from the measured modules named; `fetch` is measured)

| Module | `PIPES=1` | `PIPES=2` | Basis |
|---|---:|---:|---|
| FPU with `fpif` (53-bit mantissa) | 5,200 | 5,200 | M 4,619 for `ap68080_fpu` out of context (T026) and 570 for `fpif` in an image (`~/build_vm/s2_v5/deep/util_hier14.rpt`); the 80-bit unit: 9,464. T072 (`FTRANS_HW=1`) adds 200 (M, `syn/gate_t072.sh`). T036 adds about 300 (E: yosys counts 5,695 before and 6,126 after for `ap68080_fpu`, at 0.8 of which Vivado ends) |
| divide (`ap68080_div`) | 300 | 300 | M T065, fit of the core with two pipes: 272 LUTs, one block RAM of 18 Kbit, 22 DSP. The iterative one before: 832 (M, image p2b) |
| `alu_slow` | 800 | 800 | M today 818 |
| `exec`: ALU per pipe, forwarding, flags, branch | 1,130 | 2,350 | M T011: 1,130 / 2,346 (one ALU 353) |
| `commit`: frames, control registers, interrupts, trace | 3,000 | 3,200 | E from today's backend (3,900) less what moves to `exec`. So far 98 (M T011, one pipe): register write and redirect only |
| bit fields and the compare of CAS, CAS2, CHK2 | (1,000) | (1,000) | E T016, yosys: `ap68080_bf` 680, compare 350. In the line above: today's backend has them |
| register files | 580 | 1,100 | M T011: 340 / 858 low file, 237 wide file |
| `fetch`: I-cache control, window, BTC, gshare, return stack, predecode | 2,700 | 3,100 | **M T010, placed and routed alone: 2,731 / 3,103** (estimate was 2,900 / 3,400) |
| `decode`, `useq`, `issue` | 3,300 | 4,500 | M T012, one pipe: `decode` 1,569, `issue` with the microcode sequencer 1,720 |
| `agen` with the window of 16 groups | 970 | 1,290 | M T011: 968 / 1,294, of that the window 306 / 566 |
| `dcache`, store buffer, cache modes, `biu` | 3,400 | 3,800 | M today's `dmu` 5,600 with ATC and table walk (about 2,000). So far 968 / 966 (M T011: write-through, no cache modes, no snoop); the estimate stays until T020 |
| AMMX, complete 64-bit list | 2,500 | 2,500 | M today's subset 2,000; 1,870 in the skeleton (T012); E T032, complete: 2,200 to 2,350 (yosys 3,093 against 2,454 before, which Vivado made 1,704), 90 of it the register files that were 2 block RAMs |
| Bank prefix, B and E registers, 64-bit integer forms | 500 | 500 | E |
| Snoop queue | 200 | 200 | M today |
| Not accounted (5 %) | 1,600 | 1,800 | |
| **Sum** | **26,800** | **31,300** | range 24,000 to 30,000 / 28,000 to 35,000 |
| Image (rest 18,700) | 45,500 (72 %) | 50,000 (79 %) | today 53,317 |

**The second pipe, measured** (M T060, `ad11333`). The core alone at 8.815 ns: 28,792 LUTs with `PIPES=2`, 24,547 with one, so **+4,245** (first gate: +6,008); 50.5 block RAMs; WNS +0.218 /
+0.498 ns. The first image with two pipes (p2b): 47,181 LUTs, 15,082 slices (95.2 %), 117 block RAM tiles, 66 DSP, every clock met (CPU +0.184 ns). Of that the CPU 28,170 LUTs, 50.5 tiles,
21 DSP: `fetch` 4,140, `decode` with `issue` 5,476, `agen` 1,814, `exec` 1,950, `commit` 536, `dcache` with `biu` 1,774, registers 652, FPU with `fpif` 6,113, `muldiv` 832,
`slow` 398, AMMX 2,406, bit fields 748. `syn/budget.json` has the ceilings for two pipes, from this image. `FUSE=1` (T061) adds 104 LUTs to the core alone, 28,783 -> 28,887 (M).
FDIV and FSQRT in 21 and 24 clocks (T067) add 77 LUTs, 63 flip-flops, one block RAM and 6 DSP blocks to the core with one pipe, 24,116 -> 24,193 (M, both with T065). With two pipes 28,372 LUTs, 52 block RAMs,
45 DSP, WNS +0.467 ns at 8.815 ns; the FPU with `fpif` 6,457 of its 6,600, so it is the module with the least room. T079 to T081 bring it to 6,905 (`syn/gate_t081.sh`); its ceiling is 7,300 since then.

What the requested items cost on top of this, and why they are not in the sum:

| Item | LUTs | Basis |
|---|---:|---|
| Third pipe: register file 2,036 to 7,226, third decoder, ALU, forwarding | +6,500 to +8,000 | M E3, E4, E6 |
| 32 instruction bytes per clock instead of 16 | +2,300 | M E6: 2,329 to 4,662 |
| MMU (not requested) | +2,000 | M today |
| 80-bit FPU instead of the 64-bit one (dropped: decision D6) | +4,800 | M T026: 9,464 against 4,619; 16 DSP against 9 |

With three pipes the CPU would be about 38,500 LUTs and the image about 57,200 of 63,400: more than the largest image
built, whose 56,349 LUTs filled 99.7 % of the slices. The clock rules it out before that (E6).

## 3. Block RAM (tiles of 36 Kbit)

| Use | Tiles | Basis |
|---|---:|---|
| Decoder attribute ROM, microcode, FPU constants, other (today's CPU without its caches) | 14.5 | M |
| I-cache 32 KB with predecode bits and tags | 12 | M T010: 8 data + 1 predecode + 1.5 tags; T021: 1.5 for the copy of the tags that stores read; T022: 1.5 more for the chipset's writes, not in the sums below |
| BTC 1024 x 4 | 4 | M T010, E7 |
| Direction table (the return stacks are LUT RAM) | 0.5 | M T010 |
| D-cache 64 KB with tags | 18 | M E5/E10 |
| D-cache 128 KB with tags | 34 | M E5 |
| **Sum with 64 KB** | **49** | 17 tiles free |
| **Sum with 128 KB** | **65** | 1 tile free of 66 |

128 KB fits, with nothing left for anything else in the design. It removes under 3 % of the data misses of the
64 KB cache on the traces (M, `study/results/cache.txt`). Default 64 KB; decision D2 in `FEASIBILITY.md`.

In the image (M, T025) the CPU has 45 tiles and the rest 68.5: 113.5 of 135, 21.5 free. With T014's decoder 43: 111.5, 23.5 free; the table below is two tiles too high since then.

| Then | CPU | Image | Free of 135 |
|---|---:|---:|---:|
| Skeleton as built, 64 KB D-cache | 45 | 113.5 | 21.5 |
| The whole budget above, 64 KB | 47.5 | 116 | 19 |
| Skeleton with 128 KB (T047, +16) | 61 | 129.5 | 5.5 |
| The whole budget above, 128 KB | 63.5 | 132 | 3 |
| **Two pipes, 64 KB, built** (M, p2b) | 50.5 | 117 | 18 |

So 128 KB fits by count and leaves 3 to 5.5 tiles, too few for an ILA with wide probes (T041) or a chipset extension; whether it
places in time at 96 to 98 % block RAM is not measured. T072 (`FTRANS_HW=1`, the default) needs 3 more (M); only the last row has them, and the second pipe's
ports: the decoder's ROM is 7 RAMB36 + 1 RAMB18 and the microcode's 4 RAMB36. The divide's table (T067) is 1 more, in no row.

DSP: 45 in the core (M, T067), 6 of them FDIV and FSQRT. 240 available. Not a limit.

## 4. Timing

Target clock `clk_114`: 113.44 MHz, 8.815 ns.

What an out-of-context margin is worth: today's core has +2.0 to +2.4 ns out of context at 17.63 ns and +0.06 ns
in the image (M, AP68040 `doc/XILINX.md`). The image costs 11 to 13 % of the period. At 8.815 ns that is 1.0 to
1.2 ns.

| Measured (out of context, 8.815 ns) | Margin |
|---|---:|
| Whole AP68040 as it is | fails; best 12.86 ns (77.8 MHz) (E9) |
| AP68040's FPU alone | fails; best 10.28 ns (97 MHz) (E8) |
| The 53-bit FPU alone (T026) | +1.35 ns; in a shell of registers +0.94, in a region 90 % full +0.80 |
| The 53-bit FPU in the shell, asked for 7.3 ns (T026) | meets it by 0.26: 7.04 ns, +1.78 ns against 8.815 |
| Joined trial, one pipe (E10) | +0.59 to +0.95 ns |
| Joined trial, two pipes (E10) | +0.15 to +0.50 ns |
| Joined trial, two pipes, device filled to 90 % LUTs, 96 % slices (E11) | +0.28 ns |
| Joined trial, two pipes at 11.75 ns (E10 / E11) | +2.10 / +1.15 ns |
| Back end RR to WB, one pipe (T011) | +0.62 ns; at a constraint of 7.315 ns +0.32, so it reaches 6.99 ns (+1.82 ns) |
| Back end, one pipe, in a region filled to 90 % (T011) | +0.38 ns |
| Back end, two pipes (T011) | +0.18 ns; at a constraint of 7.315 ns -0.44, so it reaches 7.76 ns (+1.06 ns) |
| **Skeleton core, one pipe** (T012 final, 18,336 LUTs) | +0.59 ns; fitted for 7.315 ns it reaches 7.39 ns (**+1.43 ns**; the gate asks +1.0) |
| **... in a full device**, 13 filler blocks (42,276 LUTs) | +0.41 ns; fitted for 7.815 ns it reaches 7.80 ns (**+1.01 ns**; the gate asks +0.5) |
| The same with T014's complete decoder (42,241 LUTs) | fitted for 7.815 ns it reaches 7.36 ns (**+1.46 ns**); the core alone 7.05 ns (+1.76) |
| **... in a dense device**, 19 filler blocks (56,779 LUTs, 90 %) | +0.42 ns; fitted for 7.815 ns it reaches 7.83 ns (**+0.99 ns**) |
| **Skeleton in the real image** (T025, 37,054 LUTs, 84.6 % slices) | **+0.18 ns** at the real constraint of 8.815 ns, not a reach figure; worst path in `decode` |
| Instruction window with three decoders (E6) | -1.85 ns |
| Fetch unit, one pipe (T010) | +1.39 ns; fitted for 7.315 ns it reaches 6.52 ns (+2.29 ns) |
| Fetch unit, two pipes (T010) | +0.20 ns; at a constraint of 7.315 ns -0.40, so it reaches 7.72 ns (+1.10 ns) |

The joined trial is a 5,800-LUT skeleton: fetch window, register file, address add, 64 KB cache, two ALUs with
forwarding, no decoder ROM, no microcode, no exceptions. A real core is six times larger and its control paths
are longer. So: **the trial shows that the loops can close at 8.815 ns; it does not show that the core will.**
Its margins are below the 1.0 ns the image is known to cost.

**The gate (T012, 2026-12-24): passed, the clock is 113.44 MHz.** The skeleton core has all units, ROMs and caches, but no
exceptions, cache modes or 64-bit accesses (about 7,100 LUTs, task T012 lists them). A margin counts as period + |WNS| at the
tightest constraint tried, because Vivado stops improving a path that meets its period. The filler runs on the slow clock: it
stands for the crowding, not for the missing parts' own paths.

Rules for every module (the gates of the task files use them):

| Fit | Must reach |
|---|---|
| A module alone, out of context | it meets 7.3 ns (+1.5 ns at 8.815 ns); ask for 7.3 ns, because Vivado stops improving a path that meets its period |
| The whole core out of context | +1.0 ns at 8.815 ns |
| The image | WNS >= 0 on every clock, and no path of the CPU among the 10 worst of another clock domain |
| Logic levels on any path of the core | 9 at most, the FPU included: every LUT is one level, a carry chain is one level however long. The report's "Logic Levels" counts every CARRY4 of a chain (0.1 ns each): the FPU's worst path at 7.3 ns is 24 there and 9 here (7 LUTs, 2 chains) |

The loops that set the clock, in order of margin (M): window shift in D1 (76 % of the delay is routing),
flags to branch redirect in EX, D-cache tag compare to load data, register file read. Every one of these ends
in a register by design (`ARCHITECTURE.md` section 3).

## 5. Clock choices

The design's MMCM runs its VCO at 1134.375 MHz. Outputs that exist without changing any other clock:

| Divide | MHz | Period | Relation to `clk_114` | Bus port |
|---:|---:|---:|---|---|
| 10 | 113.44 | 8.815 | same clock | synchronous, no extra logic |
| 12 | 94.53 | 10.578 | 5 : 6 | request/acknowledge through synchronisers; +2 to 3 clocks per cache miss |
| 13 | 87.26 | 11.460 | 10 : 13 | same |
| 14 | 81.03 | 12.341 | 5 : 7 | same |
| 20 | 56.72 | 17.630 | 1 : 2 | today's ratio logic (`cpu_r2.xdc`) |

85.08 MHz (3 x 28.36) is not a divide of this VCO.

Expected speed (model; 1.00 = today's core with single issue at 56.7 MHz; today's shipping core with dual issue
is 1.13 on Dhrystone, M). Columns: Dhrystone / mpega / Ink C / Whetstone.

| Configuration | Speed | |
|---|---|---|
| One pipe at 113.44 MHz, no fusing | 1.90 / 2.68 / 2.41 / 2.03 | first target (row C1; Ink and Whetstone from E12: three-clock cache, FPU on the full clock) |
| Two pipes at 113.44 MHz, fusing | 2.21 / 2.89 / 2.72 / 2.07 | **ships** (T062 passed, row C3, same remark) |
| Two pipes at 94.53 MHz, fusing | 1.84 / 2.4 / 2.27 / 1.72 | E: scaled by the clock |
| One pipe at 94.53 MHz, no fusing | 1.58 / 2.2 / 2.01 / 1.69 | E: scaled by the clock |

One pipe at 113.44 MHz beats two pipes at 94.53 MHz everywhere and is 4,600 LUTs smaller. That fixes the order
of the plan: the clock first, the second pipe after.

**Speed of the skeleton** (E13, `study/model/skeleton.py`, 64 KB D-cache, the clocks of ARCHITECTURE.md section 3; same reference):

| | Dhrystone | mpega | Ink C | Ink AMMX | Whetstone |
|---|---:|---:|---:|---:|---:|
| Planned pipeline (14 stages, 64 KB) | 1.85 | 2.63 | 2.41 | 2.16 | 2.02 |
| As built in T012: every unit holds the pipeline | 1.79 | 1.64 | 1.81 | 1.69 | 1.45 |
| Units overlapped (T028), FPU as planned: the plan | 1.80 | 3.13 | 2.03 | 1.94 | 2.00 |
| T028 with the clocks measured by `t_overlap`, FPU as planned | 1.84 | 3.07 | 2.45 | 2.03 | 2.02 |
| T028 as it is: the FPU still holds the pipeline | 1.84 | 3.07 | 2.42 | 1.94 | 1.48 |
| T029, with the FPU's clocks measured by `t_overlap` | 1.84 | 3.07 | 2.72 | 2.02 | 1.71 |
| the same, FDIV and FSQRT in 38 clocks instead of 71 | 1.84 | 3.07 | 2.72 | 2.02 | 1.88 |
| the same, FPU stores in 2 to 4 clocks instead of 17 to 25 | 1.84 | 3.07 | 2.72 | 2.09 | 1.82 |

On Whetstone these rows are too good. The same image takes 830,729 clocks on today's core and 1,116,526 on this one: 1.49 times as fast at twice the clock, after 0.99 with T018. The rows
before T029 counted a divide as if nobody waited for its result and a store as 5 clocks.

The two clocks more per wrong prediction and the later decoder redirect cost at most 1 %. The waiting for units is the loss.
The T028 rows also know the AMMX registers a uop waits for (without that mpega would be 3.24).
Not in the model: replays other than cache misses, microcode jumps, MOVEM.

mpega gains more than Dhrystone because of the caches (64-byte lines), not the pipeline. The model is within
-7 to +11 % of the real core on Dhrystone, Whetstone and mpega, and 17 to 26 % too optimistic on Ink
(`study/README.md`, E1), so read these as +-10 %.

## Units synthesised for area

`syn/area_trial.sh`, the core alone (two pipes, `FUSE=1`, 8.815 ns, `opt_design` ExploreArea), 26 December 2026. All three logs clean.

| Synthesised for area | LUTs | Slices | Slack, ns | FPU | AMMX | Bit fields | Divide |
|---|---:|---:|---:|---:|---:|---:|---:|
| nothing (images up to p5a) | 27,997 | 8,603 | +0.428 | 5,767 | 2,459 | 850 | 283 |
| AMMX, bit fields, divide | 27,324 | 8,488 | +0.192 | 5,647 | 2,318 | 667 | 156 |
| the same and the FPU | 27,045 | 8,471 | +0.012 | 4,630 | 2,318 | 670 | 155 |

The images take the second row (`area_blocks.xdc` of the Minimig). The worst paths of the last two are in the fetch unit and the D-cache, not in these
units, so part of the lost slack is placement; one fit each does not tell how much. The FPU: again after T068, which changes it.
