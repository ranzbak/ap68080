# T087, part 1: 16 bytes a clock between data cache and AMMX

2027-01-01, design only. Owner's decision of that day: the full 128-bit pipeline, unit and path. The unit: `T087-design.md`; signals and rules: `T087-contract.md`.
**M** measured, **Y** yosys trial of a cut-down circuit that was never simulated, **C** calculated with the clock model, **E** estimate.

## 1. In short
- One step for a load or store of 16 bytes, **at any address inside a line, odd ones too**. Over the end of a line: also one step if both lines are in the cache (loads), 22 clocks more for stores.
- Today's 64-bit LOAD and STORE (two steps of 32 bits) become one step each, FMOVE.D as well.
- A store may follow the instruction that makes its value by 2 clocks instead of 5. That gains as much as the width: 3 clocks in nearly every loop.
- Writes to the graphics card go out as one request of 16 bytes: up to twice today's 74.5 MB/s (E).
- Cost: about 1,300 LUTs (Y x 0.70) and 300 for control (E), 1,270 FFs, **2 block RAM tiles** of the 6 to 7 that are left.
- No separate 64-bit stage. The 8-byte case is one port of the same RAMs, so it is the first **test stop** inside this part (section 9), not a version that is replaced.

Correction: ARCHITECTURE section 10 and the task text say the path is 64 bits. It is 32: a 64-bit LOAD is two steps (`AM_M` in `tools/ucode.py`).

## 2. The data RAM
64 KB in 4 ways; a way is 16 KB in 8 block RAMs of 18 Kbit, 2048 x 9: one for each **byte lane** (address bits 2-0). Today four of them share an address and each has one read and one write port.

New: each lane has its own address, and both ports are used (true dual port, which every FPGA family has).
- The bytes `ea` to `ea + 15` lie in each lane exactly twice, in two rows that follow each other. **Port A reads the first, port B the second.** So 16 bytes at any address are one read, with the block RAMs we have.
- Lane `l` starts in the row of `ea`, or in the next one if `l < ea[2:0]`.
- Up to 8 bytes need port A only. Port B then writes, as today's write port.
- The row number counts on into the next set, so the bytes of the next line are read in the same clock (section 3).

Looked at and not taken: 16 lanes of 1024 x 18. It keeps a free write port, but an odd address needs a second step, and half a pixel across in motion compensation always has one odd address of two.

**Who gets the ports**
| In DC1 | Port A | Port B |
|---|---|---|
| a load of more than 8 bytes | first row | second row |
| a load of up to 8 bytes | its row | a store of up to 8 bytes leaves the buffer, or a fill writes |
| anything else: store, compute step, nothing | a store of 16 bytes leaves the buffer through both | |

A store in DC1 reads tags only, so a store step always frees the ports for an older one. Load, load, compute, store and even load, store, load, store run without a wait.
**A line on its way**: the long words from memory are collected to 8 bytes and written through port B; one more such pair can wait. If wide loads hold port B so long that a third would come, the load loses and is issued again (about 10 clocks, rare).

## 3. Clocks
| Access | Today, 8 bytes | New, 8 bytes | New, 16 bytes |
|---|---:|---:|---:|
| Load, hit, aligned | 2 steps | 1 | **1** |
| Load, hit, any address in a line | 2 | 1 | **1** |
| Load over the end of a line, both lines here | 2 + 22 (M) | 1 | **1** |
| ... one of them missing | replay and miss | the same | the same |
| Store, hit, any address in a line | 2 steps | 1 | **1** |
| Store over the end of a line | 2 + 22 (M) | 1 + 22 | 1 + 22 |
| AMMX instruction with its operand in memory | 2 | 1 | **1** |
| Value from a load to the next AMMX step | 2 later | 2 | 2 |
| AMMX result to a store | 5 later | 2 | 2 |

