# Resource and timing budget

Marks: (M) measured, (P) published, (E) estimated with the range given.

## 1. The device and what is left for the CPU

XC7A100T-2: 63,400 LUTs (of which at most 19,000 as distributed RAM), 15,850 slices, 135 block RAM tiles, 240 DSP.

| | Today's image `qs1` (M, `~/build_vm/qs1/util_hier.rpt`) | Of that the CPU | Rest of the design |
|---|---:|---:|---:|
| LUTs | 53,317 (84.1 %) | 34,600 | 18,700 |
| Slices | 97.4 % | | |
| Block RAM tiles | 103 | 34.5 | 68.5 |
| DSP | 69 | 20 | 49 |

Slices are the hard limit. An image with 56,349 LUTs used 99.7 % of the slices and still routed (M, project note
`lutsave-branch`); nothing larger has been built. **Budget for the CPU: 37,000 LUTs at most, 66 block RAM
tiles.** Above 36,000 LUTs the fit warning of the project applies and Paul is told before the merge.

## 2. LUTs per module (E, from the measured modules named; `fetch` is measured)

| Module | `PIPES=1` | `PIPES=2` | Basis |
|---|---:|---:|---|
| FPU with `fpif` (53-bit mantissa) | 9,100 | 9,100 | E: 10,400 for the 80-bit unit (M 8,700 to 10,200 by build) less 1,311 (M with yosys, area only, superproject `findings/ap68060/evaluation.md`) |
| `muldiv` | 950 | 950 | M today |
| `alu_slow` | 800 | 800 | M today 818 |
| `exec`: ALU per pipe, forwarding, flags, branch | 1,130 | 2,350 | M T011: 1,130 / 2,346 (one ALU 353) |
| `commit`: frames, control registers, interrupts, trace | 3,000 | 3,200 | E from today's backend (3,900) less what moves to `exec`. So far 98 (M T011, one pipe): register write and redirect only |
| register files | 580 | 1,100 | M T011: 340 / 858 low file, 237 wide file |
| `fetch`: I-cache control, window, BTC, gshare, return stack, predecode | 2,700 | 3,100 | **M T010, placed and routed alone: 2,731 / 3,103** (estimate was 2,900 / 3,400) |
| `decode`, `useq`, `issue` | 3,300 | 4,500 | M today: decoder 1,300, microcode sequencer 1,800 |
| `agen` with the window of 16 groups | 970 | 1,290 | M T011: 968 / 1,294, of that the window 306 / 566 |
| `dcache`, store buffer, cache modes, `biu` | 3,400 | 3,800 | M today's `dmu` 5,600 with ATC and table walk (about 2,000). So far 968 / 966 (M T011: write-through, no cache modes, no snoop); the estimate stays until T020 |
| AMMX, complete 64-bit list | 2,500 | 2,500 | M today's subset 2,000 |
| Bank prefix, B and E registers, 64-bit integer forms | 500 | 500 | E |
| Snoop queue | 200 | 200 | M today |
| Not accounted (5 %) | 1,600 | 1,800 | |
| **Sum** | **30,700** | **35,200** | range 28,000 to 34,000 / 32,000 to 39,000 |
| Image (rest 18,700) | 49,400 (78 %) | 53,900 (85 %) | today 53,317 |

What the requested items cost on top of this, and why they are not in the sum:

| Item | LUTs | Basis |
|---|---:|---|
| Third pipe: register file 2,036 to 7,226, third decoder, ALU, forwarding | +6,500 to +8,000 | M E3, E4, E6 |
| 32 instruction bytes per clock instead of 16 | +2,300 | M E6: 2,329 to 4,662 |
| MMU (not requested) | +2,000 | M today |
| 80-bit FPU instead of the 64-bit one (dropped: decision D6) | +1,300 | M with yosys, superproject `findings/ap68060/evaluation.md` |

With three pipes the CPU would be about 42,400 LUTs and the image about 61,100 of 63,400: it does not fit (56,349 already filled 99.7 % of the slices).

## 3. Block RAM (tiles of 36 Kbit)

