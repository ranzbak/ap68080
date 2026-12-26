# Study: the experiments behind the plan

Every claim in `doc/` that carries a number points here. Each experiment: what was asked, the pass mark set
**before** the run, method, result, conclusion, how to run it again. Failed and useless ones are kept.

Marks: (M) measured here, (P) published, (E) estimated.

## How to run

Model (local, seconds to minutes, Python 3 only):

```
cd study/model
DM=10 python3 pipe.py  <trace> ...      # E1: validation against the AP68040's own clocks
python3 sweep.py <trace> ...            # E2
python3 pred.py  <trace> ...            # E2b
python3 cache.py <trace> ...            # E2c
python3 way.py   <trace> ...            # E2d
```

Traces are not in the repository (400 MB). To make them: take `rtl tb tools` of the AP68040 (branch queue12),
append `study/trace/trace_hook.sv` before the `endmodule` of `tb/tb_ap68040.sv`, `mkdir tb/build`, build with
`tb/build_sim.sh` and the defines `AP_DUAL=0 AP_BTIC=1 AP_SB=4 AP_SBLO=8'h00 AP_FPU_PIPE=0 AP_LOOP_PRED=0
AP_EARLY_RES=0 AP_SKID=0 AP_DC1_ATC=1 AP_S1C=3'b011 AP_RSTINV=1`, run a program with
`+utrace=<file> +utskip=<uops> +utmax=<uops>`. One line per committed micro-operation; the fields are listed at
the top of `trace_hook.sv`. Traces used: Dhrystone (600k uops), Whetstone (139k), mpega.library decoding an MP3
(1M after 6M skipped), the Ink demo in C (800k) and with AMMX (661k).

Fits (Vivado 2023.2 on the rented VM only, never locally):

```
<superproject>/tools/cloud/hzsim.sh run <path to AP68080> study -- bash vm/run1.sh   # E3..E9, 26 fits, 10 min
... -- bash vm/run2.sh                                                               # E10, 8 fits
... -- bash vm/run3.sh                                                               # E11, 3 fits, 12 min
```

`vm/ooc.tcl <out> <top> <period> <threads> <files> [generics]` is one out-of-context fit; inputs and outputs of
the module are registered in the module itself, so the margin is that of the loop inside. Results:
`study/results/vm1.txt`, `vm2.txt`, `vm3.txt` (one line per fit: WNS, logic levels, LUTs, worst path). E9 needs
a copy of the AP68040's `rtl` in `study/ext/ap68040/rtl` (not committed).

## E1. Is the model good enough to compare designs?

- Pass mark: within 10 % of the AP68040's real clock count on every trace.
- Method: `pipe.py` replays a trace through a model of an in-order group pipeline with the AP68040's own
  parameters and compares with the clock stamps in the trace.
- Result (M, `results/validation.txt`): Dhrystone -3.2 %, Whetstone -7.2 %, mpega +10.6 %, Ink C -26.3 %,
  Ink AMMX -17.5 %.
- Conclusion: **passes for three traces, fails for Ink.** Ink's time is in multiplies, shifts and FPU steps
  whose stalls the model only knows as averages. Model results for Ink are indicative only. Relative results
  between two candidates are more reliable than absolute ones, because the same error is on both sides.
- Two mistakes found on the way (kept as a warning): counting the instruction length on the first micro-operation
  gave +184 %; leaving out the real cost of MUL, shifts and bit fields gave -27 % on Ink.

## E2. What is each requested feature worth?

- Pass mark for a feature: 5 % on at least two traces.
- Result (M on the model, `results/sweep.txt`; 1.00 = today's core, single issue, 56.7 MHz; Dhrystone / mpega /
  Ink C / Ink AMMX / Whetstone):

| Step | Result | Verdict |
|---|---|---|
| Clock 56.7 to 113.5 MHz with the deeper pipeline, one pipe | 1.90 / 2.68 / 2.11 / 2.11 / 1.30 | the main lever |
| + fused pairs | 0 to +4 % | small; behind a parameter |
| + second pipe | +1.5 to +14 % (Dhrystone 14, mpega 5, Ink 6 to 8) | pass |
| + third pipe (the request) | 0 to +3 % | **fail** |
| + two memory addresses per clock | 0 to +2.4 % | **fail** |
| + 32 instruction bytes per clock | 0.0 % | **useless** |
| Branch resolved in the clock of its compare | +1 to +10 % | pass on Dhrystone only; ideas I206 |
| Load data one clock later | -1 to -5 % | the price of a safer cache; taken |
| 16 KB caches with 16-byte lines instead of 64/32 KB with 64-byte lines | -29 % mpega, -26 % Ink C | the caches matter as much as the second pipe |
| FPU at the full clock | Whetstone 1.32 to 2.10, Ink +9 to +17 % | large; done by T026 (64-bit FPU, E12) |