**Loads over the end of a line.** They matter: 15 of 64 addresses do it with 16 bytes, so the 22 clocks of today's way would cost 5 clocks for each load on average, more than all the rest of a motion compensation step.
The two lines are in neighbouring sets. A second copy of all tags (+4 block RAMs of 18 Kbit, 2 tiles; the same as tags split into even and odd sets, but the first copy stays as it is) is read at the next set, and both lines are looked up at once. Each lane then takes the way of its own line. Both copies are written in the same clock, always; the simulation compares them.
If the second line is the first set again (a 16 KB border, and every 16 MB border, by which DTT0/1 judge, is one), is missing, or is on its way, today's pass over the second line does it. Integer loads that cross gain the same 22 clocks.
Without this (the cheaper form): 2 tiles and about 150 LUTs less, 22 clocks for each crossing.

**What limits one access a clock**: one load or store can enter DC1 in a clock, whatever its width (so never a V load beside an integer load); a loaded value waits one clock before it is used, which another step can fill; the branch back costs one empty clock.

## 4. Loads
- `ld_q` gets 128 bits: the first byte at the top. Integer operands keep taking the top 32. Bits 127-64 or all go to the AMMX unit; 127-64 to the FPU's operands a and b for doubles.
- Way select for 2 x 8 lanes, then both halves turned by `ea[2:0]`: 819 LUTs against 342 today (Y), 4 to 5 levels, as deep as now.
- The hold register (bytes read outside the RAMs: not cachable, second line) grows from 8 to 16 bytes.

## 5. Stores
- The third copy of the register file is read in DC2 as now, all 16 bytes, and goes along DC3, EX and WB.
- **Store data from the unit in WB.** The result of the step 2 in front of the store is taken in WB in place of what DC2 read. `l_hold`'s rule for `wst` shrinks from four stages to one. About 120 LUTs (Y). It helps 64-bit programs the same way, and PACKUSWB to memory becomes "pack, then a store of the unit's register" (I234: 9 clocks less, M; why it costs them today is not proven).
  As built: a store right behind the step that makes its value waits one clock; 2 clocks behind it takes the unit's `r`, 3 `wq_r`, from 4 on the register file. What the waiting costs is in the measured figures of section 9.
- **Buffer**: four entries as today, each up to 16 bytes at any address inside a line: the line, first and last byte (6 bits each), and the data by lanes in two rows. A 64-bit or 128-bit store is **one** entry. A store over the end of a line is two, by `push2`.
- **Forwarding**

| Load | Older store in the buffer | |
|---|---|---|
| 1 to 8 bytes | holds all of them, and writes all of its bytes | forwarded, also out of a 16-byte store. Needed: there is no instruction from a V register to Dn, so programs go through memory |
| 8 bytes in one line | is one or two long words, each of them the load's first or last half | at once; a half that no store has comes from the cache (built after stop 3: gcc passes every double this way) |
| 1 to 8 bytes | holds some, otherwise | issued again when the store is in the cache, as today |
| more than 8 | holds any of them | issued again when it is in the cache. Forwarding these too: +75 LUTs (E). No loop looked at does it |
| any AMMX load | the store is not in the buffer yet | issued again |

- The compare: same line, and first and last byte against first and last byte, in place of today's lane masks.

## 6. Where the bytes go
| Store to | 16 bytes |
|---|---|
| Copyback line that is here | one clock, both ports; dirty bits of one or two 16-byte blocks |
| Copyback, not here | the line is read first, as today |
| Write-through (the graphics card), address a multiple of 16 | **one request of 16 bytes**, on the lines that dirty blocks use already (`mem_lreq`, `mem_lroom`, `mem_wv`, `LINE_WB`); refused by a memory (`mem_lno`): four long words, as today |
| Write-through, other addresses, 8 bytes | long words, lowest address first, as today |
| Not cachable (chipset, Honig, EAGA) | long words, lowest first, each once. One entry; the bus unit cuts it. Where the core looks at a register's value (`EXT_SCREEN`), a wide store counts as "could be a picture": the lines are pushed |
| Not cachable load | long words into the hold register, each read once, as today |

