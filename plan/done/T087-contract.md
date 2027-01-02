# T087: the contract between the parts

2027-01-01. Reasons and figures: `T087-design.md` (unit), `T087-path.md` (path). Who has to change something here tells the other parts first.

## Switches (`ap68080_pkg.sv`, parameters of the core)
| Name | Values | Off |
|---|---|---|
| `LSW` | bytes a step between data cache and AMMX or FPU: 4, 16 | 4 = today's logic, clock for clock |
| `AMMX128` | 0, 1 | 0 = today's logic; codes with bit 6 set are line F |
| `PAIR_V` | 0, 1: an integer instruction beside an AMMX step | 0 |

`AMMX128=1` needs `LSW=16` and `X080` (checked at elaboration). Plain SystemVerilog: RAMs through `ap68080_lutram`, `ap68080_bram` and a true dual port wrapper with 9-bit lanes in `ap68080_ram.sv`; multipliers by inference; Xilinx primitives only behind `XC7`.

## Cache <-> units (`LSW=16`)
| Signal | Width | Meaning |
|---|---|---|
| `ag_t.wide` (new) | 2 | 0: as `size` says; 1: 8 bytes; 2: 16 bytes. With 1 and 2 `size` is long word, for the frames |
| `ag_t.part` | 1 | the pass over the second line: `ea` is 64 higher (`LSW=4`: 4) |
| `ag_t.row1`, `row2` (new) | 11 | DC1: bits 13-3 of `ea` + 8 and + 16; with `part` bits 13-6 are those of `ea` |
| `ld_q` | 32 | as today, always the first 4 bytes of the operand |
| `ld_w` (new) | 128 | EX, with `ld_q`: the operand's first byte in bits 127-120. 8 bytes: bits 63-0 undefined |
| `ld_ex`, `ld_wb` | 1 | never for a wide load |
| `st_w` (new) | 128 | a wide store's data, first byte in bits 127-120, from a register, ONE CLOCK AFTER `st_push` |
| `st_be` (new) | 16 | byte enables of a wide store, bit 15 = first byte, from a register, in the same clock as `st_w`; driven for every wide store. Until then the entry counts as touching all its bytes, covers no load and does not leave; an entry without a byte is taken out without a request |
| `wb_ea`, `wb_ssw` | | as of a MOVE.L at `ea` + 4k, k the first long word of the operand that failed: that address (never the line's start), MA if this long word itself crosses the line's end and its second part is what is forbidden. Operands of up to 4 bytes: as today. Without a fault `wb_ea` is `ea`, for the commit side takes an old An from it. No port `ex_half` |
| `dw_w` (new) | 128 | the store that leaves, first byte of the 16-byte block on top |
| `dw_ln` | 1 | now also: one block of 16 bytes out of the buffer |

Rules
1. One wide access is one group and one pass through DC1 to DC3, at any address inside a line; loads over a line's end too, when both lines are here and DTT0/1 judge them the same.
2. Row of lane l: `ea[13:3]`, plus 1 if `l < ea[2:0]`, plus 1 on port B. The count goes on into the set; in the pass over the second line (`part`, `ea` 64 higher) it wraps inside the line, so a lane has the same byte of the operand in both passes.
3. Port B: wide load of 16 bytes, then a fill, then a store. A store of 16 bytes writes only when DC1 has no load; up to 8 bytes: no load of 16 bytes and no pair of a fill. A fill that cannot wait (the next pair comes, or the tag is written) makes the load a conflict: neither tag nor `got` is ever ahead of the data. A write-through store of a line that is here goes to the bus in the clock its bytes enter the RAMs, or later.
4. A store is one entry of the buffer, two if it crosses a line (`push2`). Entry: line, first byte, last byte, data by address modulo 16 with a mask of the bytes to write, ways, `loc`, `winfo`. The data of a wide store come a clock later: until then it neither leaves nor forwards.
5. A wide store forwards from the buffer only, to loads of up to 8 bytes that lie in this one entry, and never if it leaves bytes out. Every other overlap: conflict; loads of 16 bytes take nothing by forwarding. Integer store to integer load: as today, in every stage.
6. Not cachable: long words on the bus, lowest first, each once.
7. All bytes or none: a killed group has written no register, no An and no entry.
8. Loads over a line's end read both lines at once through a second copy of the tags (`TWO_LN`, a parameter: 0 takes every one in two passes). If the second line is in the first set (a 16 KB border, so every 16 MB border too), not here, or on its way, the second pass does it, and cachability and DTT0/1 are judged for that line's own address.
9. The commit port (simulation) reports a wide store as one: `st_size` 3 (8 bytes) or 4, `st_be` as above.
10. A store of 8 or 16 bytes into the 64 bytes of the registers that name something (`$DFF240`, `$DFF1C0`) is not taken apart: first everything goes to memory, and then the unit's names count as not known, so every later store is write-through until the CPU has named them with stores of up to 4 bytes or the unit has been idle for 2^`EXT_IDLE` clocks. Right, but slow. No program of ours does it (looked through: masagin, demo-intrinic, elemental-square-garden, maggie-samples-rtg).
11. The bus port (`mem_*`) does not change. A 16-byte write uses the signals of `LINE_WB` with one block.

## Microcode
| Routine | `LSW=4` | `LSW=16` |
|---|---|---|
| `AM_M` | LDH, EXM | EXM, wide 1 |
| `AM_BM` | LDH, BSM, BS2 | BSM, wide 1; BS2 |
| `AM_2M` | LDH, EXM, SEC | EXM, wide 1; SEC |
| `AM_ST` | STH, STL | STQ, wide 1 |
| `AM_PS` | STH, STL | PKL (to the unit's store register), STQ from it |
| `AM_PR` | STH, STR | STR |
| `FPU_K_LD8` | LD, LAST | LAST, wide 1: a = bits 127-96 of `ld_w`, b = 95-64; `cond 10` with it |

`AM_SM` (STOREC, STOREM, STOREM3) stays: two read-modify-writes of a long word. The first may be in memory when the second faults; the repeat after RTE gives the right result. Every other store of up to 16 bytes writes all or nothing (a list: each register).

**Distances that issue keeps** (between leaving RR): AMMX result to AMMX 2; to store data 5 with `LSW=4`, 2 with `LSW=16`; to D0-D7 read by an integer instruction 4. The unit's result must lie in a register at the start of the store's WB when the store left RR 2 clocks later.

**Store data, `LSW=16`.** A uop that leaves RR in clock r is in EX in T = r + 5 and in WB in r + 6. The store's register is read in WB and goes into `st_w` at the end of that clock:

| Store behind the step that makes the value | The value is in |
|---|---|
| 1 | nowhere yet: held for a clock in RR, as any AMMX step that reads it |
| 2 | the unit's result, T + 3 (`r`) |
| 3 | the register behind it, T + 4 (`wq_r`) |
| 4 and more | the register file |
| 1, a store of PKL's result | the value on its way into the latch; later the latch. So no hold |

The lower half of D0-D7 is in the integer file and comes through EX; at 2 and 3 it is taken from the unit too, and the store does not wait for the late result.

**PACK.** 64-bit form: port a = register b (bits 15-12), port b = register d; 128-bit form: port a = register d, port b = register b. The first half in memory is pack(a) in both (64 bits: b's words first; 128 bits: d's). PACKPIX: two pixels each of a, b, a, b.
STH and STR with a PACK are one step for a and b. STR also writes the register `<ea>`; STH only leaves the result for `st_pk`. It may lie in the result register, held until the next AMMX step: PKL and its store are neighbours in the routine, and nothing can come between them (a store issued again comes alone).

**Ports of the unit** (`ap68080_ammx.sv`, `ap68080_ammxv.sv`): in T `sub_n`, `opw_n`, `ext_n`, `ldw_n` (a load comes with the step), `v_n` (128-bit form); in T + 1 `ex_v`, `sub`, `opw`, `ext`, `av`, `bv`, `ldw`; in WB of a store `st_ra`, `st_pk`, `st_lo` (the integer file's half of D0-D7) and out `st_rd`; one clock later `st_be`, from a register. `res` in T + 3.

## One table of opcodes
`tools/v128.py` is the only place with 128-bit opcodes. A line: name, code (word 2 bits 7-0), B and the b field (a register, ignored, or the one value allowed), kind (`EA_B_D`, `EA_D`, `PAIR`, `STORE`, `LIST_V`, `LIST_D`, `LIST_A`, `SPLAT`, `MASK`, `TEX`), operation, bytes in memory.
It writes `rtl/gen/ap68080_v128.svh`, `ref/gen_v128.h` and `tb/asm/v128.i` (macros). The seven moves between CAS and CMP2 have a table of their own there. When Apollo moves a code, this file changes and nothing else. `00` and `02` with bit 6 clear keep today's meaning.

## Decoder -> issue -> unit
- Register numbers have 6 bits: 0-31 as today's wide file, 32-63 = V0-V31. Waiting and forwarding compare all 6.
- A uop has `v` (128-bit form) and a step: EXV (operation, also with a wide load), BS1 and BS2 (multiply), SEC (second result of a pair), PKL, STV.
- SEC takes a and b from the operand registers. They load with `ex_v` and a step other than SEC: SEC has `ex_v` too, and would overwrite them in T+1 before it uses them in T+2.
- The second register of a pair is d + 1 over all 5 bits, with the carry into bit 4 (V15:V16). The 64-bit form keeps its `d OR 1`.
- BSEL reads a, b and d, the unit has two read ports at that time: two steps, BS1 and BS2, as in 64 bits.
- STOREMask, one step: V[b] goes the way of every store (third copy, DC2), Dn through port a. The unit reads it in WB and has `st_be` in a register one clock later, with `st_w`; all ones with every other store.
- Lists: a walker of their own (start, count, offset up to 512 bytes; MOVEM's has an 18-bit mask and a 7-bit offset); the base register moves with the last step; no interrupt inside.
  - **Held back to the end** (critic, for C): a base or index register that DATALDM or ADDRLDM loads, as MOVEM does with `mv_tb` and `mv_ti`, else the restart after a fault works out another address; and A7 in ADDRLDM, else the frame of a later fault goes to the new stack pointer.
  - **Interrupts wait for the whole list** (for `doc/ISA.md`): about 5 us from cached memory, but 32 V registers to or from chip RAM are 128 long words, about 73 us (calculated at 570 ns each; MOVEM: at most 9). Rare, left as it is.
- **Operands in data registers.** D0-D7 are in the low file, D8-D31 (E0-E23) in the wide file inside the AMMX unit; the register's number tells which, so each of these forms needs both ways.
  `v128_dec` marks the field: `dn_ea` (SPLAT: mode 000, 001 and A), `dn_d` (STOREMask), `dn_b` (the lists), `dn_b` and `dn_d` (TEX, REX); `vmove_dec`: `cnt`.

  | Form | D0-D7 | D8-D31 |
  |---|---|---|
  | SPLAT, STOREMask | low file, operand a of the integer side (as today's STOREM has its mask) (`ARCHITECTURE.md` 8) | wide file, read port a with the field's number (STOREM's mask goes that way today, step MSK; there is no port d), bits 31-0. V operands come from their own RAMs, so port a is free in this step |
  | DATASTM, DATALDM | low file, as MOVEM | wide file: the store's copy; bits 31-0 written, 63-32 kept |
  | TEX, REX (Dm, Dn), the count of the counted moves | low file | wide file through the temporaries T4 and T5 (`PRE_*`, `POST_*`), as other integer instructions with E registers |

  Waiting: 0-31 in the 6-bit number is the data register for both files, so one compare covers both. A result for D0-D7 that is still on its way comes by the integer side's forwarding, for D8-D31 by the unit's.
- ADDRSTM, ADDRLDM: B, D and bit 6 are not looked at; A = 1 takes the base from A8-A15 (our B0-B7); registers 8-15 are B0-B7.
- No register inside the unit carries a value from one instruction to the next.
- **An integer instruction beside an AMMX step** (`PAIR_V`; critic, for G): never beside a 64-bit step whose d is 0 to 7 if it writes the same register. The step writes D0-D7 late, so the younger result would be overwritten, and `l_hold` compares with earlier groups only. Simplest: no partner for a 64-bit step with d = 0 to 7.

## CAS, CMP2 and the moves
`$0AC0`, `$0CC0`, `$0EC0` (never `xxFC`) and `$04C0` with bit 10 of word 2 set, in the modes of the design's section 2 (the counted ones without (An)+ and -(An)): the 128-bit moves. Everything else there is as now: CAS, CAS2, CMP2, CHK2, or vector 4, also for other modes of `0101 01xx` at `$0EC0`. With `AMMX128=0`: today's decoding, `m16u` included.

**As built (part E).** A move to or from one V register is VLOADM or VSTOREM of one; the others have routines of their own (`VMV_*`): the operand to the unit, the store out of it, and the source's register last. No address register moves before the store, and the store's own moves with it,
so the instruction starts again with all registers as they were, and `un_d` in `ap68080_commit.sv` is never used by them: it stays as it is (right for steps of 1, 2 and 4, which are all that come to it). Whoever lets a register move by 8 or 16 in front of another access of the same instruction has to repair it first.
`tb/asm/t_v128_mvflt.s` looks at both registers in every handler. Lists: a register of the wide file is stored in 5 clocks, not 1.

## Traps
Line F, vector 11, PC of the instruction, decided in the decoder before any access: a code not in the table; a fixed field with another value; StartReg + Count over 31 (ADDRSTM, ADDRLDM: 15); d = 31 for a pair; A = 1 with an address mode, but for ADDRSTM and ADDRLDM; #imm or PC-relative as a destination; SPLAT #imm; a V register as `<ea>` of STOREMask, a register or #imm as `<ea>` of a list; TEX and REX in other modes than 101 and 110 or with another third word. What Apollo leaves open is in the design's table.

## Done means
Path: `T087-path.md` section 11. Unit: `T087-design.md` section 8. Both: with the switches off every program of `tb/run_tests.sh` takes today's clocks, and the 64-bit AMMX tests pass with them on.