- Group sizes with three slots allowed: 80 to 89 % of the clocks issue one instruction. Fused pairs are 1.7 to
  19 % of the instructions. **Clocks with six instructions: none in 2.7 million instructions.**
- Not covered: operating-system code, AIBB, games. The traces are five programs.

## E2b. Predictors (`results/pred.txt`)

Mispredicts found in execute per 1000 instructions (Dhrystone / mpega / Ink C / Ink AMMX / Whetstone):
today 9.4 / 16.2 / 2.4 / 0.6 / 0.8, plus 9.3 redirects found in decode on Dhrystone. The requested branch cache
(1024 x 4) with a 16-entry return stack removes the decode redirects. gshare with 4096 counters: 7.9 / 13.4 /
2.5 / 0.5 / 0.9. No return stack: 35.8 on Dhrystone. Bimodal instead of gshare: 75.4 on Whetstone.
Four ways against direct mapped: no difference on these small programs (the project measured 88 to 97 % hit rate
for 256 to 1024 entries during a Kickstart boot, which is the case that needs it).
Conclusion: the request is right; add gshare 4096.

## E2c. Cache sizes (`results/cache.txt`)

Data misses per 1000 instructions, 4 ways (Dhrystone / mpega / Ink C / Ink AMMX):

| Size, line | |
|---|---|
| 16 KB, 16 bytes (today) | 0.05 / 16.08 / 14.13 / 8.03 |
| 16 KB, 64 bytes | 0.02 / 4.95 / 3.69 / 2.56 |
| 32 KB, 64 bytes | 0.02 / 2.14 / 1.22 / 1.96 |
| 64 KB, 64 bytes | 0.02 / 1.36 / 0.92 / 1.92 |
| 128 KB, 64 bytes (the request) | 0.02 / 1.33 / 0.92 / 1.92 |

Instruction cache 32 KB with 64-byte lines: 0.04 / 0.28 / 0.19 / 0.09.
Conclusion: the 64-byte line is worth 3.5 times; 128 KB over 64 KB is worth under 3 % of the misses and costs
16 block RAM tiles. A miss costs more with a 64-byte line (estimated 700 ns against 458 ns); the sweep includes
that.

## E2d. The way of the next line (`model/way.py`, `results/way.txt`; T075)

- Question: what does one turn for all sets, moved by every fill, cost against a turn for each set and against LRU (which E2c assumed)?
- Result (M), data misses per 1000 instructions, 64 KB, copyback (all / set / LRU): mpega 1.82 / 1.49 / 1.36, Ink C 2.05 / 1.97 / 1.90, Ink AMMX 3.68 / 3.50 / 3.31, Dhrystone 0.02 in all three.
  Without lines for stores: mpega 1.08 / 0.85 / 0.84, Ink C 1.23 / 1.14 / 1.12. Instruction cache 32 KB: mpega 0.364 / 0.282 / 0.282, the others alike.
- The traces were made anew from the same programs: mpega the same million uops as in E2c, Ink from the same clock on but with other images (E2c has 0.92 and 1.92 for LRU).
- Conclusion: a turn for each set gets most of what LRU would give, in a RAM of 2 bits a set. An invalid way first gives nothing here: after the start no line is invalid.

## E3. Execute loop: ALUs, forwarding, flags, branch (`rtl/x_ex.sv`)

- Pass mark: +1.5 ns at 8.815 ns.
- Result (M): one pipe +1.40 ns; two +0.35; three +0.08. With the branch taken from registered flags
  (`CCSAME=0`): two +0.67, three +0.79.
- Conclusion: one pipe passes almost; two and three fail the mark. Registered flags help; they are the rule.

## E4. Register file from distributed RAM with a last-writer table (`rtl/x_rf.sv`)

- Pass mark: +1.5 ns and under 2,500 LUTs.
- Result (M, 32 bits wide): 2 writes 4 reads, 32 entries: +3.28 ns, 573 LUTs. 4W 8R 32 entries: +1.68, 2,036.
  4W 8R 64 entries: +0.13, 3,180. **6W 12R 64 entries: +0.63, 7,226.** 1W 3R, 32 entries x 64 bits: +4.28, 332.