**The card**: today a long word takes 6.1 clocks (74.5 MB/s, M), 16 bytes 24. Writing back dirty lines costs 422 ns for 64 bytes (862 - 440, M), 12 clocks for 16 bytes. So up to twice as fast: Masagin's 8.0 ms for a picture would be 4 to 5 (E).
To be looked at first: whether the collecting in front of the DDR3 (H02, A) passes such a request at once. Programs written in 64 bits do not gain here: two stores of 8 bytes are not joined.

## 7. Faults
A step is one group. It is killed in WB before a register, An or the buffer is written, so a fault in any of the 16 bytes changes nothing and the instruction starts again.
The frame stays what it is for the 64-bit form: as if the access were long words, low address first: size long word, FA the first long word that fails, and MA only if that long word itself crosses the line's end, just as a MOVE.L there. DTT borders can only lie at a line's end, so the number of the long word follows from `ea`, or from the read that failed.
For the 128-bit form Apollo describes no frame. A bus error of a write names the bus unit's request, as today; for a 16-byte request its first address.

## 8. FP doubles
- **Load: nearly free.** The FPU's last step takes a and b, 32 bits each, and both can be `LD`. `FPU_K_LD8` becomes one step; the address for the frames (`cond 10`) comes with it.
- **Store**: the same 64 bits as an AMMX store; DC2 has the whole double. One step less. After the load.
- Extended, 12 bytes: three steps stay three in the first build.

## 9. What it gains, and its stops
For programs of today, 64 bits, clocks with the data in the cache:
| Loop | Today | With this part | How known | As built (M, `LSW=16`) |
|---|---:|---:|---|---|
| RiVA inverse DCT + add, a block | 566 | about 440 | M less 24 loads, 8 stores, 8 x 9 clocks of PACKUSWB, 8 x 3 clocks of waiting stores | 575 to **422** |
| the same, reordered by hand (`riva-ammx`) | 433 | about 400 | M less 24 loads, 8 stores | 441 to **404** |
| Motion, half a pixel across, 8 bytes, no line crossed | 11.5 | 8 | M / C | 14.25 to **7.0** (the loop measured takes 14.25 today, not 11.5) |
| ... both directions | 30.8 | 23 | M / C | 36.3 to **23.0** |
| each load that crosses a line | + 22 | + 0 | M / C | P1's tests |
| AMMX copy, 8 bytes | 6.0 | 3.0 | M / C | 6.0 to **3.0** |
| YUV to TrueColor, a pixel | 14.0 | about 7 | M / C; to the card 6.1 clocks a pixel for writing alone | 14.0 to **6.5** with a memory that answers at once; to a slow write-through memory (`+slowack=28 +wrack=7`) **12.0**: writing holds it up until stop 4 is in |
| RiVA 640x360, a picture (`T087-design.md` section 6) | 44.1 ms | 39 to 41 ms | M / C |  |
| Masagin, alpha run (mysticdub), 4 pixels | 32.0 | 28 | M / C | 32.0 to **27.0** |
| Masagin, fill, 8 bytes | 2.3 | 1.5 | M / C | 2.25 to **1.25** |
| Ink: blend, mean, solver, 4 cells | 19 / 14.5 / 29 | 13 / 10 / 21 | M / C | 19 / 14.5 / 29 to **13 / 10 / 21** |
| mpega, good mode (the usual one) | | nothing to notice | 28 AMMX instructions, outside the inner loops |  |
| mpega, fast mode | | at most 10 % | E: 37 loads, 39 stores, 68 operands in memory among 290 AMMX instructions |  |

Measured 2027-01-01 (`~/.cache/v01/loops`, 96 turns, data in the cache, the image's switches, cache of 3e514ca in P2's core), clocks a turn:
| Loop | LSW=4 | LSW=16, `TWO_LN=0` | LSW=16, `TWO_LN=1` |
|---|---:|---:|---:|
| Half a pixel across, 8 bytes, source aligned / 3 bytes off | 14.3 / 14.8 | 9.6 / 12.3 | **7.0 / 7.0** |
| ... both directions | 36.2 / 36.5 | 28.2 / 33.7 | **23.0 / 23.0** |
| ... across, added | 16.8 / 16.8 | 11.6 / 14.3 | **9.0 / 9.0** |
| AMMX copy, 8 bytes | 6.0 | 3.0 | 3.0 |
| Masagin, alpha run, 4 pixels | 32.2 | 27.2 | 27.2 |
| Ink: blend, mean, solver | 19 / 14.5 / 29 | 13 / 10 / 21 | 13 / 10 / 21 |

