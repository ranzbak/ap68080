# T087, the 128-bit AMMX unit (V01)

2027-01-01. Design only, no RTL. Three files: this one (instructions, unit, clocks, tests, work split), `T087-path.md` (16 bytes a clock between data cache and unit), `T087-contract.md` (signals and rules between the parts).
**M** measured (core simulator or board), **Y** yosys trial of a cut-down circuit that was never simulated, **C** calculated with the clock model of section 6, **E** estimate.

## 1. Recommendation
1. Owner's decision, 2027-01-01: "I would like the full 128-bit pipeline, because 2 64-bit steps would have less performance." So: unit at full width, sharing its circuits with the 64-bit form, **and** 16 bytes a step to and from the cache.
2. The path first. It is useful alone: 64-bit programs get 64-bit loads and stores in one step (today two) and stores that wait 3 clocks less.
3. Size together: **3,850 to 4,350 LUTs, 2,100 FFs, 4 DSPs, 2 block RAM tiles** (section 5). The critic expects **4,500 to 5,300 LUTs** (1,400 to 1,600 slices; `T087-critic.md`): plan with that. That needs space from F02: on paper it fits, by empty slices it does not.
4. Gain: most loops with their data in the cache run 2 to 4 times as fast as 64-bit AMMX today, and about twice as fast as 64-bit code on the new path. Texture look-ups only 1.4 times.
5. An integer instruction beside a V instruction gains 0 to 1 clock a turn (0 to 17 %): last step, dropped if the issue logic gets too slow.

## 2. The instructions
Source: `~/work/amiga/ApolloKnowledgeBase` at 3d0baf5 (core 13012, alpha), `decoder/ammx.md` and the pages under `core/cpu-68080/prm/ammx/` (last column). Facts only. **Every page is still marked "not tested"**; the second source is their test program `tools/v4/tests/ammx-128bit/test.c`, which has the expected bytes of each instruction.

Word 1 `1111 111A BD EEEEEE`, word 2 `bbbb dddd cccccccc`. A register's number is 16 x its fifth bit + the field: B belongs to bits 15-12, D to bits 11-8, A to the EA register.
Bit 6 of word 2 is 1 for the 128-bit form, 0 for the 64-bit one. No instruction changes a flag. Any address is allowed. Byte 0 is the one at the lowest address. a = the operand EA.