- Conclusion: one and two pipes pass with 32 entries; the E registers go to a separate one-write file. Three
  pipes fail on size.

## E5. Data cache load path (`rtl/x_dc.sv`)

- Pass mark: +1.0 ns for the size chosen.
- Result (M): two clocks: 16 KB +0.85, 32 KB +0.71, 128 KB +0.50. Three clocks: 32 KB +1.54, 128 KB +1.08
  (+1.45 with the address add moved). Direct mapped 128 KB in two clocks: +1.15. Block RAM: 18 tiles for 64 KB,
  34 for 128 KB.
- Conclusion: three clocks. Size is not a timing question.

## E6. Instruction window (`rtl/x_ifq.sv`)

- Pass mark: +1.0 ns.
- Result (M): one decoder +1.76 ns, 1,466 LUTs. Two +0.37, 1,582. **Three -1.85, 2,329. Three with 32 bytes per
  clock -2.48, 4,662.**
- Conclusion: three decoders fail outright, with instruction lengths already predecoded. Two fail the mark and
  are the tightest loop of a two-pipe core.

## E7. Next-address loop with the branch cache (`rtl/x_btc.sv`)

- Result (M): 1024 x 4 in one clock +1.22 ns, in two clocks +2.21, direct mapped in one +1.87. 4 block RAM tiles.
- Conclusion: two clocks (one bubble per taken branch, in the model).

## E8. The AP68040's FPU alone

- Question: can the 80-bit FPU run at 113.44 MHz?
- Result (M): at a 10.0 ns constraint -0.28 ns: 97 MHz, 44 logic levels from the loop counter to the upper
  accumulator, 9,170 LUTs, 16 DSP.
- Conclusion: no. It runs on every second clock (17.63 ns available, 10.28 needed). A faster FPU means cutting
  its mantissa loop in two; superseded by the 64-bit FPU, T026.

## E9. The whole AP68040 pushed

- Result (M): constraint 12.0 ns, -0.86 ns: 77.8 MHz. Worst path: decoder attribute RAM to the fetch queue
  enable. (At the 16.667 ns constraint its own documentation reports 65.1 MHz.)
- Conclusion: the existing pipeline cannot be tuned to 113 MHz; a new one is needed (`doc/ORIGIN.md`).

## E10. Joined trial (`rtl/x_join.sv`)

- Question (from the coordinator): do the loops still close when they are connected and packed densely?
- Method: window, field registers, register file, address add, 64 KB three-clock cache, execute with hazard
  compare, write back, registered stall. Fitted free and inside a region sized for 85 % and 95 % LUT use.
- Pass mark: +1.0 ns.
- Result (M, `results/vm2.txt`): one pipe +0.79 free, +0.95 / +0.59 dense (2,980 LUTs). Two pipes +0.50 free,
  +0.15 / +0.37 dense (5,800 LUTs); worst path window to window, 76 % routing. Two pipes at 11.75 ns: +2.10.
- Conclusion: **every 8.815 ns variant fails the mark.** The loops close, with less margin than the image is
  known to cost (1.0 to 1.2 ns, `doc/BUDGET.md` section 4).

## E11. The same in a full device (`rtl/x_full.sv`)

- Method: the two-pipe trial on the fast clock, 15 or 17 one-pipe copies on an unrelated 17.63 ns clock as
  filler, to 80 % and 89.5 % LUTs (96.2 % of the slices, as the real image).
- Result (M, `results/vm3.txt`): +0.16 ns at 80 %, +0.28 ns at 89.5 %; at 11.75 ns +1.15 ns.
- Conclusion: a full device costs this small design 0.2 to 0.35 ns at 8.815 ns and about 1 ns of the margin at
  11.75 ns. Not a proof for a core of 32,000 LUTs. Task T012 repeats the measurement with the real skeleton.
- First attempt, kept as a lesson: nine two-pipe copies failed in placement, 29,792 LUTs of distributed RAM
  against 19,000 in the device. Register files in distributed RAM have their own ceiling.

## E12. A 64-bit FPU on the full clock (after decision D6)

