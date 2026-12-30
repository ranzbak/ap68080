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
