# T087, the critic's notes

2027-01-01. Read from the code at a4c7500 and the design; nothing was simulated or built. Figures are calculated unless marked M (measured by others).
**Verdict: GO WITH CHANGES.** Nothing found speaks against the idea. The design had holes that would have given wrong data; each has a small cure.

## 1. Sequences that go wrong with the design as first written
Clock numbers count from the clock named 0.

1. **Store 3 or 4 clocks behind its maker.** 0: VADD to v1 leaves RR. 3: VSTOREM v1 leaves RR. 6: the store reads v1 in DC2, old. 8: the result is there (`r`). 9: store in WB; the result is in `wq_r` now, and "the step 2 in front" is another one. Old data is stored. With distance 4: read at 7, WB at 10, the same. Cure: 2 takes `r` in WB, 3 takes `wq_r` in WB, 4 takes `wq_r` in EX; or hold 3 and 4.
2. **Tag before data.** 0: last beat of a fill, second half of a pair; a wide load has port B. 1: `dr_done`: valid tag written, `filling` falls; another wide load has port B, the pair waits. 2: a load of these 8 bytes hits and reads the old row. Worse: a store into them leaves at 4, the pair is written at 5 over it. Cure: tag, `filling`, `got` and the end of the fill wait for the last pair.
3. **Write-through store without a port.** 0: bus unit idle, `dw_rdy` high, a 16-byte store at the head, a load in DC1. The bus unit takes it, `pop` is true, the RAM ports are the load's. Memory is new, the line is old. Cure: `dw_v` only when the ports are free.
4. **Refused request.** 0: the bus unit takes the entry, `pop`. 4: `mem_lno`. The entry is gone, the bus unit has 32 bits of it. Cure: the entry stays until `w_end` without a refusal.
5. **Snoop beside a late end of a fill.** The unit's write is compared with the line on its way while `filling` and one clock more (`fl_q`). If only the tag write is put off (cure of 2 done by half), a write in that gap is missed and the old line stays valid for good. Cure: put off all of them together.
6. **Two names in one store.** STORE to `$DFF250`: `kept` has one write port, `k_a` picks one name. The texture is not marked, its dirty lines are not pushed, Honig reads old memory. With `LSW=4` it was two steps.
7. **STOREMask, then a load of a byte that was not written.** The entry says "first to last", the load is covered, and gets a byte that was never stored. Cure: 16 byte enables in the entry; a masked entry never covers; none at all: no push.
8. **Second pass with + 64.** 16 bytes at `$35`: lanes 0-4 want `$40`-`$44`; row 6 + 2 with a carry is `$80`. Cure: bits 5-3 wrap in that pass.
9. **SEC.** Its own `ex_v` overwrites a and b in T+1, and it uses them in T+2. Cure: `ex_v` and not SEC.

No deadlock found: a full buffer stops issue, so DC1 empties and a 16-byte store gets both ports; a conflict goes round until the store has left, and nothing else enters in between. In the last of two passes only lanes that `hold` lacks may ask for a hit, or it goes round for ever. Watch: the port choice must look at `mnt` too, whose reads have no `d1_v`; today `shut` and the empty buffer keep stores away.

## 2. Exceptions
- One group, all or nothing: holds for loads, stores and FP doubles. Nothing can kill the group between its passes but an older store's bus error, and that path exists.
- SSW.MA is set when the failing **long word** lies over the line's end, not when it is "not the first": k = (64 - ea[5:0]) >> 2, FA = ea + 4k, MA = ea[1:0] != 0.
- `un_d` (commit.sv) reads `wb_ea` in every committing step: add 4k only on a fault. It cannot tell (An)+ from -(An) with steps of 8 or 16: matters for VMOVE8/16 from memory to memory.
- Lists: base, index and A7 held back (contract).
- The commit port is too narrow for lock step: 64 bits of data, no byte enables, no names for V registers.

## 3. Timing
Worst path today (M): 8.455 ns, slack 0.264, 9 levels, 78 % wires, from the AMMX unit's `lo_q_reg` to an operand register of exec.

- **Two-line tag compare: credible, not the worst risk.** Today: RAM without output register, compare of 19 bits (2 levels), "may be used / on its way" (1), way select with the forwarding gate (1): 4 levels. The second line adds no level if each lane's choice of line is a register made in DC1, already crossed with ea[6] for even and odd sets: the last LUT then has h1, h2, choice, gate. What grows is wires: 64 select registers for 32, two compares a way. About 2.1 ns for the RAM (data sheet, from memory), 0.4 logic, 4 to 4.5 wires: 6.5 to 7 of 8.8.
  The danger is beside it: C_CROSS did not depend on the tags and now does. Put "line 1 not here", "line 2 not here" into registers and decide in DC3, where miss3, ev3 and fl3 are combined already.
  If it misses all the same: predict nothing; let crossings alone take one more clock. A second-line predictor costs more than it gains.
- **Store data from the unit in WB: the worst risk.** Today's worst path begins with the same wires: `lo_q`, 1.656 ns of wire, LUT, 2.211 ns of wire, and 4.4 ns are gone when the result arrives near exec. Then source choice, turning (2 levels), entry: about 3.3 to 3.8 ns. That leaves 0.5 to 1 ns, for 128 bits, in a full chip. And the contract's "in a register at the start of WB" is not true: `r` is chosen from three registers; moving the choice in front of them lengthens T+2, 8 levels already.
  Instead: line, bytes and ways enter the buffer in WB, **the data one clock later** (a register behind the source choice). A wide entry may not leave or forward in that one clock. No clock lost in a loop.
