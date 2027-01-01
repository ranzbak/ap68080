# T086 Write-through only for the blocks the 3D engine uses

Paul, 2026-12-30: into the plan; demos were slow because of T083's rule. Not started. Read T083 and `doc/MEMORY.md` section 4 first.
Superproject: branch `core-complete`, `plan/complete/planned/H01-write-through-per-block.md`, which says when it starts.

## Goal
With `EXT_WRITER=1`, a CPU store outside the memory that the engine's jobs reach stays copyback while the engine is in use. A program notices nothing but the speed; no register or bit of our own.
All that T083 promises stays true (its Goal, 1 to 3). A switch of its own, default off until it has passed; with it off, clock for clock T083.

## Design on paper, to be proven or replaced
The core sees the stores to `$DFF2xx` with their data. An address register that names an unmarked block of fast RAM: mark it, push the dirty lines once, then go on (T083's replay). Only marked
blocks are write-through. A line in a marked block is never dirty, so the engine's drop (address modulo 4 MB) can leave dirty lines alone. The marks go when write-through ends today.

## First: what could make it wrong
Answer each in this file before any RTL:
- a run past the end of its block (2,047 pixels x 4 bytes), continued jobs;
- a texture with its mip levels (up to about 700 KB), `size` written before or after `tex`;
- an address register kept from an earlier job, after the marks have gone (the program then writes only the start register);
- half an address written with a word, and an interrupt between the halves;
- a depth address left over in a mode without depth;
- registers written with MOVEM, MOVE16 or a 64-bit store;
- a line made dirty between the push and the mark.

## Measure before building
Clocks for the loops of `bench_extw` and for a mix like a demo's (the CPU draws in buffer A, the engine reads textures B and writes to the card) with blocks of 64 KB, 256 KB and 1 MB, and the
number of pushes. The demo sessions were asked for their real memory use on 2026-12-30.

## Acceptance
- `tb_extw` with marked and unmarked blocks, random addresses in both, neighbours modulo 4 MB; `t_extw`; all faults planted in T083 still found.
- New planted faults: a block not marked, the next block not marked, a dirty line dropped, a push left out, marks gone too early.
- Loops outside the marked blocks within 3 % of the figure with the engine idle; inside them as T083.
- At most 250 LUTs and half a block RAM; no new path among the 400 worst (`syn/gate_t086.sh`, run by the main session).

## Notes
**Memory use of Masagin and Garden** (from their session, 2026-12-30, out of code and docs, not measured anew):
- Target: the card, 640x480x16, three buffers of 614,400 bytes. No depth buffer. All else is fast RAM from `$40000000`, small CPU blocks and the stack (32 KB) close together in the first MBs; blocks aligned to 64 bytes only.
- Masagin: textures 55.5 MB in a few large blocks, tiles of 32 KB, tens of them in a picture (likely); the CPU's hot buffer is 10 KB (8 rows x 1,280 bytes) in a block with edges, points and lists; job lists 0.8 MB.
  Textures are written in the show for fades only, 32 KB each, before the engine starts.
- Garden: textures 12.1 MB, up to 200 KB each, cut from pieces of 1 MB; span lists (352,000 bytes) and the texture table lie in the same piece, right before the first textures. With blocks of 1 MB they share one, with 64 KB
  only the edge. The session can move them once the size is known.
- Both write no memory while the engine works, because it is slow. What the fix could give them: build the next picture's lists meanwhile, up to 4.8 ms a picture in Garden and 3.7 ms of 37 in Masagin (their estimate); needs a change there.
- So: **64 KB blocks or finer look better than 1 MB**, and many textures a picture mean many marks: the push must cost once, not once a texture. To check: mark without a push when the core knows that no line of the block is dirty.
- Asked for: fast writes at once when the engine stops, not after 1.2 ms. T083 chose 1.2 ms because each end costs a new push at the next job; with marks by block that push may be small. Measure both.
- They rely on this, as today: the CPU writes into a texture, the next job reads it, and the engine sees the new bytes.

**Beta** (its session, 2026-12-30, from the source; Ink and Mesh do not use the engine):
- Target: three buffers on the card in turn, 640x360x32 or 640x480. No depth buffer. One block of 9.8 MB in fast RAM: textures, tables that are only read, and "room" (512 KB, the last part), the one texture the CPU
  writes each picture in two scenes. CPU's work data: 400 KB of BSS, stack 64 KB, apart from it.
- **A case for the tests:** Beta fills "room" BEFORE a job names it, without `CacheClearU`. Right only because naming an unmarked block pushes its dirty lines first; also when the marks had gone and the texture register was not
  written again. Beta 0.2 on the board must stay right without a change. It writes `ddu`/`dU` now and then as a dummy, to keep write-through going: harmless, but they name no address and must mark nothing.
- Its slowest pictures (45 to 69 ms of CPU, simulated with every store written through) store mostly into BSS and stack, so they should gain; how much is not known. To compare on the board: `beta paula stats`, with 0.2 on m3a
  45.5 pictures a second on average, slowest 70.5 ms at 36.3 s.

**Gravity** (its session, 2026-12-30, from branch honig bcb4cda; sizes, not measured):
- Target: the card, three buffers, 640x480x16 or 1280x720x16. No depth buffer. Textures: one block of 870,400 bytes in fast RAM (stripes 133,120; ribbons 368,640; sunflower 2 x 184,320), aligned to 32 bytes. The CPU's
  buffers (DRAW_MEM 3.2 MB, val, maps, was) are blocks of their own, perhaps right behind it; BSS 1.24 MB, stack 32 KB.
- **Cases for the tests**, `CacheClearU` is called once at start-up only:
  1. Ribbons: `tex` is written once a picture, BEFORE most of the texture's lines. The CPU writes line y+1 and starts jobs that read y and y+1, without a new `tex`. So naming a texture must mark ALL its blocks (about 360 KB
     used here, more by its size), not the first one, and a store right before a job must be seen by that job (T083's fence).
  2. The CPU writes for more than 1.2 ms between `tex` and the next job: the marks have gone, the lines are dirty, and only the start register is written. That write must mark and push again from the KEPT registers.
  3. Sunflower: the CPU writes one texture while the engine reads the other, 180 KB further on.
- Pictures a second on m2c, to compare: torus 24.6, sunflower 16.9, ribbons 14.3. It expects most for the torus and the sunflower, little for the ribbons.
- Block size: 4 to 64 KB suit it. With Masagin, Garden and Beta: **start with 64 KB**, 1 MB is out.
- Gravity, more: its textures are declared larger than they are. Ribbons and sunflower say 1024x1024 (512 KB) and use 360 and 180 KB; a torus stripe says up to 1024x1024 and uses one line of 2 KB. By `size` about 1 MB is
  marked in all, up to 340 KB past the end of its block, into DRAW_MEM: right, and little lost by its account. The torus writes `tex` many times a picture: **a texture whose blocks are all marked must cost nothing**
  (no push, no walk over 8 blocks each time); count it in the bench.
- Its 24.6 / 16.9 / 14.3 are of commit 7187381 on m2c. Compare the same program (53c8be0 is on the board now, at most 50 pictures a second) on the image right before the one with T086.
- Beta 0.2 on the board, 640x480x32, measured by Paul 2026-12-30: `beta stats` (AHI, Toccata) 43.8 pictures a second, CPU 17.1 ms a picture, slowest 77.3 ms at 36.3 s; `beta paula stats` 45.5, 15.8 ms, 70.5 ms. By scene: still-beta-demo/docs/count.md.

## Progress

- 31 Dec 2026: design (superproject, `H01-write-through-per-block.md`, "Design"), tests, RTL, planted faults, measurements. Branch cc-h01, on S04 with its repair (4909797). `doc/MEMORY.md` section 4 says how it works.

Changed after the design:

- **A new mode of the screen unit keeps everything write-through until the CPU flips.** First it ended when the length was known. Then a program whose Copper flips has dirty lines at the Copper's first one (`sim/kick`, `eaga.c` step 16). The same mode again costs nothing.
- **The same mode is the same only while the screen stays on**: a `RESET` clears the unit's registers, and a driver's screen may open before the program writes the mode of before (`t_map` 31, 38).
  The mode that switches the screen on counts, for it stores while `ext_scr` is still low. Until 2027-01-01 it did not: its first repetition pushed everything once more, and stores stayed write-through until the next flip (speed only).
- An interrupt between a start's question and its second pass asks again; without it the handler's own job could use up the answer (`t_map` 15).
- A start that passes because everything was write-through for a picture, while the unit's reach is not known, now keeps it so.

## Result

**The questions above**

- *Run past the end, continued jobs*: two blocks for dst and zdst (16,384 pixels of 4 bytes); lengths are added up in units of 32 pixels, everything from 8,192 on. *Mip levels*: by `size`, 2, 4 or 12 blocks, and a name is walked when it or `size` is written, in any order.
- *A register kept from an earlier job*: walked again at the first start after the marks went. *Half an address*: a word names a block of its own, so both halves are; a byte: everything until the name is written as a whole again. *An interrupt between the halves*: `t_map` 13 to 15.
- *A depth address left over*: marked, costs speed only. *MOVEM, MOVE16, 64 bits*: `t_map` 32. *A line made dirty between the push and the mark*: mark first, then push; a start waits for both.

**Clocks** (`bench_map`, near the board: `+slowack=28 +wrack=7`; "today" is `EXT_WRITER=1` alone)

| Loop | Nothing in use | Job runs, today | With the map | ... in the job's own target |
|---|---|---|---|---|
| fill 48 KB | 136,093 | 147,510 | 136,064 | 147,490 |
| copy 24 KB | 122,657 | 126,754 | 122,544 | 126,754 |
| 16 times over 4 KB: load, add, store | 41,815 | 205,476 | 41,593 | 205,476 |
| 500 calls with 6 registers saved | 58,505 | 77,229 | 58,262 | 58,381 |
| ten pictures, 3 targets and textures in turn, 4 KB of work changed twice behind each of 12 jobs | - | 3,194,303 | 649,770 | - |

Pushes in the last row: 10 today (one a picture, all dirty lines), 30 with the map (one for each target that is new since the marks went, its lines only). While the marks stay a turn pushes nothing (`t_map` 8). At 60 pictures a second: 180, each some 600 clocks when nothing in it is dirty.

**Size** (yosys, xc7, the control taken out of the data cache; LUT RAM counted as LUTs; the netlist is the gate's to say)

| | LUTs | Registers |
|---|---|---|
| `EXT_WRITER` and `EXT_SCREEN` alone, with the drop part | 79 | 75 |
| with `EXT_MAP` | 265 | 166 |
| **more** | **186** | **91**, and half a block RAM |

What a part of it costs, by leaving it out: the picture (all) 70, of these mode and length 13; continued jobs 25. The second map modulo 4 MB, the classes of `size`, the step, a name by bytes, the Copper's own push: nothing that can be seen (such a count moves by 10 to 15).
To go first if room is needed: continued jobs (25; every one that comes after a lapse or an interrupt would then have to be everything). Without a screen unit the 70 go by themselves (`EXT_SCREEN=0`).

**Paths to watch** (by reading; `syn/gate_t086.sh` is not run): the map's output, a block RAM without an output register, to the store buffer's copyback bit and the reason "miss", beside the tag compare; address bytes in DC2 to the reason why a store is issued again (5 to 6 levels).

**Tests** (cloud VM; the RTL of 94a5a5f where nothing else is said)

| What | Result |
|---|---|
| `t_map`, 4 modes of the memory port | passes; checks 1 to 38 |
| `tb_extw MAP=1`, with SCREEN, SOUND, one and two pipes: seeds 201 to 900 (before the last change of the RTL, a mode after a `RESET`), 1001 to 1200, 1201 to 1400, 2001 to 2150, 2201 to 2350 | pass |
| `tb_extw SCREEN=1`, map off, 1 to 60 | pass |
| all programs of `tb/asm`, `EXT_WRITER EXT_SCREEN EXT_MAP=1`, 4 modes (764 runs) | pass; `t_extw`, `t_screen` and `t_scroff` say nothing here: they expect everything write-through and end at once with the map (661 clocks), `t_map` and `tb_extw` stand in for them |
| random programs in lock step with the reference, all three on | seeds 5000 to 5399: 400 in step, 1,639,595 instructions. (`+define+HI1=0`, which `LOCK` builds get: the bench's memory at $1xxxxxxx, there for the map, is not in the reference; with it 10 of 300 seeds left it) |
| `tb_backend`, `tb_fill`, `tb_snoop`, lint | pass |
| **Off = S04** (`syn/same_core.sh`, S04's core 4909797 beside this one, `EXT_WRITER EXT_SCREEN=1`, `EXT_MAP=0`), all programs, 4 modes | **SAME, 756 runs, 641,084,561 clocks compared, all outputs at each** (RTL of 00b35ca; what came later is inside `g_map` only) |
| ... planted: the engine's registers are not asked once write-through is on; the unit's writes drop nothing | both found, by `t_extw` (1,251,084 clocks differ in one run; 1,329,527 to 1,758,650 in each of the 4 modes). A third, the drop part looks at `xok`, makes no difference to these programs (31,286,466 clocks) |
| ... `t_extw t_screen t_scroff t_cache t_pair` again on the committed RTL: both switches on / without `EXT_SCREEN` / without both | SAME, 20 runs each: 37,569,859 / 7,050,068 / 510,819 clocks (in the last two the programs of a missing switch end at once) |
| superproject, both main lines merged: `sim/kick/honig.sh coh eaga map`, `cohteeth eagateeth mapteeth`; `sim/ap080_port`, `sim/ap080_bridge` (also `SNGAP=1`) | pass; every planted fault found |

**Planted faults** (42, one at a time; `t_map` at `+wait=0`, `tb_extw` 60 seeds). 39 are found:

- by both: no push for a new block; the push leaves marked lines out; the second map not looked at; the first or the last block not marked; the marks go while the unit works; the names not walked again after that; a push that an interrupt cut counts; a start does not wait for the walk; a store into a marked
  block stays in the cache; the Copper's flip not pushed; everything ends too early.
- by `t_map`: `size` 9 marks 2 blocks; `size`, step, bytes not looked at; lengths not added up, or rounded down; no question after the marks went; a picture one block short; a mode pushes nothing, or ends too early, or any mode is "the same", or the same after a `RESET`; the Copper's or an early address counts as a flip;
  an interrupt between question and store (two); a start that meets the end of the marks; a start that passes because of a picture; two faults of the order of names and start.
- by `tb_extw`: the card's lines not told from others (two); the sound does not wait for the write (two).
- Not found, three: in the question about an address, "everything" for `scr_all` and for a mode on its way, and `scr_all` in what ends it. This file said that they change nothing; the critic showed that the first two do (below). `tools/mutants/20` and `21` hold them now.

**After the critic** (31 Dec 2026, core main 6519121 merged)

His bench is `tb/unit/tb_h01crit.sv`; `tb/run_h01crit.sh` runs its findings at many timings and random programs.

- **An address right behind a new mode**, the last one in the card or 0: the mode passed free, the address was asked before `ext_scr` had risen, and nothing was pushed: an old picture. Now an address counts as soon as a mode that names something is on its way, and the first address after a new
  mode has everything pushed (`nk`). A mode over an address in the card stays free, so `tb_extw` expects what it did. It does not lean on `scr_all` while `ext_busy` is low (`+gate`).
- **A push between the two halves of a store** over two lines: the second half kept its copyback bit and made a line dirty in the "everything" state; a later job would drop the line and leave the dirty bit, and an eviction would write to a wrong address. The bit goes while a push runs.
- **Interrupts every 2,500 to 8,000 clocks**: each time the push began its round again. It counts the sets it has done since the last new mark (`cov`) and ends when that is all; a line cut half way comes again. For CPUSH that must not be so (`t_cpushirq` 300: it ends with an interrupt behind every
  16 bytes too): the first version hung there, the run of all programs found it. `EXT_IDLE` must be longer than an interrupted push of everything: 17 is, down to an interrupt every 700 clocks; 12 is not.
- **A name written by bytes**: everything until that name is written as a whole and the marks go, no longer until the power goes.
- Text: `scr_all` is high whenever `scr_n` does not count, whether `ext_busy` is high or not. The gate waives the inputs of a switch that is off, only then (`syn/check_log.sh`). `snd` is declared before its use.
- **With the real signals** (S05's `eaga_all`) one job of the 3D engine made everything write-through: `scr_all` is high whenever nobody but a driver has named a picture, and `ext_busy` is high for a job too. While `scr_all` is high, `scr_n[0]` now says whether `ext_busy` is high for a picture (`t_map` 40). The
  benches had `scr_all` low without a picture; they have it high now.
- New faults planted: `tools/mutants/20` to `36`, each condition of the cut push among them (`tb_h01crit +case=5`). `t_screen`'s lists of modes and formats run with the map; `t_map` 39: names by bytes.
- Size: about 25 LUTs and 14 registers more (yosys, by parts); the gate says.
- Tests on this RTL, on the cloud VM (what was run before the last changes is marked *; those were `scr_n[0]` in `async` and a term of `spw` that was true already):

| What | Result |
|---|---|
| `tb/run_h01crit.sh`: all timings of cases 1 to 7; random seeds 1 to 200 | 1,080 runs pass; pass |
| `t_map` (checks 1 to 41), `t_screen`, `t_cpushirq`, `bench_map`, 4 modes; `bench_map` gives the same clocks as before | pass |
| all programs with the map, 4 modes | pass, 772 runs |
| `tb_extw MAP=1`, four sets of units, seeds 4001 to 4400; map off with SCREEN, 1 to 40 | pass |
| * random programs in lock step, all three switches, seeds 6000 to 6449 | 450 in step, 1,976,491 instructions |
| * off = main 6519121 (`same_core.sh`, `EXT_WRITER EXT_SCREEN`), all programs, 4 modes | SAME, 772 runs, 675,111,243 clocks; again on this RTL for `t_extw t_screen t_scroff t_cache t_pair t_cpushirq`: SAME, 76,651,438 |
| * ... without both; `EXT_WRITER` only | SAME, 42,638,354 and 7,047,268 clocks |
| * ... planted: the drop part never matches | DIFFERENT, `t_extw`, 1,388,329 clocks in one run |
| `tools/mutants/20` to `38` | 19 of 19 found |
| whole machine with EAGA's real signals: `honig.sh map eaga earegs coh mapteeth eagateeth` | pass, all planted faults found |

  Not found by any test then: a picture's name that does not hold back the end of the marks in its own clock, or does not restart their count, and the count that waits for a store on a blocked port. They have tests since the critic's second look (below).
- **Found beside it, in T083's part:** `tb/run_unit.sh extw +seeds=10 +first=4361`, without screen and map, stops with "the unit's writes come too fast". It was the bench: strobes in two clocks running, which the 3D unit cannot do (T088: 3 clocks at least).

**After the critic's second look** (31 Dec 2026)

- **N1, the length changes while the CPU's address waits for its push.** The length was sampled when the address was walked; the store goes out behind the push (1.5 ms with 64 KB of dirty lines). If the Copper has written the modulo meanwhile, the picture is longer than its marks, and nobody looked again: wrong
  for good. The critic's line is the root of it (`if (scr_all) nk <= 1'b1`): `nk` counts for a store of the address only and every walk of one sets it anew, so a job alone is not slower. A modulo or mode that the *CPU* writes there has no such hole: the pipeline waits with the
  store that is asked, and a handler's store clears the question, so the address is walked again.
- **A second hole beside it, found with the same case:** the modulo comes behind the *last* look, while the store waits in the store buffer for a busy unit (more than one raster line). The only sign is then one clock in which `eaga_hold` and `eaga_all` are both high. If an interrupt waits in that clock, or a walk runs, or
  an interrupt cuts the push that it began, nothing tried again. Now it is remembered (`lag`) until everything is out or no picture is shown. One register more.
- The three conditions no test held (`!(v2 && (win || nam))` in `lapse`, `nam` in the restart of `cnt`, `xsb`) have one now: mutants 40, 41, 42. 43 and 44 take N1's two repairs out.
- Results: `tb/run_h01crit.sh` 1,080 directed runs, 497 with EAGA's own registers (cases 8 to 13, small ranges of moments) and 50 random ones pass; `tb_extw` with the map, the screen unit, the sound unit and both widths, 1,000 to 1,200 seeds each in new ranges: no contradiction (one part of 100 stops
  with "the unit's writes come too fast", a fault of the bench that T088 repairs); all programs with the map pass; without it every clock is as before (`syn/same_core.sh`, 24 runs, 76,651,438 clocks); mutants 20 to 44 are found; `sim/kick/honig.sh` map mapc eaga earegs coh of MinimigAGA_TC64 passes, its planted faults are found.
  Not run: the fitter, and `syn/test/prims_test.py` with the new `RAM64X1S` (both want Vivado).

**Limits**

- A picture that is named once: while `scr_all` is high as the address leaves (after a RESET, the Copper or the driver, or with a new size until the raster has taken it), that store does not end write-through, only the next flip does. Kept on purpose: a program that sets up its first picture with the CPU
  and then flips with the Copper looks the same, and would have dirty lines at the Copper's first flip.

- A program whose CPU flips and which then leaves it to the Copper: at the Copper's first flip the push only begins (`MEMORY.md`).
- A program with one picture and no flip has everything write-through as today.
- Nothing was run on the board, and no demo was run: the traces of real programs that the design asked for were not taken; 64 KB rests on the sizes the demos gave.
