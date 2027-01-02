# Feasibility: what can be built, what cannot, and what you must decide

For Paul. Marks: (M) measured in `study/`, (P) published, (E) estimated. Details and sources are in the files
named; this file only gives the outcome.

## 1. The answer

**The specification as written cannot be built on the XC7A100T. A 68080-compatible core that is clearly faster
than today's can.**

- **Three pipes and "6 instructions per clock": no.** The instruction window for three decoders misses 8.815 ns
  by 1.85 ns standing alone on an empty device (M). The register file for three pipes is 7,226 LUTs alone (M);
  the image would need about 57,200 of 63,400 LUTs (E), more than the largest ever built. And it would gain 0 to 3 % (M on the model). The real
  68080 does not have it either: its released cores have two pipes.
- **114 MHz: possible for one pipe, not shown; doubtful for two.** A trial of the critical loops joined together
  closes at 8.815 ns with +0.6 to +0.95 ns for one pipe and +0.15 to +0.5 ns for two (M). The real image is
  known to cost 1.0 to 1.2 ns of margin (M on today's core). So nothing here proves 114 MHz; the plan's third
  task measures it with a real skeleton before anything else is built on it. The real 68080 runs at 99.3 MHz
  on its own board (P).
- **100 % 68040 except the MMU and the FPU's precision, plus the 68080 additions: yes.** The FPU calculates in
  64 bits like the 68080 (your decision D6). The 68040 behaviour and the
  whole test set come from the AP68040. The exceptions are listed one by one in `ISA.md` section 6.
- **Full AMMX: yes for the 64-bit AMMX**, every documented instruction (`ISA.md` section 2). The 128-bit AMMX is
  in no released 68080; since 2 January 2027 this core has it behind `AMMX128`, default off (T087, `ISA.md` 3.2a).
- **Size:** one pipe is about 7,800 LUTs smaller than today's CPU, two pipes about 3,300 smaller (E, +-3,000).
  Two pipes put the image at about 50,000 LUTs, below today's 53,317; the largest ever built had 56,349 (99.7 % of the slices).
- **Speed to expect** (model, +-10 %; against today's shipping core): one pipe at 113.44 MHz about 1.7x on
  Dhrystone and more on code that misses the caches today (MP3 decoding 2.4 to 2.8x with the larger caches);
  two pipes about 1.95x on Dhrystone. Floating point: about 1.8x on Whetstone with
  the 64-bit FPU on the full clock (1.15x with the 80-bit FPU at half the clock).

What you lose against today's core: the MMU (Enforcer, MuForce, virtual memory), as you asked.

## 2. Your list, item by item

| You asked | The plan | Status | Why (evidence) |
|---|---|---|---|
| 128 KB data cache | 64 KB, 64-byte lines; 128 KB is a build parameter | changed (D2) | 128 KB fits with 2.5 block RAM tiles left in the whole design. It removes under 3 % of the misses of 64 KB (M, `study/README.md` E2c). The 64-byte line is what matters: 3.5 times fewer misses. |
| 32 KB instruction cache | 32 KB, 64-byte lines, lengths predecoded | as asked | |
| Pipeline as long as needed | 17 stages | as asked | `ARCHITECTURE.md` section 2 |
| Full AMMX | all documented 64-bit AMMX | as asked | `ISA.md` section 2 |
| 128-bit AMMX (part of "full") | built, `AMMX128`, default off | done later (T087) | section 4, row N4 |
| No MMU | none; behaves as a 68EC040 | as asked | `ISA.md` section 4. Decision D3. |
| FPU | 64-bit precision like the 68080, on the full clock | decided (D6) | The 80-bit FPU reaches 97 MHz, not 113 (M, E8). The 64-bit one is new and not yet measured: task T026. |
| 68040 instructions | all, 100 % except the MMU and the FPU's precision | as asked | yardstick: the cputest corpus, `VERIFICATION.md` section 2 |
| 68060 instructions | FINT and FINTRZ in hardware; the PCR register | changed | These are all that 68080 software needs (`ISA.md` section 5). The rest of the 68060 removes 68040 instructions and changes exception frames; taking it would break the 68040. |
| Branch cache 4 ways, 1024 entries, link stack | as asked, plus a 4096-entry direction table, 16-entry return stack | as asked | removes all decode-time redirects on Dhrystone (M, E2b) |
| 3 decoders | 2 (the first image has 1) | changed | E6: three miss the clock by 1.85 ns |
| 3 EA units | 1 memory address per clock | changed | as the real 68080 (P). A second address gains 0 to 2.4 % (M). |
| 3 ALUs | 2 (the first image has 1) | changed | with the decoders |
| FPU internal, vector unit internal | yes | as asked | |
| 256 instruction bits per clock | 128 (16 bytes) | changed | as the real 68080 (P). 32 bytes gain exactly nothing on any trace (M) and cost 2,300 LUTs. |
| Up to 6 instructions per clock | up to 4 (two pipes, each a fused pair); 2 with one pipe | changed | six never occurred in 2.7 million traced instructions even when allowed (M) |
| 64-bit data registers | D0-D7 64 bits, E0-E23, B0-B7 | as asked | |
| 64-bit instruction bus | the memory port stays as today (32 bits, 16-byte bursts); a 64-byte burst is measured later | later | a superproject change (task T045); the caches hide most of it |
| Not much bigger than today | -7,800 LUTs (one pipe) to -3,300 (two) | as asked | `BUDGET.md` section 2 |
| 114 MHz | designed for it; the clock is fixed by a measurement | open (D1) | section 1 |
| Start from the 68080's open-source ancestor | not possible; start from the AP68040's units and tests | changed | The 68080 is closed source and descends from the Natami project's own core, not from TG68. Only the first Vampire board used TG68 (P, sources in `ORIGIN.md`). |
| Use our tests and experience | the whole AP68040 bench, the corpus, the trap list | as asked | `VERIFICATION.md`, `TRAPS.md` |
| New submodule | `lib/AP68080` on branch `openaars-080-114MHz` | done | |

**Two pipes against "6 instructions per clock" (your question).** No contradiction and nothing to do with AMMX.
The "6" counts three decoders times a fused pair each (two instructions that the core merges into one step,
such as a move followed by an add). Released 68080 cores have two pipes, so their peak is 4; the third pipe is
announced, not shipped (P: the December 2024 manual, chapter "The 080 Integer Unit", describes a second pipe).
The peak says little: in our traces 80 to 89 % of the clocks issue a single instruction.

## 3. Decisions for you

| # | Decision | Recommendation | If you say nothing |
|---|---|---|---|
| D1 | Order of work: one pipe at 113.44 MHz first; the second pipe only if a timing gate passes. If even one pipe fails at 113.44 MHz: run the CPU at 94.53 MHz (the same MMCM, divide by 12; costs 2 to 3 clocks on each cache miss). | Yes. One pipe at 113 MHz is faster than two at 94 MHz on every trace and smaller. | this order is followed; **Paul, 2026-12-24: two pipes are wanted**, so T060 to T062 are part of the goal, not an option. SAGA waits until the CPU is complete |
| D2 | Data cache 64 KB instead of 128 KB. | 64 KB. Keep the 16 block RAM tiles for the rest of the design. | 64 KB |
| D3 | Without the MMU, Enforcer, MuForce, MuGuardianAngel and virtual memory stop working. Today's AP68040 runs them. | Accept, and keep the AP68040 image available for whoever needs these tools. | accepted (it is your requirement) |
| D4 | The PCR register identifies a 68080. If it is readable at boot, Kickstart may take the CPU for a 68060 and load the wrong library. | Readable only after `Set68080` has written a key. Measured (T043): Kickstart 3.1 and 3.2 do not care, exec never reads PCR; the board's 68040.library 46.3 does and then does not install. So the key stays. | key |
| D5 | PADDUSW and PSUBUSW: the manual, Apollo's AMMX.doc.txt (with C code) and the assemblers say unsigned saturation; the decoder sheet of newer development cores has a signed name. | **Decided (Paul, 2026-12-25): unsigned.** Looked at again only if a released core is seen to do otherwise (T048). | unsigned |
| D6 | FPU: 80 bits at half the clock, or 64 bits like the 68080. | **DECIDED by Paul, 2026-12-24: 64 bits, like Apollo.** Our unit rounds FDIV and FSQRT to the full 53 bits and keeps the 68040's exponent range and memory format (`ARCHITECTURE.md` section 9). | decided |
| D7 | The third pipe, 32 instruction bytes per clock, two memory addresses per clock are dropped. | Confirm. | dropped |
| D8 | If two pipes do not fit or do not meet the clock (T062). | Paul wants two (D1): bring the measurements and the choices to Paul, do not settle for one without asking. | one pipe is used until Paul decides. Not needed: T062 passed |

## 4. What is not possible, why, and how Apollo did it

Your question: which 68080 compatibilities are not possible, why, and why did the Apollo team manage?

First the comparison of the hardware, because it answers a part of it:

| | Vampire V4 (P) | This board |
|---|---|---|
| FPGA | Intel Cyclone V 5CEFA5, speed grade 8 (the slowest) | Xilinx Artix-7 XC7A100T, speed grade 2 |
| Logic | 29,080 ALMs (77,000 "logic elements") | 63,400 LUTs (101,000 "logic cells") |
| Block RAM | 4,460 Kbit | 4,860 Kbit |
| Multipliers | 150 DSP blocks | 240 DSP slices |
| CPU clock | 99.3 MHz (14 x 7.09 MHz) | target 113.44 MHz |

The two devices are of the same class; ours is somewhat larger and, by its speed grade, not slower (P, the
vendors' device tables). **So Apollo does not win by
hardware.** What they have and we do not is in the last column of the table below. "Documented" means written
in their manual or said by their developer as recorded in the knowledge base; "inferred" is my conclusion.

Kinds of reason: **fit** (physically does not fit), **clock** (misses the clock), **undocumented**, **68040**
(conflicts with 100 % 68040), **SAGA** (belongs to their chipset), **value** (possible, poor return).
"Not possible" is used only for the first two.

| # | Feature | Who notices | Why not here (kind, evidence) | Did Apollo ship it, and how | What it would take |
|---|---|---|---|---|---|
| N1 | Third pipe, 6 instructions per clock | nobody: speed only, 0 to 3 % | **Not possible: clock and fit.** Window -1.85 ns (M, E6); register file 7,226 LUTs (M, E4); image about 57,200 of 63,400 LUTs (E), above the largest ever built. | **Unclear.** The December 2026 PRM says three pipes from core 11350 on; the core's developer says the third comes in a future core (study E15). | A device twice the size and faster (Kintex-7 class). Wont-fix W301. |
| N2 | Two pipes at the full 113.44 MHz | speed only: +1.5 to +14 % over one pipe | **Clock, not shown.** Trial margin +0.15 to +0.5 ns, the image costs about 1 ns (M, E10, E11). It fits: image about 50,000 LUTs (E). | Shipped, at 99.3 MHz, not 113 (documented). At 85 MHz our two-pipe trial has +1.1 to +2.1 ns (M); 94.5 and 99 MHz were not fitted. How they reach 99 MHz with two pipes: no MMU, a 64-bit FPU, no trace logic (documented); a pipeline written for this from the start and tuned over more than ten years on one FPGA family; a chipset written by the same team around the CPU (inferred). | Tasks T060 to T062 try it. Fallback: one pipe. **Done, 27 December 2026: runs on the board at 113.44 MHz (T062).** |
| N3 | 128 KB data cache | speed only, under 3 % of the misses | **Value.** Fits with 2.5 tiles left (E). | Shipped (documented). Their device has about the same block RAM, and their design leaves more of it to the CPU (inferred: ours spends 68.5 of 135 tiles outside the CPU). | Set `DC_KB=128`. Blocked task T047, decision D2. |
| N4 | 128-bit AMMX, registers V0-V31 | nothing released | **Undocumented.** Encodings exist in a decoder sheet without semantics. | **Not shipped**: beta cores only (documented). | **Done, 2 January 2027** (T087): Apollo described it since; +3,250 LUTs (M). |
| N5 | 80-bit FPU results (extended precision) | Programs that need more than 53 mantissa bits: some maths packages, `long double`, deep fractal zooms. 68040.library computes FSIN, FETOX... with extended steps and may lose accuracy: task T027 measures it. | **Decided (D6).** 80 bits reach 97 MHz (M, E8) and would run at half the clock. | The same choice: 64 bits, FDIV and FSQRT about 40 (documented). | Today's AP68040 image has the 80-bit FPU. |
| N6 | FSIN, FCOS, FETOX... executed by the core | speed of these functions; programs that run with no 68040.library | **68040.** A 68040 traps them to the library, with defined frames. | Shipped as built-in microcode, lower precision, destroys a register (documented). | FSIN, FCOS, FSINCOS, FTAN: `FTRANS_HW` (T072). The others: possible behind a parameter, later. |
| N7 | FP8-FP31, three-operand FPU forms | nothing found | **Undocumented**: encodings are listed, scalar or packed is not stated; the older BANK form has been dropped by Apollo for future cores. FMOVEM and FSAVE (68040) have no place for more registers. | Partly, in newer cores (documented as lists, not as behaviour). | Their documentation. Wont-fix W303. |
| N8 | New instructions that exist only in the decoder sheet (SPLAT, PABS, new MOVE forms, CLR32, the Line A set) | nothing released | **Undocumented**; Line A is the 68040's exception. | Line A: in no released core (documented). The others: planned or recent, no semantics published. | Their documentation. Wont-fix W304. |
| N9 | TEX, REX (texture instructions) | SAGA 3D programs | **SAGA.** They read the chipset's texture state. | Shipped with their chipset. | Their chipset. Wont-fix W305. |
| N10 | 68080 identity visible at boot (PCR readable, AttnFlags bit 10 set by the ROM) | programs that test for a 68080 before using AMMX | **68040.** Kickstart must see a 68040. | Their boot ROM and their own OS build set the flags; they do not need to look like a 68040 (documented). | `Set68080` sets the flag and opens PCR after boot. Built; decision D4. |
| N11 | Exception frames, FPU memory format, FSAVE frames as the 68080 has them | 68080-only debuggers, if any | **68040.** These are the points where the 68080 is not a 68040 (`ISA.md` C2, C4, C6). | They chose 68060-style frames and gave up 68040 frames (documented). | Nothing: a choice. We keep the 68040's. |
| N12 | Programs written for the Vampire as a machine (SAGA screen modes, 16-bit audio, its memory map) | most 68080-only demos and games | **SAGA.** Not a CPU matter. | Their chipset. | An AMMX program runs here when it uses AGA or our RTG (as Ink and the patched libraries do). |
| N13 | Memory speed of the Vampire (128-bit memory controller, 64-byte bursts, automatic prefetch) | all code that misses the caches | **Value, later.** Needs changes in the SDRAM and DDR3 controllers. | Shipped (documented). Their memory controller was built for the CPU. | Task T045 (64-byte bursts), ideas I202 (prefetch). |
| N14 | LPSTOP; PC-relative destinations | ApolloOS idle loop; rare 68080 code | **Value / 68040.** | Shipped (documented, the second with a known fault). | Ideas I203, I204. |

What we keep that the 68080 gave up: correctly rounded FDIV and FSQRT, the full exponent range and the Motorola
memory format in the FPU, trace mode (debuggers single-step), the
68040's exception frames, and the 68040's privilege rules when `X080=0`.

Also not checkable from here: no real 68080 was available, so every 68080 behaviour comes from documents. Where
documents disagree the choice is listed (`ISA.md` section 6); D5 is decided from the documents; only hardware could prove it.

## 5. Risks

| Risk | How likely | What the plan does |
|---|---|---|
| A whole core does not meet 8.815 ns in the image | likely for two pipes, open for one | T012 measures with a skeleton of the real size before the instruction set is built. Fallback clock 94.53 MHz (D1). |
| The new pipeline breaks 68040 behaviour that took the AP68040 years | certain to happen in places | The units that hold the behaviour are reused; the corpus runs from the first integer task on; a reference model checks every commit. |
| Tests that pass for the wrong reason | has happened 21 times in this project | `TRAPS.md`; every checker must catch a planted fault before it counts (T034). |
| The model's speed numbers are optimistic | +-10 %, worse for Ink | A benchmark gate on the first board image (T042) before the second pipe is built. |
| The new 64-bit FPU has arithmetic errors | possible: it is new logic, and the corpus's extended results no longer check it bit by bit | Three independent references: today's FPU in double precision, the PC's own FPU set to 53 bits, SoftFloat (T026). |
| 68040.library's FSIN, FETOX... lose accuracy on 53 bits | **happened** (T027) | FSIN, FCOS, FTAN are wrong for angles above 47, packed decimal output is one off in the last digit; the rest is good. Repair: `sw/fixfpsp/FixFPSP`, run once per boot, changes the constants in memory (T071: works in the model, board test open). FSIN, FCOS, FSINCOS and FTAN in the core (`FTRANS_HW`, T072) do not need it. |
| The image does not fit with two pipes | possible | One pipe ships (D8). Fit warning from 36,000 CPU LUTs. |
| Synthesis differences between simulation and the board | has happened several times (`TRAPS.md` V1-V4) | Netlist regression and log scan as a task (T050). |

## 6. Stop conditions

The work stops and comes back to you when:

1. **T012:** the skeleton does not reach +0.5 ns out of context even at 10.578 ns (94.53 MHz). Then this
   pipeline is not the way, and improving today's core (larger caches with 64-byte lines: about 1.2x on MP3 decoding
   and Ink in the model, nothing on Dhrystone) is the better use of the time.
2. The one-pipe core passes 37,000 LUTs.
3. The sampled cputest corpus cannot be brought to the named exceptions on the new pipeline (task T019).
4. The first board image is below 1.4x today's shipping core on xSysInfo Dhrystone at 113.44 MHz, or below
   1.2x at 94.53 MHz. Then the model was wrong and the second pipe is not started.
5. Any task fails its gate in three sessions: it moves to `plan/blocked/` with the reason.