- Question: what does an FPU at the full clock give the first target, one pipe?
- Method: `model/sweep.py` `cand()` with 113.5 MHz, load latency 5 (row C8's cache), `fpu_native` off and on.
- Result (M on the model; 1.00 = today's core, single issue; half clock / full clock):

| | Whetstone | Ink C | Ink AMMX |
|---|---:|---:|---:|
| One pipe, no fusing | 1.29 / 2.03 | 2.10 / 2.41 | 2.01 / 2.16 |
| Two pipes, fusing | 1.31 / 2.07 | 2.32 / 2.72 | 2.26 / 2.45 |

- The model takes today's clocks per FPU instruction. The new divide needs 67 clocks (T026), today's about 33, so code
  with many divides gains less than this. No 53-bit FPU was fitted: T026.

## E15. This core against a Vampire V4

- Question: how many clocks does a real 68080 need for a round of a known test, and what is missing here?

**The yardstick** (T064, 26 December 2026). Clocks a round. This core: e4c59db, `PIPES=2 FUSE=1`, before T068. Fill it again with `tb/run_yardstick.sh`, or `tb/run_yardstick.sh FMath.CP CplxTest.CP` for some rows
(its head says how to make the images; a name alone is 68020 code with "40 Math", `.CP` is "CP Math", `.000` 68000 code). Prefer the ratio of clocks; "speed" is this core at 113.44 MHz against a V4 at 99.26 MHz.

| Test | this core, simulated | this core, board (p5a) | V4 | this core / V4 | speed | V4 from | 68060/50 | this core on the 68060's code | / 68060 |
|---|---:|---:|---:|---:|---:|---|---:|---:|---:|
| SysInfo SPEED | 619 | 620 | 547 | 1.13 | 1.01x | A | missing | | |
| SysInfo MFLOPS | 401 | 403 | 52.5 | **7.65** | 0.15x | A | missing | | |
| xSysInfo Dhrystone | 540 | 536 | missing | | | | 608 (D) | 540 | 0.89 |
| AIBB IMath | 190 | 190 | 190 | 1.00 | 1.14x | B | 760 | 548 (board 559) | 0.72 |
| AIBB Dhrystone | 461 | not run | 527 | 0.88 | 1.31x | B | 558 | 469 | 0.84 |
| AIBB EmuTest | 3,848 | not run | 3,550 | 1.08 | 1.05x | B | 4,141 | 4,262 | 1.03 |
| AIBB InstTest | 4,509 | not run | 3,653 | 1.23 | 0.93x | B | 5,316 | 4,509 | 0.85 |
| AIBB Sort | 7,654,211 | not run | 9,719,269 | 0.79 | 1.45x | B | 11,430,833 | 7,589,629 | 0.66 |
| AIBB Matrix | 253,015 | not run | 272,980 | 0.93 | 1.23x | B | 559,725 | 414,912 | 0.74 |
| AIBB Sieve | 329,284 | not run | 253,849 | 1.30 | 0.88x | B | 511,372 | 425,688 | 0.83 |
| AIBB FMath | 1,013 | 1,013 | 314 | **3.23** | 0.35x | B | 566 | 1,013 | 1.79 |
| AIBB FMatrix | 514,898 (40 Math: 483,262) | 502,194 (40 Math) | 251,913 | **2.04** | 0.56x | B | 616,167 | 514,898 | 0.84 |
| AIBB CplxTest | 9,459 (40 Math: 11,540) | not run | 6,594 | 1.43 | 0.80x | B | 8,148 | 9,459 | 1.16 |
| AIBB FTrace | 38,704 (40 Math) | not run | 16,912 | 2.29, other code | 0.50x | B | 26,579 | other code | 1.46 |
| AIBB Savage | 1,623 (40 Math) | 1,611 (40 Math) | 741 | 2.19, other code | 0.52x | B | 1,090 | other code | 1.49 |
| AIBB TranTest | 11,238 (40 Math) | not run | 21,944 | 0.51, other code | 2.23x | B | 11,115 | other code | 1.01 |

- Every V4 and 68060 number is **published and converted**: a result in seconds, as an index or as a rate, times the clock, over the rounds. The core's are measured, in simulation (no wait states, no interrupts, no AmigaOS) or on the board.
- **A**: SysInfo 4.4 on a V4 at 99.26 MHz (screenshots Paul took from a review site, 25 December 2026; core version not shown): 181,468 "Dhrystones" (passes a second), 94.49 MFLOPS.
- **B**: a V4 Standalone at 85 MHz (its own title bar says so) runs all of AIBB 6.8, 68020 code, CP Math: youtube.com/watch?v=x6w5_oOQH3c, uploaded 21 April 2026, core version not shown. Indexes against the A600: IMath 420.27,
  Dhrystone 101.02, EmuTest 104.02, InstTest 108.37, Sort 103.88, Matrix 147.40, Sieve 111.06, FMath 979.24, FMatrix 216.98, CplxTest 172.25, FTrace 1,644.99, Savage 2,005.98, TranTest 439.19. The A600's seconds are in AIBB's
  data and in `tb/tools/aibb.py` (`MARK`); the times come out as the ones AIBB shows beside them. Check of the clock: IMath is 190 clocks here, 186 from Apollo's chart (85 MHz), 194 from A's V4.
- AIBB 6.5 (this core) and 6.8 (V4): its author states that 6.8 runs AIBB's original test code and adds detection of the 68060 (forum.amiga.org, topic 75211), and the indexes of the comparison machines on the
  screen are those of 6.5's data. The code itself was not compared.
- "Other code": with CP Math the program uses FATAN, FETOX, FLOGN, FASIN. The core has only FSIN, FCOS, FSINCOS and FTAN; the others trap to a library that is not on the bench, so these rows are AIBB's 40 Math, which computes
  them with its own routines. How the V4 does them is not known.
- **68060/50**: Blizzard 1260 with CyberPatcher, amiga.resource.cx/perf (index against an A1200; the other 68060/50 cards there: IMath the same, FMatrix 22 to 31, Savage 205 to 381, by memory and patches). It ran
  **68000 code**: IMath takes it 760 clocks, more than its 68020 code can need (derived: 12 MULS.L of 2 clocks, 5 DIVS.L of 38, about 75 others: under 300). The database does not say so; that the other integer tests ran the same
  code is an assumption. Its math is CP Math: without the patches Savage is 21 times slower, which only trapped instructions explain. **D**: xSysInfo's own reference, 82,300 passes a second.
- Not covered: Flops (V4 17.22 MFlops), BeachBall, MemTest and the graphics tests.

**What the table says** (for T070)

1. **MFLOPS, 7.6 times the V4's clocks**: 25 FNOP a pass, each waits for the FPU. T068 (in progress, I215).
2. **FMath, 3.2**: nearly all of its operations have an infinity or a NaN as operand, 10 to 12 clocks each in the state machine, one at a time (profile: 45 % FMOVE FPm,FPn, 43 of them a round). No task plans it; the end of I210
   has the idea (E: 60 to 100 LUTs). T068 does not reach it, and the 68060 is ahead too (1.8).
3. **FMatrix, 2.0** (and CplxTest, 1.4): 43 % of FMatrix is 38,400 FMOVE.D FPn,<ea> of 5.7 clocks: T068 (I214). Another 24 % is LEA (An,Dn.L*8),An, 5 clocks each: it waits for the index just computed; I208, not planned.
   In CplxTest stores of doubles are 10 % (T068); 17 % is a copy of 2,272 bytes with MOVE.B (An)+,(An)+, for which there is no task and no idea.
4. **FTrace 2.3 and Savage 2.2**, not the same code: FMOVEM, FP stores and FMOVE.L FPn,Dn (10 clocks) are 28 % of FTrace; T068 has the stores and FMOVEM. FBcc takes 12 clocks behind its compare: no task.
- Integer: Sieve (1.30), InstTest (1.23), SPEED (1.13) and EmuTest (1.08) are behind; T066 (EXG) is SPEED's, I208 a candidate for Sieve, not measured. IMath, Dhrystone, Matrix and Sort are level or ahead.

**Before the second pipe** (25 December 2026)

- V4: screenshots Paul took from a review site (25 December 2026; no V4 is at hand), a newer core, 99.26 MHz (SysInfo 4.4 shows it; AIBB's 132.8 MHz is a wrong guess of
  AIBB). SysInfo's "Dhrystones" are passes a second. AIBB's index is relative; the A4000-40's own time is in the AIBB file
  (IMath 2.274 s, index 41.28), so index 480.66 is 0.1953 s for 100,000 rounds.
- This core: `tb/tools/sysinfo.py`, `tb/tools/aibb.py` with the programs' own code, core 31305a3, one pipe, bench memory without
  waits, no interrupts, no AmigaOS. The AP68040 (queue12) runs the same images on its own bench, options of `tb_ap68040.sv`.

| Test (M) | V4 clocks | this core, 113.44 MHz | AP68040, 56.72 MHz | this core / AP68040 in time |
|---|---:|---:|---:|---:|
| SysInfo SPEED | 547 | 1,011 | 981 | 1.94x |
| SysInfo MFLOPS | 52.5 | 402 | 252 | 1.25x |
| AIBB IMath | 194 | 408 | 316 | 1.55x |
| AIBB Dhrystone | | 611 | 563 | 1.84x |
| AIBB Sieve | | 378,171 | 332,775 | 1.76x |
| AIBB Matrix | | 294,972 | 492,513 | 3.34x |
| AIBB FMath | | 1,314 | 552 | **0.84x: slower** |
| AIBB FMatrix | | 531,229 | 627,749 | 2.36x |
| AIBB CplxTest | | 13,290 | 10,894 | 1.64x |
| AIBB Savage | | 2,057 | 1,519 | 1.48x |
| AIBB TranTest | | 13,731 | 10,275 | 1.50x |

- Check against Apollo's own charts (P, apollo-computer.com/performance.php, seen 25 December 2026; they state 85 MHz): SysInfo 165 MIPS =
  538 clocks a pass, 81 MFLOPS = 52.5, AIBB 6.7 IMath index 430 = 186 clocks a round. The same clocks as from the screenshots (547, 52.5,
  194) within 4 %: the yardstick is sound, and the newer core is faster by its clock, not by more instructions per clock.

- What is missing (M on the model `pipe.py`, traces of the AP68040; it was 10 % too fast on IMath and right on SPEED for one pipe):

| Clocks a round | SPEED (V4 547) | IMath (V4 194) |
|---|---:|---:|
| One pipe | 1,015 | 365 (measured 408) |
| One pipe, divide in 18 clocks | 927 | 228 |
| Two pipes, fusing | 666 | 313 |
| Two pipes, divide in 18 | 618 | 203 |
| the same, EXG in one step | 538 | |
| the same, branch in the clock of its compare (I206) | 490 | |

- Conclusion: the two integer goals are within reach of two pipes with a faster divide and a one-step EXG. On IMath the divide alone is
  worth more than the second pipe. The MFLOPS loop is FNOP (I215).
- FMath was slower than on the AP68040 **not** because FDIV took 67 clocks, as this section first said. It divides by its loop counter, which starts at 0, so nearly all of its 84 FPU operations a round
  have an infinity or a NaN as operand; each goes through the state machine, one at a time (M, T067). T067's divide alone left it at 1,314; the shorter way behind the state machine made it 1,014,
  1.09 times as fast as the AP68040 (more: ideas I210). With T067 FMatrix takes 516,301, CplxTest 12,663, Savage 1,632, TranTest 11,324 (one pipe).
- Does the V4 have two pipes or three? The PRM (December 2026) says three from core 11350 on, the core's developer says the third
  comes in a future core. The measured 1.55 fits either.
- The first screenshot (SysInfo 4.3, 147,281 and 81.67 MFLOPS, no clock shown) fits a V4 at 85 MHz: 81 MFLOPS is what Apollo states for 85.
- **On the board** (Paul, 26 December 2026, image p5a, AIBB 6.5, code 68020, "40 Math"; index and time): IMath 560.57 (0.17 s; `tb/tools/aibb.py` said 190 clocks = 560, the V4 has 480.66), FMath 404.69 (0.18 s),
  FMatrix 145.26 (0.22 s), Savage 1,230.75 (0.57 s). With 68000 code and SC Math: IMath 190.53 (0.49 s). AIBB's A4000-40 has 41.28, 214.39, 19.13 and 246.41. These are the values before T068.
  SysInfo 4.4: 183,045 Dhrystones, 191.06 MIPS, 14.08 MFLOPS, chip RAM 3.62 times an A600 (`tb/tools/sysinfo.py` said 183,175 and 14.1; V4: 181,468, 189.42, 94.49, 172.94).

## What did not work

- A calibration that forces a known path through the fit (`THROUGH` in `ooc.tcl`): the cell filter matched
  nothing; not repeated, E10 and E11 answer the question better.
- yosys 0.33 cannot read the trial modules (unpacked array ports); only Verilator lint and Vivado saw them.

## What was not checked

- No run on a real 68080: every 68080 behaviour comes from documents, its speed from published results (E15).
- No trace of operating-system code or a game; of AIBB only IMath (E15).
- No timing of a whole new core in the real image: it does not exist yet. T012.
- The 53-bit FPU on the full clock was not built or fitted (T026).
- Nothing was built for Intel devices.
