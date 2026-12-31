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
- An interrupt between a start's question and its second pass asks again; without it the handler's own job could use up the answer (`t_map` 15).
- A start that passes because everything was write-through for a picture, while the unit's reach is not known, now keeps it so.

## Result

**The questions above**

- *Run past the end, continued jobs*: two blocks for dst and zdst (16,384 pixels of 4 bytes); lengths are added up in units of 32 pixels, everything from 8,192 on. *Mip levels*: by `size`, 2, 4 or 12 blocks, and a name is walked when it or `size` is written, in any order.
- *A register kept from an earlier job*: walked again at the first start after the marks went. *Half an address*: a word names a block of its own, so both halves are; a byte: everything until the power goes. *An interrupt between the halves*: `t_map` 13 to 15.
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
| with `EXT_MAP` | 276 | 166 |
| **more** | **197** | **91**, and half a block RAM |

What a part of it costs, by leaving it out: the picture's (all) 73, of these mode and length 23; continued jobs 28; the second map modulo 4 MB 9; the classes of `size`, the step, a name by bytes, the Copper's own push: within the 5 LUTs by which such a count moves.
To go first if room is needed: the kept mode (17 registers, about 8 LUTs; then RiVA's flips cost what they do today); continued jobs (28 LUTs: every one that comes after an interrupt or a lapse would then be everything).

**Paths to watch** (by reading; `syn/gate_t086.sh` is not run): the map's output, a block RAM without an output register, to the store buffer's copyback bit and the reason "miss", beside the tag compare; address bytes in DC2 to the reason why a store is issued again (5 to 6 levels).

@TESTS@

**Limits**

- A program whose CPU flips and which then leaves it to the Copper: at the Copper's first flip the push only begins (`MEMORY.md`).
- A program with one picture and no flip has everything write-through as today.
- Nothing was run on the board, and no demo was run: the traces of real programs that the design asked for were not taken; 64 KB rests on the sizes the demos gave.