| Use | Tiles | Basis |
|---|---:|---|
| Decoder attribute ROM, microcode, FPU constants, other (today's CPU without its caches) | 14.5 | M |
| I-cache 32 KB with predecode bits and tags | 10.5 | M T010: 8 data + 1 predecode + 1.5 tags |
| BTC 1024 x 4 | 4 | M T010, E7 |
| Direction table (the return stacks are LUT RAM) | 0.5 | M T010 |
| D-cache 64 KB with tags | 18 | M E5/E10 |
| D-cache 128 KB with tags | 34 | M E5 |
| **Sum with 64 KB** | **47.5** | 18.5 tiles free |
| **Sum with 128 KB** | **63.5** | 2.5 tiles free of 66 |

128 KB fits, with nothing left for anything else in the design. It removes under 3 % of the data misses of the
64 KB cache on the traces (M, `study/results/cache.txt`). Default 64 KB; decision D2 in `FEASIBILITY.md`.

DSP: 20 today (multiplier, FPU); AMMX multiplies add 8 to 16. 240 available. Not a limit.

## 4. Timing

Target clock `clk_114`: 113.44 MHz, 8.815 ns.

What an out-of-context margin is worth: today's core has +2.0 to +2.4 ns out of context at 17.63 ns and +0.06 ns
in the image (M, AP68040 `doc/XILINX.md`). The image costs 11 to 13 % of the period. At 8.815 ns that is 1.0 to
1.2 ns.

| Measured (out of context, 8.815 ns) | Margin |
|---|---:|
| Whole AP68040 as it is | fails; best 12.86 ns (77.8 MHz) (E9) |
| AP68040's FPU alone | fails; best 10.28 ns (97 MHz) (E8) |
| Joined trial, one pipe (E10) | +0.59 to +0.95 ns |
| Joined trial, two pipes (E10) | +0.15 to +0.50 ns |
| Joined trial, two pipes, device filled to 90 % LUTs, 96 % slices (E11) | +0.28 ns |
| Joined trial, two pipes at 11.75 ns (E10 / E11) | +2.10 / +1.15 ns |
| Back end RR to WB, one pipe (T011) | +0.62 ns; at a constraint of 7.315 ns +0.32, so it reaches 6.99 ns (+1.82 ns) |
| Back end, one pipe, in a region filled to 90 % (T011) | +0.38 ns |
| Back end, two pipes (T011) | +0.18 ns; at a constraint of 7.315 ns -0.44, so it reaches 7.76 ns (+1.06 ns) |
| Instruction window with three decoders (E6) | -1.85 ns |
| Fetch unit, one pipe (T010) | +1.39 ns; fitted for 7.315 ns it reaches 6.52 ns (+2.29 ns) |
| Fetch unit, two pipes (T010) | +0.20 ns; at a constraint of 7.315 ns -0.40, so it reaches 7.72 ns (+1.10 ns) |

The joined trial is a 5,800-LUT skeleton: fetch window, register file, address add, 64 KB cache, two ALUs with
forwarding, no decoder ROM, no microcode, no exceptions. A real core is six times larger and its control paths
are longer. So: **the trial shows that the loops can close at 8.815 ns; it does not show that the core will.**
Its margins are below the 1.0 ns the image is known to cost. Task T012 decides with the real skeleton.

Rules for every module (the gates of the task files use them):

| Fit | Must reach |
|---|---|
| A module alone, out of context | +1.5 ns at 8.815 ns (it meets 7.3 ns) |
| The whole core out of context | +1.0 ns at 8.815 ns |
| The image | WNS >= 0 on every clock, and no path of the CPU among the 10 worst of another clock domain |
| Logic levels on any path of the core | 9 at most (LUT + carry chain counted as the report counts them), the FPU included |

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
| Two pipes at 113.44 MHz, fusing | 2.21 / 2.89 / 2.72 / 2.07 | if T062 passes (row C3, same remark) |
| Two pipes at 94.53 MHz, fusing | 1.84 / 2.4 / 2.27 / 1.72 | E: scaled by the clock |
| One pipe at 94.53 MHz, no fusing | 1.58 / 2.2 / 2.01 / 1.69 | E: scaled by the clock |

One pipe at 113.44 MHz beats two pipes at 94.53 MHz everywhere and is 4,600 LUTs smaller. That fixes the order
of the plan: the clock first, the second pipe after.

mpega gains more than Dhrystone because of the caches (64-byte lines), not the pipeline. The model is within
-7 to +11 % of the real core on Dhrystone, Whetstone and mpega, and 17 to 26 % too optimistic on Ink
(`study/README.md`, E1), so read these as +-10 %.