- **Rows in DC1**: make row + 1 and + 2 in AG with sums of their own, as `ag_de` does for the low 6 bits. Not behind the address sum.
- The result bus to the integer side is today's worst path; the wider result multiplexer feeds it. Only 64-bit steps, TEX and the D lists need it: take it from the 64-bit half in front of the 128-bit-only choices.

## 4. Block RAM
"2 tiles more" is right: 32 RAMs of 2K x 9 are 16 tiles as today, each with both ports; tags 4 x 18 Kbit more. 128 of 135 becomes 130.
- Both ports in READ_FIRST. A clash of a read with a write in the same byte never matters (that byte is forwarded, or the load comes again), but an assertion should say so; on Intel "don't care" will do.
- Two writes to one RAM need two processes or one with both; `always_ff` in two places is not legal. Written so that Vivado, Quartus and Verilator all take it: first thing to try.
- If the 2 tiles are needed: a tag is 18 bits and valid. With one tag value kept for "not valid" it fits a 1K x 18 true dual port RAM, second port for line 2, which loses to a tag write. 0 tiles, no even and odd halves. Only as a fallback.

## 5. Instructions
Checked against the pages at 3d0baf5: VMUL88, VMULHW, VMULLW, VMULA (and its test), PACKUSWB, UNPACKBUSW, PACKPIX, UNPACKPIX, MERGEB/W/L, C2P, P2C, VSUB/VSUBus, VAVG, BSEL, STOREMask, VLOADM, VSTOREM, the moves. Codes, order of operands and results agree. Differences were in EA modes, ignored fields and data registers (part A has them).
- **Bit 10 claim: right.** CAS, both extension words of CAS2, CMP2 and CHK2 have 0 there (also in Apollo's sheet); CHK2's own bit is 11, which the counted move uses for its register, but only with bit 10 set.
- BSEL reads three registers: 2 steps, not 1.
- TEX and REX need a product Y x Dm, two sums and temporaries: no part has them and no figure counts them.

## 6. Size
The unit's factor 0.70 is fair (its LUT RAM, which cannot shrink, was 408 of 5,997; taken apart the result is +1,970). For the path nothing supports it: multiplexers and turning shrink less. At 0.8 to 0.85 the path is 1,500 to 1,600 and not 1,310.
Not in the sum (my estimates, LUTs in Vivado): store data at distance 3 and 4, 100-200; byte enables with their turning, 60-100; second compare with 7 older stores and the line on its way, 80-120; cutter for 16 bytes in the bus unit, 80-130; jobs of several blocks, 50-100; D8-D31 as operands, lists with registers held back, 80-150; the moves, TEX, REX, 100-200.
**Sum: 4,500 to 5,300 LUTs**, not 3,850 to 4,350. At today's 3.3 LUTs a slice that is 1,400 to 1,600 slices; 610 are empty. F02 must find about 1,000 slices, or the order of section 8 is followed.

## 7. Gains that are too good
| Claim | Why | More likely |
|---|---|---|
| A crossing load costs 0 | only when both lines are here. RiVA reads reference pictures larger than the cache, block by block to the right: the second line is mostly the new one. Then it is today's way | most of the 0.7 ms a picture stays |
| RiVA about 33 ms | the line above, and the output | 34 to 36: 25 pictures a second not reached |
| Card up to twice as fast | 12 clocks a block is the mean of a job of 4; one block alone about 17 or more against 24 | 1.4 times alone, 2 in jobs of 4 |
| Masagin's alpha run 64 to 30 | its picture is larger than the cache: + 24 clocks for 16 bytes (97 a line, M) | 88 to 54: 1.6 times |
| Half a pixel across 23 to 8 | + 37 for 16 bytes (12 read, 24 read and written back) | about 65 to 45: 1.4 times |
| Texture 7.0 to 5.0 | the model leaves out the way from a V register to D registers: a store, 4 loads, and about 10 clocks if the first load comes too early | 5.6 to 6.9: nearly nothing |
The ratios between 64 and 128 bits in the cache look sound.

## 8. Changes, by part
- **P1** `ap68080_dcache.sv`, `_ram.sv`, `_biu.sv`, `_werr.sv`, `acc_t`, `commit_t`: 2 to 8 of section 1; line, first and last byte in place of `ie`, `io`, `be`; the 16 KB rule alone decides about two passes; C_CROSS decided in DC3; data one clock behind its entry; contract rule 5 for wide stores only.
- **P2** `ap68080_agen.sv`, `_exec.sv`, `_ammx.sv`: 1 of section 1; + 64; rows in AG; narrow tap for the integer result.
- **P3**: jobs of several blocks, after a measurement.
- **B** `ap68080_ammx.sv`: SEC; BSEL in 2 steps; d + 1 with its carry. **C** `_issue.sv`, `_agen.sv`, `ucode.py`: lists. **E** `ap68080_commit.sv`: `un_d`. **G**: no partner for a 64-bit step with d = 0 to 7.
- **Order if space is short**: P1 and P2 without the second tags first (22 clocks for crossings stay, 2 tiles and about 150 LUTs less), then the unit. G, E, TEX and REX last.

## 9. When to stop
- P1 and P2 out of context together, **with the unit's place fixed away from the cache**: store data or tag compare over 8.0 ns means the whole chip will miss. Alone and free to place they say nothing.
- More than 1,900 LUTs for path P1 + P2, or the unit over + 2,600: back to Paul with the fallback figures.

Not checked: the ref/ model; part A's table; FP extended; the DDR3 front itself; the yosys circuits beyond reading them.