| Code | Name | Result | RiVA | Demos | Page |
|---|---|---|---|---|---|
| `43` | VLOADM | Count + 1 registers from 16 bytes each. First register B:15-12, Count D:11-8 | yes | yes | vloadm |
| `45` | VSTOREM | the same to memory | yes | yes | vloadm |
| `44` | STOREMask | bit 15-n of Dn (number in D:11-8) = 1: byte n of b is written | 8-byte columns | ends of runs | storemask |
| `41` | SPLATB, W, L | bits 15-12 = 4, C, 8: the lowest byte, word or long of D0-D31 (A is the number's bit 4), or 1, 2, 4 bytes in memory, to all lanes | yes | yes | splat |
| `46` | PACKUSWB | the 8 words of d, then the 8 of b, each limited to 0..255, to `<ea>` | yes | yes | packuswb |
| `47` | PACKPIX | 8 pixels of 32 bits to RGB565; order d high, b high, d low, b low | 16-bit output | Intrinsic | packpix |
| `48` `49` `4A` | VAND, VOR, VEOR | | yes | yes | vlogic |
| `4B` `4C` | VANDN, VNOR | (not a) and b; not (a or b) | | Masagin | vlogic |
| `4D` | BSEL | (a and b) or (d and not b) | | | bsel |
| `4E` `4F` | C2P, P2C | word n of d = bit 7-n of the 16 bytes of a; and back. b field 0 | | AGA versions | c2p |
| `50` `51` | VADD.B, .W | wraps | W | W | vadd |
| `52` `53` | VSUB.B, .W | b - a, wraps | W | W | vsub |
| `54` `55` | VADDus.B, .W | unsigned, at most 255 or 65535 | dither | as min | vadd |
| `56` `57` | VSUBus.B, .W | b - a, unsigned, at least 0 | B | as max | vsub |
| `58` | VMUL88 | signed words, bits 23-8 of the product | yes | yes | vmul |
| `59` | VMULA | 4 pixels: a + (b x a's alpha >> 8), at most 255; alpha 255 gives b; alpha of d = 0 | | | vmula |
| `5A` `5B` | VMULHW, VMULLW | signed words, bits 31-16; bits 15-0 | | yes | vmul |
| `60` | UNPACKPIX | 8 pixels RGB565 to d:d+1; d has pixel pairs 1 and 3, d+1 pairs 2 and 4; upper bits repeated below, alpha 0 | | | packpix |
| `61` | UNPACKBUSW | 16 bytes to 16 words in d:d+1; the b field is ignored (Apollo's test has 3 there) | yes | yes | packuswb |
| `62` `63` `64` | MERGEB, W, L | b0 a0 b1 a1 ... into d:d+1 | yes | yes | merge |
| `68` | VAVG.B | (a + b + 1) >> 1, unsigned | yes | | vavg |
| `70` `71` | VLSR1, VLSL1 | all 128 bits by 1; bits 15-12 = 1 | | Masagin | vshift |
| `40` `42` | DATASTM, DATALDM | Count + 1 long words, D0-D31 | | | datastm |
| `80` `82` | ADDRSTM, ADDRLDM | the same, A0-A15 (A8-A15 are our B0-B7); B, D and bit 6 make no difference; A = 1: the base is A8-A15 | | | addrstm |
| `3E` `3F` | TEX, REX | a byte at An + X + Y x Dm to, or from, Dn; X and Y are 16.16; a third word `1 yyy 000000001 xxx`. EA mode 101 or 110, both work. Bit 6 is 0: not vectors | | textures | tex |

42 forms in Apollo's sheet: 36 on V registers, 4 register lists, TEX and REX.

**EA modes.** Tested by Apollo: V0-V31 (modes 000 and 001, with A), (An), (An)+, #imm (4 words; both halves of the register get them). From their manual only: -(An), d16(An), d8(An,Xn). RiVA needs d16(An).
**Exceptions.** A code not in the table: line F, vector 11, as unknown 64-bit codes do now. A fault in an operand leaves no register changed and the instruction starts again. A list may have written some registers by then: harmless, they are written again, and the base register moves last.

**Not described by Apollo; our choice, to be listed in `doc/ISA.md` section 8:**
| Point | Ours |
|---|---|
| #imm with four words that differ | both halves get the same four |
| d:d+1 with d = 31 | line F |
| ... with an odd d; or d or d+1 the same as a or b | works; operands are read first |
| StartReg + Count over 31 | line F |
| A b field that is not 0 in UNPACKPIX, C2P, P2C (Apollo: "set it to 0"); other bits 15-12, or B = 1, in `41`, `70`, `71` | line F |
| abs.W, abs.L, and PC-relative for operands that are read | work, as for the 64-bit form |
| A = 1 with an address mode, but for ADDRSTM and ADDRLDM; #imm or PC-relative as destination | line F |
| ADDRSTM, ADDRLDM: StartReg + Count over 15 | line F |
| A list whose base or index register is in the list | stored: the value before the instruction; loaded: the address is worked out first, and with (An)+ or -(An) the base gets the new address, not the value loaded |
| DATALDM, TEX: bits 63-32 of our data registers | kept |
| SPLAT #imm: Apollo's sheet lists it, no page says how many words follow | line F: a wrong guess would run data as code |
| SPLATB (A7)+, -(A7) | by 2, as the 68020 |
| PACKPIX to a V register | works, as PACKUSWB, the only page that says so |
| STOREMask to a V register; the lists with a register or #imm as `<ea>` | line F |
| TEX, REX: bits 31-8 of Dn after TEX; sign of X and Y; width of Dm | kept; signed; 32 bits |
| TEX, REX: another third word; A = 1 (B registers are "not allowed") | line F |
| VMOVE8 from or to a V register (which half, and the rest); a counted move to a V register (the rest) | vector 4 |
| VMOVE16 and the counted moves, AA or BB not 0 with an address mode | as a mode outside the list, below |
| The same An twice in a move | both addresses from its value before; then it moves once, as `$F620` |
| A counted move: more than 15 in the masked forms | 16 bytes, as VMOVE16C; the count is the whole long word, unsigned |
| V registers after a reset | undefined (0 in simulation) |
| The frame of an access fault in 16 bytes | as if it were long words |

There is **no** minimum, maximum, compare, byte permute, shift by more than 1, signed saturation or butterfly in the 128-bit set.

**The one true collision in line F**: DATASTM and DATALDM with bit 6 clear are `00` and `02`, and `02` is our 64-bit TRANSHI. It stays TRANSHI, `00` stays line F. Apollo says bit 6 makes no difference, so a program may use the short code; such a program would go wrong here. The other way round would break RiVA. Apollo's own test program is one: it has to be rewritten with bit 6 set.

### Which ones the programs need
No 128-bit list of RiVA was found (`riva-ammx`, branch `ammx128`, has two commits of the original). Counted from the 64-bit code:
- **RiVA, inverse DCT + add, one block, 250 instructions run**: 24 LOAD, 16 TRANS, 36 BFLYW, 36 PMUL88, 36 PADDW, 25 PSUBW, 16 VPERM, 8 PACKUSWB, 53 integer. In 128 bits about 166 instructions (own sketch): mostly VADD.W and VSUB.W (about 80), 24 MERGEW, 18 VMUL88, 16 loads, 12 stores (8 of them STOREMask), 8 UNPACKBUSW, 8 PACKUSWB.
- **RiVA, motion compensation**, 16 pixels: VLOADM, VAVG.B, VSTOREM; both directions: 4 VLOADM, 3 VEOR, 3 VAVG.B, VOR, 2 VAND, VSUBus.B, VSTOREM. Colour blocks are 8 wide: STOREMask, and no gain from the width.
- **Demos** (Masagin, Intrinsic Gravity, Ink): most of their AMMX has a direct 128-bit form. Places in the source without one: signed and unsigned minimum and maximum 18, 24 and 10 (VADDus then VSUBus, one step more); shifts by more than 1 about 30, 0, 0 (VMULHW, VMULLW); VPERM 4, 14, 6 (MERGE, or through memory).

### VMOVE8 and VMOVE16: they can be told apart from CAS and CMP2
Seven moves share opcodes with them (`decoder/int-0.md`, `prm/integer/move16.md`, `move16c.md`):

| Move | First word | Second word | Lies on |
|---|---|---|---|
| VMOVE8; VMOVE16 | `0000 1110 11 nEA` | `0100 01AA BB EA-B`; `0101 01AA BB EA-B` | CAS.L |
| VMOVE16.bm; .wm | the same | `1100 01AA BB EA-B`; `1101 01AA BB EA-B` | CAS.L |
| VMOVE16C | `0000 0100 11 nEA` | `ccccc 1AA BB EA-B` | CMP2.L, CHK2.L |
| VMOVE16C.BM; .WM | `0000 1010 11 nEA`; `0000 1100 11 nEA` | the same | CAS.B; CAS.W |

**Bit 10 of the second word tells them apart.** All seven moves have it set. In CAS (`0000 000 Du 000 Dc`), CAS2 (`Rn 000 Du 000 Dc`), CMP2 and CHK2 (`Rn c 000 0000 0000`) it must be 0. So the whole meaning of the 68020 to 68040 stays, and no assembler makes the other form.
- Apollo does not say how its decoder does it; its sheet lists both forms side by side with these bits.
- Our core does this already for one of them: `m16u` in `ap68080_dlane.sv` takes `$0ED8` with `010101` in bits 15-10 as MOVE16 (An)+,(Am)+. (`doc/ISA.md` 3.1 and row 1 of section 8 still say CAS.L: to be corrected.)
- First word `xxFC` is CAS2 and never a move. Mode 000 is a V register; for CAS and CMP2 that mode is illegal, so nothing is lost.
- Modes: source V, (An), (An)+, -(An), d16(An), abs.L; destination V, (An), (An)+, -(An). The three counted moves have neither (An)+ nor -(An) (`move16c.md`, `move16cbm-wm.md`).
- Other modes keep today's meaning: CAS, CMP2 or CHK2, and where these do not have the mode, vector 4. But second words `0101 01xx` (VMOVE16) are vector 4 today, never CAS.L, and stay so.
- What changes: a CAS or CMP2 with this reserved bit set by mistake, which a 68040 ignores. Same policy as C15 for MOVES.

So **all seven are possible**. With a V register VMOVE16 is VLOADM or VSTOREM of one register; Apollo names it for task switches. RiVA and the demos need none of them.

## 3. The registers V0-V31
- **LUT RAM** (128 of 135 block RAM tiles are in use). Three copies (a, b, store data) of 32 x 128 bits, one write port: 264 LUTs (Y).
- The second result of a pair is written one clock later, out of the operand registers, which still hold a and b: no further latch of 128 bits.
- **Forwarding**: a result is there for the next AMMX step 2 clocks later, as today; for a store 2 later (today 5, `T087-path.md`).
- E0-E23, D0-D7 and V0-V31 never share storage. Register numbers grow from 5 to 6 bits in issue.
- **Interrupt**: the CPU saves nothing. A handler that uses V registers saves them: VSTOREM and VLOADM of all 32, 512 bytes, 32 steps each.
- **Task switch**: AmigaOS saves none of them, as it saves no E registers. Apollo describes a bit in SR that asks a patched ROM to save D8-D31 and A8-A15; V registers are not named. So a program that runs beside others saves them itself, in its task's `tc_Switch` and `tc_Launch`. See question 1.

## 4. What is shared
| Circuit | 64-bit use | 128-bit use | |
|---|---|---|---|
| Adders, 8 x 16 bits, cut for bytes | 4; BFLYW's subtracters the other 4 | VADD, VSUB, us, VAVG (carry in) | shared; BFLYW's own subtracters go away |
| Limits | PADDUS, PSUBUS, PMIN, PMAX | VADDus, VSUBus | lower half shared; PMIN and PMAX only there |
| Multipliers, DSP 25 x 18 | 4 | 8 | shared, +4 DSPs (139 of 240) |
| VMULA | 2 pixels | 4 pixels | shared, no DSP of its own |
| Logic, BSEL, MINTERM's table | 64 bits | 128 bits | shared |
| Words limited to bytes | PACKUSWB | PACKUSWB | lower half shared |
| Order of bytes: TRANS, UNPACK, PACK3216; MERGE, PACKPIX, UNPACKPIX | | | a multiplexer for each form |
| C2P | 8 x 8 | 16 x 8, and back | wiring |
| VPERM, LSLQ, LSRQ | 64 bits | not there | 64-bit only. VPERM in two steps would save about 100 LUTs (E) for 1 clock more: not proposed |

**64-bit instructions keep their clocks or get faster.** Only circuits without a memory of their own are shared: nothing stays in the unit from one instruction to the next.

## 5. Size
yosys for 7-series, one run each. Vivado makes 2,324 LUTs of today's unit where yosys makes 3,299, so x 0.70; other parts of the core gave 0.69 to 0.8.

| The unit | LUTs (Y) | FFs | DSPs | More than today, in Vivado (E) |
|---|---:|---:|---:|---|
| Today | 3,299 | 539 | 4 | 2,324 is the whole unit (M) |
| **Full width, shared** | 5,997 | 1,222 | 8 | +1,900 to 2,150 |
| A 128-bit unit beside today's, nothing shared | +4,802 | +1,148 | +8 | +3,350 |
| Fallback: two passes | 4,554 | 715 | 4 | +900 to 1,000 |
| Fallback: multiplies in two steps | 5,940 | 1,350 | 4 | +1,850 to 2,100: saves nothing |

Sharing saves about 1,350 LUTs. Levels between registers stay at 8, as today (Y).

| Everything | LUTs | FFs | DSPs | Block RAM tiles |
|---|---:|---:|---:|---:|
| Unit with V0-V31 | 1,900 to 2,150 | 680 | 4 | 0 |
| Path of 16 bytes (`T087-path.md`) | 1,310 (Y x 0.70) + 300 (E) | 1,270 | 0 | 2 |
| Decoding, lists, waiting rules (E) | 300 to 500 | 150 | 0 | 0 |
| An integer instruction beside (E) | 50 to 100 | | 0 | 0 |
| **Sum** | **3,850 to 4,350** | **2,100** | **4** | **2** (of 6 to 7) |

This is about 1,500 LUTs more than the interim message of this morning said: it counted a path of 8 bytes. My guess for the risk: with 610 empty slices this does not fit without F02.

**Where timing is at risk**: the cache's tag compare with two lines, the row numbers in front of the data RAMs, the store data in WB (details in `T087-path.md` section 10), and issue, if integer instructions go beside V steps. The unit itself is not on the list.

## 6. Clocks
**Method.** A scoreboard (`~/.cache/v01/loops/model.py`, `model2.py`, not in the tree): one AMMX step a clock, in order; the steps of section 7; the distances of sections 3 and 7; integer result to address 3; the loop's branch costs one empty clock.
Checked against nine of today's loops in the core simulator, data in the cache: seven within 7 %, motion across 13 % and the fill 9 % too slow. Crossing a line was measured apart (22 clocks) and taken out. The 128-bit columns use the same loops with the same instructions; IDCT and colour are my own sketches. **No 128-bit code has run anywhere.**

Clocks for 16 bytes, data in the cache, no line crossed:

| Loop | 64-bit today (M) | 64-bit, new path (C) | **Full 128 (C)** | ... and integer beside (C) |
|---|---:|---:|---:|---:|
| Masagin: alpha run of mysticdub, 8 pixels | 64.0 | 56 | **30** | 29 |
| Masagin: fill | 4.6 | 3.0 | **1.5** | 1.25 |
| Ink: blend of two lines | 38.0 | 26 | **13** | 12 |
| Ink: mean of two lines (colour) | 29.0 | 20 | **10** | 9.5 |
| Ink: pressure solver | 58.0 | 42 | **21** | 20 |
| RiVA: motion, half a pixel across | 23.0 | 16 | **8** | 7 |
| RiVA: motion, both directions | 61.5 | 46 | **23** | 22 |
| RiVA: motion, across and added | 28.0 | 20 | **10** | 9 |
| Copy | 12.0 | 6.0 | **3.0** | 2.5 |
| Inverse DCT + add, a block | 566 (433 reordered) | 440 (400) | **223** | 223 |
| YUV to TrueColor, a pixel | 14.0 | 7.2 | **2.3** | 2.2 |
| Masagin: texture look-ups, a pixel (today's figure C too) | 7.0 | 7.0 | **5.0** | 5.0 |

What it says:
- **mysticdub's loop**: 8.0 to 3.8 clocks a pixel. It is instruction for instruction the same loop on 8 pixels instead of 4. Its picture of 46 ms also has edges, gradients, textures and memory, so the picture gains less. The gradient shifts words by up to 7: VMULHW.
- **Motion compensation** in real pictures: 15 of 64 addresses cross a line with 16 bytes. Today each crossing costs 22 clocks; the new path makes it 0. For "half a pixel across" that is about 10 clocks on top of 8 if it is left out.
- **Textures gain little**: a byte and a colour are fetched for each pixel by integer loads, one a clock. TEX fetches a byte with its address made from X and Y, but does not wrap round the texture.
- **Out of the cache the memory decides**: a line takes 440 ns, 50 clocks for 64 bytes; 862 ns with a changed line going out. A copy from memory gains nothing.
- **TrueColor video** is then held up by the card: 6.1 clocks a pixel at 74.5 MB/s, 3.0 in 16 bits. Hence the 16-byte requests.

Fallback figures, in the order of the table, for a path of 8 bytes: 35, 2.5, 19, 14.5, 29, 13, 31, 15, 6, 251, 2.7, 5.0. Two passes through the 64-bit unit with that path: 49, 2.5, 19, 19.5, 35, 12, 36, 15, 5.5, 419, 4.4, 6.2.

One more gain, not in the figures: a multiply takes two steps. Several in a row could go one a clock (a chain of 3 clocks); E: 10 clocks of an inverse DCT, 1 or 2 of Masagin's turn. Look at it in part B.

### RiVA in milliseconds a picture
Board, image i13a, RiVA 0.55 unmodified, 640x360, 751 pictures, no sound, no skipping: **44.1 ms** (M). Goals with sound, as calculated there: 41 ms for 20 pictures a second, 33 ms for all 25.

| Part | Today | (1) Path alone, program of today | (2) Path and 128-bit code |
|---|---:|---:|---:|
| Inverse DCT + add: 1,452 coded blocks | 7.0 | 5.4 | 2.9 |
| Motion compensation, with 0.7 ms for line crossings | 5.9 | 4.3 | 2.4 |
| Uncoded blocks beside coded ones, 1,088 | 0.4 | 0.4 | 0.3 |
| Output to YUYV, 2.25 clocks a pixel (M) | 4.6 | 2.8 to 4.6 | 1.1 to 1.5 |
| **Saved a picture, against today** | | **3 to 5** | **about 11** (7.7 without the output) |
| **Picture time** | **44.1** | **39 to 41** | **about 33** (36.4) |

- **20 a second: the path alone just gets there. 25 a second: only with everything in column 2, and with nothing to spare.** The clock model is up to 13 % off, so 33 is not a promise.
- Blocks and motion are counted (M, libmpeg2, the same film): 403 intra and 1,049 predicted blocks a picture on average. 5,400 is the number of blocks in a picture, most are not coded. With all 5,400 coded the DCT alone would save 6.0 and 16.3 ms.
- Times are counts x clocks (today's M in the simulator, the others C or E). Intra blocks are taken like predicted ones, which is a little too good.
- The output is the weak point. It goes to a YUYV picture of 460,800 bytes. If the cache writes that through, writing takes 6.2 ms at 74.5 MB/s and hides the gain: (1) saves nothing there, (2) about 3 ms, and only with the 16-byte requests. The cache mode of that picture was not checked.
- About 26 ms of the 44.1 are outside this table and stay: memory, Huffman, dequantising, vectors, calls. This run has no TrueColor conversion, so that line of the table above does not count here.

## 7. Pipeline
| | Steps |
|---|---:|
| Register to register; VLOADM and VSTOREM for each register | 1 |
| Operand in memory with the operation | 1 |
| Multiply, BSEL; operand in a register or in memory | 2 |
| Pair d:d+1 | 2 |
| PACKUSWB, PACKPIX to memory | 2 |
| STOREMask | 1, and Dn read from the integer file |
| DATASTM, DATALDM, ADDRxxM | 1 for each long word (2 in one step would be possible: not proposed) |
| #imm | 2 |

- **Issue**: alone in slot 0, as the 64-bit form. Load, load, compute, store go one a clock if the values allow it: a loaded value waits 1 clock for its use, a result 1 clock for the next step or the store. Interleaving two blocks fills both.
- **An integer instruction beside it** (slot 1): possible, as a V step writes no integer register but for DATALDM, ADDRLDM and TEX. Allowed: ADDQ, SUBQ, LEA, MOVE between registers and Bcc; no load or store (one access a clock), and not beside SPLAT Dn or STOREMask, which read Dn. Lane 1's decoder and `pat()` in `ap68080_issue.sv`. The 64-bit form gains the same.
- **Faults**: a step reads all its 16 bytes or none and writes only when it can no longer be killed. So there is no second half that can fail behind a first.
- **Interrupts** between instructions only. Lists are walked like MOVEM; the longest, 512 bytes, is 32 steps, and at worst 9 missed lines (E: 5 us).
- **Two passes**, if ever taken: when d is also a source and a is in memory, load the second half first, then do the first half, or the restart after a fault finds d changed.

## 8. Tests
1. **Model**: `ref/` gets V0-V31 and one function with a case for each code, written from Apollo's pages by someone who does not write the RTL. The bytes of Apollo's own test go into `ref/test_x080.cpp`: the second source.
2. **Emulator**: `~/work/fsuae-openaars` runs our programs with `ref/`'s AMMX function, so it gets the 128-bit form with it. RiVA and the demos can be written and looked at before the RTL is ready.
3. **Unit bench** `tb/unit/tb_ammx128.sv`: corner values (00, 01, 7F, 80, FF in every lane) and 10,000 random operands for each instruction against the model.
4. **Programs**: every instruction, mode and register number (A, B and D set), d = a, d = b, pairs; what must be line F; a fault in each long word; an interrupt at each clock.
5. **Mixed**: two random programs, one in 64 bits, one in 128, switched by a timer interrupt at any instruction; each one's registers compared with a run alone. This proves "shared circuits, separate registers".
6. **Random** in lock step with the model: `tb/tools/gen_ammx.py` takes the 128-bit list from the same table; integer and FPU work around it by `tools/dualrand`.
7. CAS, CAS2, CMP2, CHK2 in every mode: unchanged. VMOVE16 beside them.
8. Switch off: every program clock for clock as today. Switch on: 64-bit programs give the same results, and their clocks are listed.
9. **Planted faults**: a carry between two lanes; VLSR1 losing the bit between the halves; E and V of the same number taken for one register, in forwarding and in waiting; d+1 not waited for; the mask turned round; alpha of VMULA not cleared; B ignored in a list; PACKPIX's order; an integer instruction beside a STOREMask that reads what it writes.
The path's own list is in `T087-path.md` section 11.

## 9. Work split
| | Part | Files it owns | Hours (E) | Waits for |
|---|---|---|---:|---|
| P1 | Path: lanes, both ports, buffer, tags | `ap68080_dcache.sv`, `ap68080_ram.sv`, `acc_t` in `ap68080_pkg.sv`, `tb/unit/` cache bench | 8 to 12 | |
| P2 | Path, core side: 64-bit forms in one step, store data in WB, PACK to memory, FP doubles | AMMX and FPU routines in `tools/ucode.py`, `ap68080_iuop.sv`, `ap68080_agen.sv`, `ap68080_units.sv`, `ap68080_ammx.sv`, `ap68080_exec.sv` | 5 to 7 | its tests: P1's stop 1 |
| P3 | 16-byte requests to the card: jobs of 1 to 4 neighbouring blocks of one line (critic: one block a job costs about 17 clocks against 24 today, so 1.4 times at best). **Measured 2027-01-01 (T087-p3.md): 16 bytes take 24 clocks today, 16 as one block a job, 9.7 to 11.2 with four; about 110 LUTs, all in ap68080_dcache.sv; to be built after P1's stop 2, with two 8-byte stores joined** | `ap68080_biu.sv` and `ap68080_werr.sv` after P1's stop 2 (P1 owns them until then), and the front of the DDR3 in the superproject | 3 to 4 | P1 |
| A | The opcode table, model, emulator | `tools/v128.py`, `rtl/gen/`, `ref/` | 3 to 4 | |
| B | The unit with its bench, out of context | `ap68080_ammx.sv`, `tb/unit/tb_ammx128.sv` | 5 to 7 | A; P2 merged |
| C | Decoding, waiting rules, lists, traps | `ap68080_dlane.sv`, `ap68080_issue.sv`, `ap68080_agen.sv`, `tools/isa.py`, `tools/ucode.py` | 5 to 7 | A; P2 merged |
| D | Programs, random, mixed, planted faults | `tb/asm/t_v128*`, `tb/tools/`, `tools/mutants/` | 4 to 5 | A |
| E | VMOVE8, VMOVE16 and the others. First: `un_d` in `ap68080_commit.sv` tells (An)+ from -(An) by the low 3 bits and adds at most 4, wrong for steps of 8 and 16 | `ap68080_dlane.sv`, `tools/ucode.py`, `ap68080_commit.sv` | 2 to 3 | C |
| G | An integer instruction beside | `ap68080_issue.sv`, lane 1's decoder | 3 | C |
| F | Fits: path and unit out of context, then whole images | | builds | P1, B, C |

At once: P1, P2, A, D. Then B, C, P3. Then E, G.
Points to stop and look: P1 with both ports, out of context (if the tag compare misses 8.8 ns, decide there); an image after P1 to P3; the unit out of context after B (more than 2,600 LUTs of growth is a surprise). If one of them fails, the fallback figures go to Paul: he chooses.

## 10. Text for the core's documentation
> **AMMX in 64 and in 128 bits.** The core runs both forms. The 64-bit form, on E0-E23 and D0-D7, is the one that existing programs use (RiVA, mpega.library, DOpus). The 128-bit form, on V0-V31, is Apollo's new one, here as its alpha core 13012 describes it. Apollo removes the 64-bit form from its new cores.
> **Do not use both in one program.** The two forms share adders, multipliers and the way to the cache, so mixing them gains nothing. Such a program would run on no Apollo core: each has one form or the other. And the 128-bit codes may still change until Apollo releases a core with them.
> Two programs, one in each form, can run at the same time, and an interrupt may use either one: the registers are separate, and nothing stays in the unit between two instructions. AmigaOS does not save V0-V31 at a task switch, nor E0-E23.

## 11. Questions for Paul
1. **V registers at a task switch under AmigaOS.** Apollo describes nothing for them. Recommended: no hardware for it; programs that run beside others save them with `tc_Switch` and `tc_Launch`; demos that take the machine need nothing.
2. **Space.** About 4,000 LUTs and 2 block RAM tiles. Recommended: start with the path (1,600 LUTs, useful to today's programs at once), and begin the unit when F02 has shown where the other 2,500 come from.

## 12. Not known
Timing and fit in a whole chip; the size of control and decoding; whether the front of the DDR3 takes 16-byte writes at once; why PACKUSWB to memory costs 9 clocks today (I234); whether my IDCT and colour sketches are right to the bit (counted, not run); whether a real card gives the bytes of Apollo's pages.