So the second copy of the tags saves 21 clocks for each load over a line's end: 19 to 43 % of the motion loops, nothing where the data is aligned. In the film counted for section 9 (3,387 crossings a picture) that is 0.63 ms of a picture of about 40 ms.

**Accesses that meet a store under way** (1f15474: P1's halves from two stores, and three waits in `ap68080_agen.sv`). Without them such an access is issued again, 8 to 12 clocks.
1. A load that was issued again because a store in front of it was too close waits in RR the next time, until the cache can forward (3 clocks behind a store of 4 bytes or less, 5 behind a wider one). Two such loads are kept, by the PC's bits 12-1; one that overlaps no store any more is forgotten.
2. A load waits while 16-byte stores under way would not find room in the store buffer behind it. It is the load that waits: when the fifth store is in RR, nobody knows yet whether loads follow. A store over a line's end takes two entries, and the second one enters a clock later: that clock counts it, too. Measured: 4 stores, the first over the end of a line, and 2 loads in a tight loop: 25 to 17 clocks a turn; 960 random loops of the critic's `gen_rows.py`: 31 faster (at most 14 %), 3 slower (at most 7 %), 0.4 % less in all.
3. What follows a store over a line's end leaves RR 3 clocks after it, not when it has committed.

They change the time only. 1 and 2 look at shift registers that move every clock, so they end after 7 clocks at most, whatever stands still; an assertion checks it.

Measured, copyback, data in the cache, clocks a round, 0 / 1 / 2 / 3 clocks between the last store and the load:
| Row | LSW=4 | LSW=16, before | LSW=16, now |
|---|---|---|---|
| 2 MOVE.L, FMOVE.D load | 5.5 / 5.6 / 6.5 / 7.4 | 12.6 / 12.6 / 13.5 / 14.4 | 6.6 / 6.6 / 6.5 / 6.4 |
| FMOVE.D store, FMOVE.D load | 7.4 / 8.5 / 9.5 / 10.4 | 13.4 / 14.5 / 15.5 / 8.4 | 8.4 / 8.5 / 8.5 / 8.4 |
| FMOVE.D store, 2 MOVE.L loads | 6.4 / 6.5 / 7.4 / 8.4 | 13.4 / 13.5 / 14.4 / 15.4 | 8.5 / 8.5 / 8.4 / 8.4 |
| STORE, LOAD | 5.4 / 6.4 / 7.4 / 8.4 | 11.4 / 12.4 / 13.4 / 14.3 | 7.4 / 7.4 / 7.4 / 7.4 |
| the first row, write-through | 8.7 / 8.7 / 8.7 / 8.6 | 12.6 / 12.6 / 13.5 / 14.4 | 8.8 / 8.8 / 8.7 / 8.7 |

| Loop | LSW=4 | LSW=16, before | LSW=16, now |
|---|---:|---:|---:|
| f(double, double), arguments from memory / constants / FP registers | 18.5 / 14.5 / 18.5 | 25.5 / 21.5 / 23.4 | 19.5 / 15.5 / 17.5 |
| four doubles from FP registers | 38.5 | 40.5 | 34.5 |
| a conflict in every other round only (the worst case of wait 1) | 13.3 | 15.3 | 16.8 |
| y = a * x + y, doubles, no conflict | 28.8 | 26.8 | 26.8 |
| 1 FMOVE.D store at 60 of a line, 12 clocks behind it | 16.5 | 37.5 | 25.5 |
| ... at 61 | 38.5 | 37.5 | 25.5 |
| 32 FMOVE.D stores, aligned / at 4 mod 8 / odd | 129.7 / 129.6 / 217.6 | 97.6 / 185.6 / 185.7 | 97.6 / 137.7 / 137.6 |
| B's row pass of the DCT, 8 x 8 words, 128 bits, unrolled | | 91.8 | 84.0 |
| B's DCT + add, a block, 128 bits, unrolled | | 221.8 | 214.0 |

Main has accepted that f(double, double) and the two MOVE.L stay 1 clock behind LSW=4.

**How often programs do it** (simulator with the image's switches, `+slowack=28 +wrack=7`; loads and stores of 8 bytes):
| Program | Clocks | Loads | on a store under way | Stores | over a line's end |
|---|---|---:|---:|---:|---:|
| Ink, real pictures | 8.5 M, whole | 194,194 | 0 | 52,080 | 4,020 |
| Masagin, the CPU draws | 6.9 M, whole | 29,189 | 0 | 173,869 | 0 |
| Masagin, with the engine | 10.0 M, whole | 0 | 0 | 0 | 0 |
| Garden, with the engine | 6.3 M, whole | 0 | 0 | 0 | 0 |
| Garden, without it | **part**, the first 7.5 M | 0 | 0 | 0 | 0 |
| Mesh | 8.6 M, whole | 0 | 0 | 0 | 0 |
| Beta, one picture | 0.1 M, whole | 0 | 0 | 0 | 0 |
| Bad Apple, with the engine | 2.0 M, whole | 0 | 0 | 0 | 0 |
| Gravity | **part**, the first 3.5 M, not as far as the cubes or the eye | 0 | 0 | not counted | not counted |
| RiVA, colour output | 1.1 M, the test program | 7,988 | 0 | 37,120 | 0 |

Ink's 4,020 are about 1,300 a picture, most of them single, at 2 mod 4: 0.5 % of a picture at most (calculated), and such a store is dearer with `LSW=4`. So no dearer way for the line's end is needed. Open: the rest of Gravity, and mpega (no program for the simulator).

Stops inside the part, each with all tests green:
1. Lanes with addresses of their own, port A only: 64-bit LOAD, STORE, operands in one step, PACKUSWB, store data in WB. Already worth an image.
2. Both ports: 16 bytes (tested from the bench, no instruction uses it yet).
3. Split tags: loads over the end of a line.
4. 16-byte requests to the card. 5. FP doubles.

## 10. Size
| | LUTs (Y) | FFs (Y) |
|---|---:|---:|
| Load side, DC3 | +477 | +472 |
| Row numbers and port choice for the lanes | +260 | +190 |
| Store side: data, buffer, forwarding, compare (of which store data in WB: 172) | +1,138 | +416 |
| Hold register, collecting a fill | | +190 (E) |
| Sum | +1,875, x 0.70 = **1,310** in Vivado | **+1,270** |
| Control, second compare, bus request | 300 (E) | |

Block RAM: data the same 16 tiles; tags +2 tiles. DSPs: none. First savings if space is short: no second tags (150 LUTs, 2 tiles), store data in WB (120 LUTs, but 3 clocks a loop: the last thing to drop).

**What the data cache could still give back** (not built: the first four cost clocks, the owner wants the full width; LUTs are estimates, 2027-01-01, for the day space runs out)
| | LUTs | Price |
|---|---:|---|
| `TWO_LN=0` (a switch) | about -110, and 2 block RAM tiles | 22 clocks for each load over a line's end: 15 of 64 addresses; about 10 for each such store. Main: stays at 1 |
| Part A (`6c7e375`: an 8-byte load takes its halves from two stores) in a smaller form: in the 16-byte form keep the 4-byte data of the store buffer in distributed RAMs (`ap68080_lutram`, one for each of the three readers), not in 256 flip-flops behind three choices of 8, and let `f_a` use the first half's finder in place of its own (a load that is not issued again has the same store in both) | not built, no yosys figure.  Estimate: about 40 LUTs for each of the three choices, 15 to 20 for the finder, 256 FFs.  Vivado: part A +304 LUTs | none.  Frozen at `6fbcec7`: with the next change of the cache, for all long runs are due again then |
| `xpm`, `xpm2` (long words of a store's second line) | a few LUTs, 8 FFs | none: a planted fault there changes nothing.  Of up to 4 bytes that mask is always 1, of more the one that comes with the data counts |
| No forwarding from stores of 8 and 16 bytes | about -150 | some 10 clocks more for each V to Dn through memory |
| A store of 16 bytes writes the cache in two steps, through port B only | about -80 | a copy loop of load 16, store 16 takes 3 clocks in place of 2 |
| Loads compared with waiting stores by line only | about -100 | every load near a waiting store to its line comes again, about 10 clocks: do not |
| Way select by the reset of the block RAMs' output registers | -128 (Y), and 64 FFs | no clocks; the tag compare then ends at 64 pins all over the chip: try it alone |

**What the walker of the register lists could give back** (`ap68080_vlist`, not built; estimates of 2027-01-01). Image i15t has 327 LUT cells and 23 FFs under `g_vl.walk`, but most of them are not the walker's: Vivado put MOVEM's mask there (17),
the choice of the issue stage's uop, the address of the microcode RAM and a part of the queue's reads. The walker's own counters `n`, `left`, `off` are 18 LUTs and FFs.
- One offset register for MOVEM (`mv_off`, 7 bits) and the lists (`off`, 8 bits, in long words): only one of them runs at a time. About -15 LUTs (an adder, and the choice between the two in front of the uop) and -7 FFs, no clocks.
- `left` goes: the last register's number is kept for the record, and compared with `n`. About -3 LUTs, no FFs less: not worth it alone.

**Timing at 113 MHz, most dangerous first**
1. DC2: tag RAM without an output register, compare, and now "which line" for 16 x 4 way selects. Way out: two sets of way selects in registers, joined in DC3.
2. DC1: the row + 1 and + 2, the lane's choice and the port's choice in front of 32 block RAMs spread over the chip: 3 levels (Y) and long wires; today none. Way out: make the next row in AG beside the address.
3. WB: result of the unit, choice, turning, buffer: 5 levels, and 128 wires each way between cache and AMMX unit.
4. Placement: 2,000 FFs and 4,000 LUTs for T087 in a chip with 610 empty slices.
All of it must be fitted out of context before anything is built on it: stop 2 is that point.

## 11. Tests
1. Cache bench: loads and stores of 8 and 16 bytes at all 64 offsets; hit, miss, half a line there, second line missing; copyback, write-through, not cachable. Result and final memory against a plain byte array.
2. Store, then load: every pair of sizes 1, 2, 4, 8, 16 and offsets that touch, 0 to 6 instructions between; full buffer; two lines.
3. Ports: wide loads in every clock while stores leave and a line comes in; the `got` bits never ahead of the data.
4. Faults: each long word write-protected (border at a line's end) or with a bus error. Registers, An, frame against `ref/`. An interrupt at every clock.
5. Reads and writes that must happen once and in order: `$DFF1EC`, `$DFF1F4`, Honig's registers, beside the 4-byte form.
6. `ext_stb`, snoop, CPUSH, CINV, `snd_req` on a line a wide store is about to enter.
7. 16-byte requests: accepted, refused, refused the second time, beside a line write, reset in the middle.
8. All programs: same results with `LSW=16`, same clocks as today with `LSW=4`. Random AMMX programs with any address and aliasing stores. Lock step compares bytes, so check that it does not count accesses.
9. Planted faults: one lane with the wrong row; second row not counted into the next set; the way of the first line used for the second; a store of 16 bytes leaving through one port; last byte off by one in the compare; store data taken from the wrong step, or after a kill; two long words of a chip register swapped; FA of the second line wrong; `got` set while a pair still waits.

## 12. Fallback figures, the owner's choice
An 8-byte path (stop 1 alone, old buffer format): +240 LUTs, +380 FFs (Y x 0.70). The 128-bit loops then take 1.1 to 2 times the clocks. Today's 4-byte path with a full-width unit: 1.3 to 3 times.
