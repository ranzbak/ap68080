# Instruction set and programmer's model

The contract, in order of rank:

1. **A 68040 without its MMU.** Everything a program can observe on an MC68040 is the same here, except
   address translation and the FPU's precision (64 bits, C1): instructions, addressing modes, condition codes (the undefined ones too, as the cputest
   corpus pins them), exceptions and stack frames, trace, MOVEC registers, CACR/CINV/CPUSH, MOVE16, the FPU
   with its 68040 frames and its unimplemented-instruction traps. Reference: MC68040UM (superproject
   `doc/MC68040RC25A.PDF`), M68000PRM, and the AP68040's `doc/STATUS.md` section "Behaviour notes".
2. **68080 additions**, for code that only a 68080 can run: AMMX, the E and B registers, the BANK prefix, the new
   integer instructions. AMMX code written for this core runs unmodified on a real 68080. No instruction or
   encoding is invented here. A word that is not documented well enough to implement correctly traps (vector 4
   or 11, as on a 68040).
3. **68060 instructions** only where 68080 software or the 68080 documentation uses them (section 5).

Where 1 and 2 cannot both hold, section 6 lists the case and the choice. Sources are marked **PRM** (the 68080
PRM as generated in `ApolloKnowledgeBase/core/cpu-68080/prm/`), **DS** (the decoder sheet of development Core
12900, `.../decoder/`), **G** (statements of the core developer recorded in that knowledge base), **UM** (Motorola).
Paths below are relative to `~/work/amiga/ApolloKnowledgeBase/core/cpu-68080/`.

## 0. Editions of the 68080 documentation

| Edition | Where | Used for |
|---|---|---|
| Official manual, December 2024 (`ac68080.pdf`, docs.alexrp.com/m68k/ac68080.pdf) | cited as **PDF**, chapter names | The older text. Chapter "The 080 Integer Unit": a second pipe (two instructions in parallel), 16 instruction bytes per clock, registers 64 bits with 32-bit integer operations, bit fields reaching the upper half "for now", the list of instructions that take E registers. Chapter "The 080 Floating Point Unit": 64-bit format, fewer mantissa bits on older cores, the microcoded functions and E23. Chapter "Apollo bit": the Line A instructions become valid with SR bit 11. |
| PRM as generated in the knowledge base (`prm/`) | **PRM** | The newer text; same content for everything this file builds. Where the two differ (Line A valid under the Apollo bit against "in no released core"; three pipes named against two in the PDF), the knowledge base records the core developer's statement, which this file follows. |
| Decoder sheet, development Core 12900 (`decoder/`) | **DS** | Encodings and "implemented / planned / discontinued", no semantics. |

No decision in this file depends on a difference between the PDF and the PRM pages.

## 1. Registers

| Registers | Width | Notes |
|---|---|---|
| D0-D7 | 64 | The 68040 sees the low 32 bits. No 68040 instruction changes the upper half. (On the 68080 the bit-field instructions do, `pitfalls/bitfield-clobbers-upper-half-of-dn.md`; nothing may rely on it, so we do not copy that.) |
| E0-E23 (= D8-D31) | 64 | Reached through BANK and the AMMX register fields. Undefined after power-up; reset does not clear them. |
| A0-A7, USP, ISP, MSP | 32 | As the 68040, M bit and both supervisor stacks included. The PRM draws them 64 wide; only LOADI and STOREI with an A or B register number could touch bits 63-32, so they do not exist here (section 8, 5). |
| B0-B7 (= A8-A15) | 32 | Long data and AMMX addressing only (`prm/b-registers.md`). |
| PC, SR, CCR, VBR, SFC, DFC, CACR | | As the 68040. SR bit 11 is the Apollo bit (section 6). |
| FP0-FP7, FPCR, FPSR, FPIAR | 80 | As the 68040. |
| FP8-FP31 | 80 | `FPU_BANK` only (T082): named by a BANK prefix in front of an FPU instruction, where Apollo's cores before 12969 have E0-E23. Not the same storage as E0-E23 here (section 8, 24). Undefined after power-up; reset does not clear them. No other instruction knows them: FMOVEM, FSAVE and FRESTORE leave them out, so a task switch does not keep them. |
| ITT0/1, DTT0/1 | 32 | As the 68040 (section 4). |
| TC, URP, SRP, MMUSR | | Section 4. |
| V0-V31 | 128 | 128-bit AMMX only, parameter `AMMX128`, in work (T087), section 3.2a. Undefined after power-up; reset does not clear them. |

What software can observe of "64-bit data registers": only AMMX instructions and MOVEX/PERM-class moves see
bits 63-32. So the upper halves live in a register file of their own with one write port, used by the AMMX unit
only (`ARCHITECTURE.md`, "Register files").

## 2. The 68040 base

Every opcode form of the MC68040, from the AP68040's decoder tables (`tools/isa.py`, checked word by word against
the pattern decoder by `tb/build_decode.sh`). The yardstick is in `VERIFICATION.md`: the cputest 68040 corpus
and the AP68040 programs, with the exceptions listed there one by one.

Hardware FPU subset as the 68040: FMOVE, FMOVEM, FMOVECR (traps as on the 040: it is unimplemented there),
FABS, FADD, FSUB, FMUL, FDIV, FSQRT, FNEG, FCMP, FTST, FBcc, FDBcc, FScc, FTRAPcc, FSAVE, FRESTORE and the
single/double rounding forms. Everything else takes the unimplemented-instruction frames that 68040.library
expects.

## 3. 68080 additions

Status: **build** = documented well enough, in the plan; **have** = in the core with tests (at first: what the AP68040 has);
**trap** = not built, takes the 68040's exception; the reason is in section 7.

### 3.1 Integer

| Instruction | Encoding source | Semantics source | Status |
|---|---|---|---|
| Bcc.S+, BRA.S+, BSR.S+ (odd 8-bit displacement) | PRM `prm/integer/bcc-s-plus.md`, `branches-and-prediction.md` | PRM | have |
| DBcc.L (odd displacement word: 32-bit counter) | PRM `prm/integer/dbcc-l.md` | PRM | have |
| ADDIW.L, CMPIW.L, MOVIW.L | PRM `prm/integer/addiw.md`, `cmpiw.md`, `moviw.md` | PRM | have |
| EXTUB.L, EXTUW.L | PRM `prm/integer/extub-extuw.md` | PRM | have |
| MOVE16 `$F600`-`$F627` at any address (the 68040 ignores bits 3-0) | PRM `prm/integer/move16.md` | PRM; section 6, C21 | have |
| MACL family (MAAC, MSAC, MASAC, MSSAC, MAAAC), ACC0/ACC1 through MOVEC $81C/$81D | PRM `prm/integer/mac.md`, DS `decoder/int-4.md` | PRM | have |
| MOVE SR,<ea> and MOVEC Rc,Rn in user mode; ORI #$800,SR / ANDI #$F7FF,SR in user mode | PRM `prm/integer/move-sr.md`, `movec.md`, `prm/apollo-bit.md` | PRM | have for SR; section 6 |
| BANK prefix `$71xx` (E registers on 68000-family instructions) | PRM `prm/integer/bank.md`, `bank-prefix.md` | PRM, with the list of instructions where banking is "not correct yet" (`prm/integer-unit.md`) | have, for the instructions the PRM lists as working; the others trap with the prefix |
| B registers: MOVEA.L <ea>,Bn; MOVE.L Bn,<ea>; LEA <ea>,Bn; LEA (Bn),An; ADDQ/SUBQ #,Bn; CMP.L Bn,Dn | PRM `prm/b-registers.md`, `prm/integer/*-bn.md` | PRM | have |
| MOVEX (byte-swapping move) | PRM `prm/integer/movex.md` | PRM | have |
| PERM | PRM `prm/integer/perm.md` | PRM | have |
| MOVE2, MOVZ2 | PRM `prm/integer/move2.md`, `movz2.md` | PRM; the developer has acknowledged wrong flags in current cores (`new-instructions-core-12893.md`), MOVZ2 is "planned" in DS | have MOVE2 with the intended flags (those of two MOVEs); MOVZ2 trap |
| MOVEH | PRM `prm/integer/moveh.md` | PRM | have |
| TOUCH | PRM `prm/integer/touch.md`; DS marks it planned again | PRM: a prefetch hint | have, as a no-operation that faults on nothing |
| CLR8, CLR16 | PRM `prm/integer/clr8.md`, DS `decoder/int-0.md` | PRM; address steps from G (`new-instructions-core-12893.md`) | have |
| MOVS.B/W, MOVZ.B/W at `$0E00`/`$0E40` | DS `decoder/int-0.md` | Names only | trap |
| MOVE16 (AMMX) (An)+,(Am)+ `$0ED8 $541x` | DS; PRM page `move16.md` | PRM | have. Every other `$0EC0`-`$0EFF` word with `0101 01` in bits 15-10 of the second one: vector 4 (not `$0EFC`, CAS2) |
| Its other modes and V registers, MOVE8, the .bm/.wm forms, MOVE16C | DS; PRM pages `move16.md`, `move16c.md`, `move16bm-wm.md`, `move16cbm-wm.md` | PRM | have, with `AMMX128` only (3.2a); else as below |
| MOVE32 | PRM page `move8-16-32.md` of the older edition | not in the new one | trap |
| CLR32, MOVE.byte/word/tripple/long, HINT | DS, marked planned | none | trap |
| RPC `$4E78`, BGND `$4AFA` | DS | none | trap |
| Line A: CLR.Q, MOV3Q, MOVS, MOVZ | PRM | In no released core (`isa-notes-measured.md`) | Line A trap, vector 10, as the 68040 |
| ABS, MIN, MAX, ANDN `$0E81` | old PRM only | not in DS | trap |
| 64-bit integer add/sub | web pages only | does not exist (`isa-notes-measured.md`) | - |

68080-only encodings share opcode space that a 68040 treats as MOVES with reserved extension bits, or as illegal.
Rule for the decoder: a 68080 form is recognised only where the 68040 would take an illegal-instruction or
line F exception, or where the 68040's own decoding requires bits that "must be zero" to be non-zero.

"trap" is not always what happens. The words below are a legal instruction of the 68040 with reserved bits set, and the
68040 ignores those bits, so a 68080 program that uses them goes wrong without an exception: MOVS, MOVZ, MOVZ2 and CLR32
(`$0E00`-`$0EBF`) run as MOVES in supervisor mode (in user mode: vector 8). Without `AMMX128`: MOVE8 and the masked MOVE16 (`$0EC0`-`$0EFF`)
with a memory operand run as CAS.L, MOVE16C (`$04C0`) as CMP2.L or CHK2.L, its masked forms (`$0AC0`, `$0CC0`) as CAS.B and CAS.W.

### 3.2 AMMX, 64-bit: the definite list

Line F, coprocessor id 7: first word `1111 111A BD EA(6)`, second word `Reg-B(4) Reg-D(4) Code(8)`.
A, B, D extend the register numbers to E0-E23. Operand `<vea>`: PRM `prm/address-modes.md`,
`prm/ammx/ammx-format.md`. No AMMX instruction changes the condition codes.
"Doc" says whether the PRM page defines the result completely: **full**, **part** (an open point is named), **none**.

| Code | Instruction | Source | Doc | Status |
|---|---|---|---|---|
| 01 | LOAD <vea>,d | `prm/ammx/load.md` | full | have |
| 01 (ext bit 12) | LOADi | `prm/ammx/loadi.md` | full; DS: discontinued | have |
| 01 (ext 4/C/8) | SPLATB, SPLATW, SPLATL | DS only | none | trap |
| 02, 03 | TRANSHI, TRANSLO (and TRANSi-LO) | `prm/ammx/trans.md` | full for HI/LO; TRANSi none; DS: discontinued | have HI/LO; TRANSi trap |
| 04 | STORE b,<vea> | `prm/ammx/store.md` | full | have |
| 04 (ext bit 8) | STOREi | `prm/ammx/storei.md` | full; DS: discontinued | have |
| 05 | STOREM | `prm/ammx/storem.md` | full | have |
| 06 | PACKUSWB | `prm/ammx/packuswb.md` | full | have |
| 07 | PACK3216 (DS: PACKPIX) | `prm/ammx/pack3216.md` | full for the PRM meaning; a changed meaning under the new name is not documented | have |
| 08-0B | PAND, POR, PEOR, PANDN | `prm/ammx/pand.md` ... | full | have |
| 0C | PAVGB | `prm/ammx/pavgb.md` | full | have |
| 0E, 0F | PABSB, PABSW | DS only | none (name only) | trap |
| 10-13 | PADDB, PADDW, PSUBB, PSUBW | `prm/ammx/padd.md`, `psub.md` | full | have |
| 14, 16 | PADDUSB, PSUBUSB | same | full | have |
| 15, 17 | PADDUSW, PSUBUSW | same | **conflict**: PRM and vasm unsigned, DS "PADDss.W/PSUBss.W" signed | have, unsigned; section 6 |
| 18 | PMUL88 | `prm/ammx/pmul.md` | full | have |
| 19 | PMULA | `prm/ammx/pmula.md` | full | have |
| 1A, 1B | PMULH, PMULL | `prm/ammx/pmul.md` | full | have |
| 1C | BFLYB | `prm/ammx/bfly.md` | full | have |
| 1D | BFLYW | same | full | have |
| 1E | UNPACK1632 (DS: UNPACKPIX) | `prm/ammx/unpack1632.md` | part: only components 0 and all-ones are shown | have |
| 20-23 | PCMPEQB/W, PCMPHIB/W | `prm/ammx/pcmpccb.md`, `pcmpccw.md` | full | have |
| 24 | STOREC | `prm/ammx/storec.md` | full | have |
| 25 | STOREILM (DS: STOREM2) | `prm/ammx/storeilm.md` | full | have |
| 26 | STOREM3 | `prm/ammx/storem3.md` | part: bit 6 of the first word | have |
| 28 | C2P | `prm/ammx/c2p.md` | part: a second operand is not defined | have |
| 29 | BSEL | `prm/ammx/bsel.md` | full | have |
| 2A | MINTERM | `prm/ammx/minterm.md` | full; DS: discontinued | have |
| 2C-2F | PCMPGEB/W, PCMPGTB/W | `prm/ammx/pcmpccb.md`, `pcmpccw.md` | full | have |
| 30-37 | PMINSB/W, PMINUB/W, PMAXSB/W, PMAXUB/W | `prm/ammx/pminb.md` ... | full | have |
| 38, 39 | LSLQ, LSRQ | `prm/ammx/lsdq.md` (0 = left) | full; DS has the two the other way round (C22) | have |
| 3E | TEX | `prm/ammx/tex.md` | part: it reads SAGA texture state | trap (belongs to the SAGA chipset, section 7); the plain one with `AMMX128`, section 3.2a |
| 3F | REX | `prm/ammx/rex.md` | part | trap; the plain one with `AMMX128` |
| - | VPERM #n,a,b,d | `prm/ammx/vperm.md` | full for registers | have, registers. No page gives an encoding for a memory form: not built |
| | B registers as AMMX address registers | `prm/b-registers.md` | full | have |
| | FREE codes 0D, 1F, 2B, 3A-3D | DS | - | trap |

"Full AMMX" in this plan is every row marked have or build: the complete 64-bit AMMX of the PRM. That is the
set real software uses (survey of released programs in the AP68040's `doc/AMMX.md`, "How the subset was chosen").

### 3.2a AMMX in 64 and in 128 bits

Status: in work (T087). The core has the instructions behind the parameter `AMMX128`, default 0 (it needs `X080` and `LSW=16`); with 0 their codes are line F, but those of the moves (VMOVE8, VMOVE16 and the others below) stay CAS, CMP2, CHK2
or vector 4, as the end of 3.1 says.

**How a program finds out.** On the bench bit 17 of the long word `$F2E8` is `AMMX128`. That word is the bench's memory, not a register of the core, and the core has no register with such a bit, for Apollo's documents name none for this form. On a
board a program runs `VAND V0,V0,V0` (`$FE00 $0048`, which changes nothing) with a line F handler of its own: if the handler runs, the form is not there. Never a move for this: without the form it is a CAS or CMP2, and runs.

**AMMX in 64 and in 128 bits.** The core runs both forms. The 64-bit form, on E0-E23 and D0-D7, is the one that existing programs use (RiVA, mpega.library, DOpus). The 128-bit form, on V0-V31, is
Apollo's new one, here as its documents describe it for the alpha core 13012 (Apollo's own test results there come from core 12991). Apollo has removed the 64-bit form from its new cores.

**Do not use 64-bit and 128-bit AMMX in one program.** The two forms share adders, multipliers and the way to the cache, so mixing them gains nothing. Such a program would run on no Apollo core: each has one form or
the other. And the 128-bit codes may still change until Apollo releases a core with them.

Two programs, one in each form, can run at the same time, and an interrupt may use either one: the registers are separate, and nothing stays in the unit between two instructions. **AmigaOS does not save
V0-V31 at a task switch**, nor E0-E23: a program that runs beside others which use them saves its own (`tc_Switch`, `tc_Launch`).

**The order of a PACK's halves is not the same.** What the store gets, from the lowest address on:

| | 64-bit form | 128-bit form |
|---|---|---|
| PACKUSWB | the words of b, then those of d | the words of **d, then those of b** |
| PACK3216, PACKPIX | the pixels of b, then those of d | 2 pixels of d, 2 of b, 2 of d, 2 of b (high halves first) |

So a loop that is rewritten for V registers cannot keep its b and d (`t_v128_ops`, `t_v128_add32`).

**Lists and interrupts.** Each of the six list instructions is one instruction for an interrupt, which waits for the whole list. 32 V registers, measured in simulation at 56.7 MHz (`tb/asm/bench_vlist.s`; what an interrupt costs
anyway is not in it):

| The 512 bytes | The interrupt waits |
|---|---|
| in the data cache | under 1 us |
| in the DDR3, not in the cache (load) | 5 us |
| the same, with changed lines that must be written back first | 15 us |
| in chip RAM (7.03 MB/s), load or store | 72 us |

MOVEM of 15 registers to chip RAM: 9 us. So a program that uses chip RAM and needs short waits moves a few registers at a time.

**A full `#imm`** (8 bytes behind the two words) costs 10 clocks, each time: a constant belongs in a register (`ARCHITECTURE.md`, the table of the 128-bit form).

**Register lists.** After an access error the instruction starts again from its beginning; what gives the address, and A7, still have their old values then. A list that
is loaded (VLOADM, DATALDM, ADDRLDM) has loaded the other registers in front of the error, as MOVEM does (4.1): a handler sees the new values in them, and the instruction loads them again. Apollo's pages say nothing about it. D8-D31 and B0-B7 are stored at one
register in 5 clocks (they pass through the integer side), D0-D7, A0-A7 and V registers at one a clock.

**VMOVE8, VMOVE16, VMOVE16.bm, .wm, VMOVE16C and its masked forms** lie between CAS, CMP2 and CHK2; bit 10 of their second word is 1, which these leave 0. Every other word there is what it was. The whole operand is read before the first byte is
written. Both addresses come from the registers as they were; if both are of the same register, it moves once, for the destination
(our choice: Apollo's page says nothing about it). So with (An)+ and -(An) of one register the 16 bytes at An go to An - 16, and An ends there. An instruction that is stopped (a bus error, an interrupt) has moved no register. A bus error of the load of VMOVE16
between two places in memory names the line, as MOVE16's does, all others the long word. VMOVE8 with a V register, and a counted move to one: vector 4.

**A masked store into a write-protected place** (STOREMask, VMOVE16.bm, .wm, VMOVE16C and its masked forms) is an access error as if it wrote all 16 bytes, also if none of the bytes it writes lies there, or if it writes none at
all. The frame has the first long word of the operand that is protected, size long word, not the first byte written. Nothing has been written. Apollo describes no frame for it. VMOVE16 from memory to memory is one store, too, and has the same frame; MOVE16 between
any two addresses is four, and those in front of the protected one are done. (`t_v128_wp`) No frame has
the mask either, that of a bus error (4.1) names a long word and its data only: a handler cannot do what is left of a masked store, for it does not know which bytes of the long word belong to it.

**TEX and REX.** `TEX (An,Ax,Ay*Dm),Dn` reads the byte at An + X + Y x Dm into Dn, `REX Dn,(An,Ax,Ay*Dm)` writes it there. X and Y are the upper words of Ax and Ay; Dm and Dn are data registers, D0-D7 or D8-D31. They run as microcode:
13 clocks with the byte in the cache (measured), and up to 5 more if Dm or Dn is one of D8-D31. Only this form is built. The forms that read a compressed texture, TEX8.512, TEX16.256 and TEX24.64, are line F: they are marked as not available. Not
documented by Apollo, our choice:

- TEX keeps bits 31-8 of Dn (and the upper half of D8-D31). `tools/ucode.py`, AM_TEX: one word of its last line clears them instead.
- X and Y are signed. `tools/ucode.py`, `_tex`: LSR in place of ASR makes them unsigned.
- All 32 bits of Dm count, and the address is taken modulo 2^32.
- A = 1 (a B register as base), every `<ea>` mode but 101 and 110, and a third word that is not 1yyy 0000 0000 1xxx: line F. The two modes do the same.
- After a bus error the instruction starts again from its beginning; no register has changed. Neither one changes the condition codes.

The codes are in `tools/v128.py` and nowhere else; the instructions, their modes, what traps and what Apollo leaves open in `plan/in-progress/T087-design.md` section 2.

### 3.3 FPU additions of the 68080

| Item | Source | Status |
|---|---|---|
| Three-operand FPU through BANK (FADD/FMUL with E registers as FP registers) | `prm/fpu-unit.md`, `prm/fpu/*-3op.md` | parameter `FPU_BANK` (T082), default 0: 1 two operands with FP8-FP31, 2 also three; what it covers: section 8, 24. With 0 vector 4 at the prefix, as Apollo's cores from 12969 on, which ignore BANK there or trap (`bank-prefix.md`, G 2026-10-26). `maggie.library` 5.0 needs 2 |
| "3DNOW" FPU forms in the AMMX space | DS `decoder/3dnow.md` | trap: encodings only, scalar or packed is not documented |
| FMOVE.D between D0-D7 and FPn (64-bit Dn) | `prm/fpu/fmove-dn.md` | done (T036); the .X form traps: its layout in a 64-bit register is not documented |
| FDBcc.L | `prm/fpu/fdbcc-l.md` | done (T036; same rule as DBcc.L) |
| FMOVERZ, FMOVEURZ | `prm/fpu/fmoverz.md` | done (T036) |

## 4. No MMU: what each instruction and register does

The model is the real chip that is a 68040 without MMU: the MC68EC040, plus the FPU. Checked against the manuals in
T003. **UM** = M68040 User's Manual (superproject `doc/MC68040RC25A.PDF`, which is the user's manual with appendix A
MC68LC040, B MC68EC040 and C the V parts), **PRM-M** = M68000 Family Programmer's Reference Manual (page numbers;
`doc/M68000PRM.pdf` in the AP68040 trees). "Our choice" = the EC040 leaves it undefined. The LC040 has the MMU and
behaves as the 68040 in this table, except for the FPU rows. The test is `tb/asm/t_ec040.s` (its numbers in brackets).

### 4.1 Rows

| Item | 68040 | 68EC040 | 68080 | This core | Source (test) |
|---|---|---|---|---|---|
| ITT0/1, DTT0/1 (MOVEC $004-$007) | transparent translation: base, mask, E, S field, cache mode, write protect | the same registers and bits under the names IACR0/1, DACR0/1 | not documented | As the 68040. Read back with mask $FFFFE364. They match on A31-A24 and on FC2 of the access (MOVES: of SFC/DFC). If both match, register 0 counts. They are the only source of the cache mode, below the wrapper's regions (`MEMORY.md` section 1), and DTT0/1 of write protection. **W in an ITT does nothing**: a fetch is no write. Reset clears the E bits only. | UM 3.1.3, 3.6.1, B.3.1-B.3.3 (10-17, 304, 330-388) |
| No register matches | translation off: cachable, write-through, not protected | the same: no translation, no table search | not documented | Cachable, write-through. | UM 3.1.2, 3.6.1, 4.3, B.3.2 (410) |
| TC (MOVEC $003) | bits 15 (E) and 14 (P), the rest reads zero | contradiction: UM B.6 has a "translation control register" of the access control unit, without a description; PRM-M lists $003 for the 68040 and LC040 only and calls other codes illegal | PMMU opcodes illegal (`core-at-a-glance.md`) | **Our choice:** reads zero, writes ignored, no exception. The bit must not read back: Commodore's 68040.library sets TC.E, reads it, and builds and switches on translation tables if it is set (4.3). WinUAE's source notes the same of the real EC040 ("at least 68EC040 always returns zero when TC is read"). | UM 3.1.2, B.1, B.6; PRM-M 6-23 (1, 2, 303) |
| URP, SRP ($806, $807) | root pointers | MOVEC "not valid", "indeterminate results" | as TC | **Our choice:** read zero, writes ignored, no exception. Same reason, and no flip-flops. | UM B.6 (3-6) |
| MMUSR ($805) | PTEST's result, readable and writable | a status register that MOVEC can write and that has no function | as TC | **Our choice:** reads zero, writes ignored. With no function there is nothing to keep; zero is "not resident". | UM 3.1.4, B.6 (7, 8, 64, 65) |
| PFLUSH, PFLUSHN, PFLUSHA, PFLUSHAN | flush the ATCs | "should not be executed"; no operation, takes no exception; may hold the CPU for a while | DS lists it as decoded; `core-at-a-glance.md` says illegal | No operation. It keeps its place in the T0 trace. | UM 3.7.2, 8.2.6, B.1, B.6; PRM-M 6-35 to 6-37 (60-63, 66, 400) |
| PTESTR, PTESTW | table search, result in MMUSR; a transparent hit gives T and R; undefined with TC.E clear | "must not be executed"; no operation, possibly stray bus cycles; takes no exception of its own | as PFLUSH | **Our choice** for the result: no operation, no bus cycle, MMUSR stays 0, also when a DTT matches. Only reached by software that found TC.E set. Traced as PFLUSH. | UM 3.1.2, 3.7.3, B.6; PRM-M 6-70 to 6-72 (64-66, 401) |
| 68030/68851 MMU opcodes ($F000-$F03F), PLPA, LPSTOP, other words of line F that are no instruction | line F, vector 11, format $0, **in supervisor and in user mode** | same | illegal; LPSTOP exists | As the 68040. | UM 3.7.3, 9.6.1 (70-81, 123) |
| MOVES | SFC/DFC 1, 2, 5, 6: a normal data access (2 counts as 1, 6 as 5), cached, with FC2 = user or supervisor for the DTTs and in the fault frame. 0, 3, 4, 7: alternate space, physical, never cached | same | DS lists MOVES.B/W/L | **As the 68040 for 1, 2, 5, 6: the function code also selects the DTT match and the TM field of the format $7 frame, and the bus shows 1 or 5.** 0, 3, 4, 7 (no Amiga software known): the access goes to memory, FC2 selects the DTT match, as in the AP68040 and WinUAE, and the bus and the frame show 1 or 5 (a 68040: TT 10 and the code itself). The manual lets it bypass the DTTs. | UM 3.2.5 table 3-2, 7.4.1; PRM-M 6-24 to 6-26 (110, 111, 320, 350-373) |
| CINV, CPUSH (line, page, all) | page of 4 or 8 KB from TC.P; no cache selected: no operation; scope 00: "illegal instruction trap" | the page is always 4 KB | DS lists them | 4 KB always. Scope 00 takes vector 11, as every line F word that is no instruction (UM 9.6.1). **A CINVL that hits a dirty 64-byte line may drop only the 16 bytes named: the other 48 must reach memory**, or data that a 68040 keeps is lost. **An interrupt ends CPUSHA and CPUSHP early**: the stacked PC is that of the instruction, which runs again after RTE (T074). A 68040 finishes it first; only the stacked PC shows the difference. | UM 4.2, B.1, B.6; PRM-M 6-3, 6-4 (90-102, 411-417) |
| MOVE16 | not privileged; address bits 3-0 ignored: whole lines are moved. An (An)+ grows by 16 | same | no alignment restriction (`prm/integer/move16.md`) | With `X080`=1 at any address, as the 68080; with `X080`=0 the bits are ignored. A 68040 program with an unaligned pointer sees the difference. | PRM-M 4-126 (430-437) |
| CACR ($002) | DE (31) and IE (15); the manual's figure calls the others undefined, unimplemented bits read as zero | same | not documented | Two bits, **the others must read zero**: Kickstart takes bit 0 or 9 as a 68020/030, SetPatch bit 14 as a 68060 (4.3). DE clear stops allocation; dirty lines must not be lost by it: programs push through copyback memory, clear DE, and return (AP68040 `rtl/ap68040_dmu.sv`, from cputest on boards). | UM 2.2.2.5, 4.2; PRM-M 6-22 (20-22, 301) |
| Other MOVEC registers | SFC, DFC, USP, VBR, MSP, ISP exist. CAAR ($802), BUSCR ($008), PCR ($808) and all others: illegal instruction, vector 4 | same | PCR, counters, ACC0/1; reading in user mode allowed | As the 68040, plus ACC0/1 (section 3.1). PCR: C11. | UM 8.2.4; PRM-M 6-23 (30-40, 50-57, 302) |
| FSAVE, FRESTORE | NULL frame (one long word 0) after reset or FRESTORE of one, also after FNOP, FBcc and the like; then IDLE $41000000 | all FPU instructions: line F, format $4 (LC040 too) | not documented | As the 68040. exec 47.115 finds the FPU only if FSAVE after reset stores exactly four bytes (4.3). | UM 9.8, A.5.1, B.5.1 (112, 113, 305-309) |
| RTE with a format $4 frame | format error, vector 14 | accepted | 68060 frames | Format error: this core has the FPU. | UM 8.4.5, B.5.2 (310, 311) |
| Access errors | bus errors and MMU faults | bus errors and ACR write protection | 68060-style frames (`isa-notes-measured.md`) | Format $7, from bus errors and DTT write protection only. Protection: SSW.ATC set, TM of the access, RW clear for a store; TAS, CAS and CAS2 fault on their read, with RW and LK set. An operand over the end of a region has each part's own mode and protection: a protected second part faults with SSW.MA, FA is the first byte, nothing is written (UM 8.4.6.2; `t_ttmode` 67-73). Bus errors (ATC clear): next paragraph. | UM 8.2.1, 8.4.6, B.3.1, B.3.2 (330-385) |

**Bus errors** (T023; MC68040UM 8.4.6). A load or an instruction fetch is precise: the stacked PC is the instruction's own, no register has changed, and
RTE starts it again from its beginning, MOVEM too. What it has stored by then is stored again. (Of MOVEM, MOVE2 and FMOVEM.X the registers in front of the one
that failed are loaded, a base or an index last: RTE loads them again. An earlier store's error may stop them in the middle too.) FA is the operand's address, for MOVE16 its line's, for FMOVEM.X that of the register
(they go in the order of their addresses, with -(An) too), for a
fetch that of the first bad long word. A store has left its instruction when the error comes ("normal write physical bus error"): the exception is taken at a later instruction
boundary (behind a NOP at the latest), the stacked PC is the next instruction's, RW is clear, and WB1S, WB1A and WB1D hold the write: **the handler must do it**, as on the 68040. Each
store that fails gets a frame of its own; if there are several, the handler sees them in program order. No load reads the old memory in between. A line that is pushed: SIZE = line,
TT = TM = 0, PD0 to PD3. An error in the long words of a line that the operand does not need counts only when the program uses them. The core halts on an error in the processing of an
access error, address error or reset, or on the fetch of its handler's first instruction. C23 in section 6 has the differences from the 68040.
- *A store that is not on a long word's address* can fail in its second long word when its first one is in memory and a younger store has written over that. The frame has the whole operand, so a handler that does the write again
  puts the older bytes over the younger ones. With `LSW=4` and 16. (`t_sterr_young`)
- *The 64-bit STOREM, STOREC and STOREM3* read and write two long words, one after the other. The late error of an earlier store may come between them: the first long word is written then, and RTE starts the instruction again, with the same result.

### 4.2 Vector and frame in the two modes

All these frames are format $0 and the stacked PC is that of the instruction itself (UM 8.2.4, 8.2.5, 9.6.1).

| Instruction | Supervisor | User, `X080`=0 (68040) | User, `X080`=1 |
|---|---|---|---|
| MOVEC Rn,Rc, a register that exists or is in 4.1 | runs | vector 8 | vector 8 |
| MOVEC Rc,Rn, the same registers | runs | vector 8 | **runs** (C10): TC, URP, SRP and MMUSR read zero here too |
| MOVEC, a register that does not exist | vector 4 | vector 8: the privilege is checked first (WinUAE for the 68040; the manual gives no order) | vector 8, our choice: not documented |
| PFLUSHx, PTESTx, CINV, CPUSH, MOVES, FSAVE, FRESTORE | runs | vector 8 | vector 8 |
| Line F words that are no instruction, CINV/CPUSH scope 00 | vector 11 | vector 11 | vector 11 |
| $4AFC and other illegal words; line A | vector 4; 10 | vector 4; 10 | vector 4; 10 |

### 4.3 What software does with this

The rows marked "read" are from the code of the file named (disassembled in T003, not run).

| Software | Behaviour | Source or check |
|---|---|---|
| exec 40.68 and 47.115 (A1200 ROMs) | Uses no MMU register or instruction and never reads PCR. With its own handlers on vectors 4 and 11: writes VBR; writes $A09 to CACR and reads it: bit 9 back = 68030, bit 0 back = 68020/030, neither = 68040. Then CINVA, DTT0 = $0000C040 (the first 16 MB noncachable serialised, data), DTT1 = ITT0 = ITT1 = $00FFC000 (all the rest write-through). FPU of a 68040: FSAVE and FRESTORE run; 47.115 also wants the four-byte frame. | read. Run in the whole system in simulation (T043): AttnFlags $804F from both, and with a PCR that can be read from reset the same value after the same number of instructions. On the board: T041 |
| SetPatch 45.15 and 47.10 | Flips CACR bit 14 and reads it back: a change means a 68060. No MMU register, no PCR. Loads 68040.library when AttnFlags says 68040. | read; the loading: T041 |
| Commodore's 68040.library 37.30 | Sets DTT1 to copyback. Then the MMU test: sets TC.E, reads TC, writes TC back to 0. Not set: no translation tables, PTEST and MMUSR are never touched, and DTT0 stays as exec left it: **data in the first 16 MB (Zorro II and slow RAM too) is not cached**, as on a real EC040. Installs the FPSP. | read; check with the 3.2 one (T041) |
| MMULib's 68040.library 40.2 | Has a routine that tests whether PCR can be read, with its own handlers on vectors 4 and 11 for "no": by all appearance its check for a 68060. A PCR that can be read at boot would answer it with yes (C11, T043). | read |
| MMULib's 68040.library **46.3** (the board's) | Wants AttnFlags bit 3, then reads PCR under its own handlers for vectors 4 and 11: **if PCR can be read, it takes the CPU for a 68060, shows an alert and does not install** (C11). Tests the FPU (NULL frame, FADD). Needs expansion and utility 37, input.device and **mmu.library**: without the last it alerts and leaves, and there is no FPSP. Has no MMU test of its own: it asks mmu.library (function -36). Told "no MMU", it sets ITT0 = ITT1 = $00FFC000 (write-through), DTT0 = $0000C040, DTT1 = $00FFC020: data in the first 16 MB not cached and serialised, all the rest copyback. TC and CACR are not touched at start; its ColdReboot clears TC (only when there was an MMU) and CACR, its CacheControl writes CACR after CPUSHA. Then the FPSP goes onto vectors 11 and 48 to 55. On this FPU the FPSP is not accurate enough without `sw/fixfpsp`: `ARCHITECTURE.md` section 9. | start-up code run in the reference model with a stub of exec, mmu.library answering "no MMU", with and without a PCR (`sw/fpacc/`, T027); missing libraries, ColdReboot and CacheControl: read; what mmu.library itself does: not seen |
| Libraries that build an MMU tree (mmu.library based) | Find no MMU and stay passive or refuse. | T041 |
| Enforcer, MuForce, MuGuardianAngel, CyberGuard, VMM, GigaMem | Need the MMU. They stop working. **This is a loss against today's AP68040, which has the MMU.** | by design; FEASIBILITY, decision D3 |
| Programs that set DTT/ITT for cache modes (CPU tools, some demos, our own boot code) | Work unchanged. | T020 tests |
| Chip RAM and I/O regions | Today the superproject marks them through the wrapper; see `MEMORY.md`. | |

## 5. 68060 instructions

| Item | Who needs it | Decision |
|---|---|---|
| FINT, FINTRZ in hardware | Code built with `-m68060` (mpega.library, faad: project notes of 2026-12-23). On a 68040 they trap and 68040.library emulates them: same result, about 100 times slower. | Execute in hardware. Invisible to 68040 software except for speed. Parameter `FINT_HW`, default 1; with 0 they trap as on the 68040 (needed for the cputest FINT groups, which pin the trap frames). The result has extended precision whatever the FPCR says (PRM, WinUAE, FPSP), the only exceptions are INEX2 and SNAN; a denormal operand traps to vector 55 as for FMOVE, so 68040.library still sees those. |
| FSIN, FCOS, FSINCOS, FTAN in the core | Programs without 68040.library, and speed: 157 clocks for an FSIN, not 2,489; the library is wrong above 15 pi on 53 bits (T027) | Parameter `FTRANS_HW` (T072), default 0 until its gate has passed; with 0 they trap as on the 68040. Results within a unit of a double, FPSR as the library leaves it (`ARCHITECTURE.md` section 9). Unlike the 68080 no register is destroyed. A packed operand still traps. |
| MOVEC PCR ($808) | 68080 programs and tools read the 68080 id $0440 (PRM `prm/integer/movec.md`) | Section 6, row "PCR". |
| LPSTOP | Listed as kept on the 68080 (`core-at-a-glance.md`); ApolloOS idle | Not built: no Amiga software found that needs it; it traps (line F) as on the 68040. Ideas file I203. |
| PLPA, HALT, PULSE, BUSCR, the 68060 exception frames, the 68060 FPU frames, removal of MOVEP/CAS2/CHK2/64-bit MUL/DIV | Nothing that runs on a 68040 or a 68080 | Not built. The removed instructions stay, as on the 68040. |
| 68060 superscalar bit PCR.ESS | Speed tools | Part of PCR, see section 6. |

No other 68060 feature is taken over.

## 6. Where "68040" and "68080" disagree

Default: 68040 behaviour for code that is valid on a 68040, 68080 behaviour for code that only a 68080 can run.
"Switch" = the parameter `X080` (default 1 in the Minimig build; 0 gives a plain 68040 without MMU, which is
what the cputest corpus runs against).

| # | Point | 68040 | 68080 | Who notices | Choice |
|---|---|---|---|---|---|
| C1 | FPU precision | 80-bit extended, IEEE rounding in all modes | 64-bit inside; FDIV/FSQRT about 40 bits (`pitfalls/fpu-precision-and-rounding.md`) | Software that needs extended results (some maths packages, FPSP itself, long double); cputest FPU groups | **68080 (decision D6, Paul 2026-12-24): 53 mantissa bits.** FDIV/FSQRT correctly rounded, 15-bit exponent kept: `ARCHITECTURE.md` section 9. Not under a switch. |
| C2 | FMOVEM.X and FMOVE.X memory layout | Motorola extended | "Apollo extended", low mantissa bits in the unused word; newer cores to use the normal one (`prm/fpu/fmovem.md`) | Programs that build extended constants by hand (they expect Motorola) | 68040 layout, the low 11 mantissa bits zero. |
| C3 | Unimplemented FPU instructions (FSIN, FETOX, ...; FINT on the 040) | trap to FPSP (68040.library) | run in "microcode", E23 destroyed (`prm/fpu-unit.md`) | Only speed, and code that runs with no 68040.library | 68040 traps; FINT/FINTRZ, and FSIN, FCOS, FSINCOS, FTAN with `FTRANS_HW`, in hardware (section 5). A program for the 68080 that uses FETOX (or, with `FTRANS_HW=0`, FSIN) without the library gets a line F exception here: needs 68040.library loaded, which SetPatch does. |
| C4 | FSAVE/FRESTORE frames | 68040 NULL/IDLE/UNIMP/BUSY frames | not documented | exec's task switch, FPSP | 68040. |
| C5 | Trace (SR T1, T0) | both | T1 only, and only in special cores (`pitfalls/no-trace-mode-on-regular-cores.md`) | Debuggers (MonAm, HRTmon single step), copy protections | 68040, complete. A fused pair is not fused while a trace bit is set. |
| C6 | Exception frames | formats $0, $2, $3, $4 (FPU), $7 | 68060 style; divide-by-zero and CHK frames point to the next instruction | Debuggers, exec's alert code, 68040.library | 68040. |
| C7 | Bcc/BRA/BSR with an odd 8-bit displacement; DBcc with an odd displacement | address error at the odd target | longer branch; 32-bit counter | 68080 programs (mpega.library crashed without it). On a 68040 such code only ever faults. cputest AE slices of Bcc.B, BSR.B and DBcc.W, ODD_STK of BSR.B | 68080 under the switch. The corpus runs with the switch off. |
| C8 | MOVE SR,<ea> in user mode | privilege violation | allowed | Old 68000 programs that read SR in user mode are fixed by it; exec's handler never sees them. cputest privilege slices | 68080 under the switch. |
| C9 | ORI #$800,SR / ANDI #$F7FF,SR in user mode (Apollo bit, SR bit 11) | privilege violation | allowed; the bit is per program | AMMX programs | 68080 under the switch. SR bit 11 reads back as written, in supervisor mode and in exception frames too (a 68040 reads 0: cputest MOVE and EORI to SR); it does nothing else (the OS must be patched to save the registers: `Set68080` README). |
| C10 | MOVEC Rc,Rn in user mode | privilege violation | allowed | 68080 detection code that reads PCR in user mode | 68080 under the switch, for the registers this core has. |
| C11 | PCR ($808) | does not exist: illegal instruction | id $0440, revision, ESS, DFP (PRM `prm/integer/movec.md`) | 68080 programs that read the id. **68040.library 46.3 does not install when PCR can be read** (4.3); exec and SetPatch never look at it. | Decision D4, parameter `PCR_MODE`: 0 never there, **1 there after the key (default)**, 2 always. Hidden, it takes vector 4, or 8 in user mode, as every register that does not exist. The key is the write of `$04400101`, what a 68080's PCR has after reset, so on a real one it changes nothing; `Set68080` writes it, a program never needs to. Reset hides PCR, and so does the RESET instruction, for a reboot by software is that and a jump into the ROM. **What it reads** (user mode too, C10): id $0440; revision 1 (the PRM: V4; 0 is the V2); EDEBUG, the A500/A1200 bit, DFP and the bits without a name 0; ESS as last written, 1 after reset. Only ESS can be written, and it does nothing with one pipe. A write of DFP is ignored: the FPU stays on. Our choice, the PRM says nothing: the hiding, and that writes of the other bits are lost. `t_pcr`. |
| C12 | AttnFlags bit 10 | - | set by the 68080's boot ROM | 68080 programs refuse to start without it | Not CPU hardware. `amiga_sw/Set68080` in the superproject sets it. |
| C13 | Upper halves of D0-D7 on ordinary instructions | do not exist | bit-field instructions write them | Nothing documented | Never changed by 68040 instructions. |
| C14 | Line A opcodes | Line A exception | planned instructions, in no released core | Programs with a Line A handler | 68040. |
| C15 | Opcodes the 68080 reuses (`$0E00` area with extension bits, `$71xx`, `$FE00`-`$FFFF`, `$4C00` MAC forms, odd displacements) | illegal, line F, or reserved bits | new instructions | Code that expects the exception: FPU-less detection of coprocessor 7; cputest ILLEGAL, and MOVES with reserved bits set | 68080 under the switch for the forms section 3 builds; everything else traps exactly as the 68040. So are the FPU forms of section 3.3 (a double in Dn, line F on a 68040): `t_fmove_dn`. |
| C16 | PADDUSW/PSUBUSW (codes 15, 17) | - | PRM and vasm: unsigned; decoder sheet of Core 12883+: signed | AVIF and WebP decoders | Unsigned, as the PRM, Apollo's AMMX.doc.txt and every assembler (decision D5, Paul, 2026-12-25). |
| C17 | MMU instructions | work | illegal (text) or decoded (sheet) | Section 4 | EC040 behaviour. |
| C18 | Self-modifying code | needs CINV/CacheClearU | detected by the core (`prm/specs.md`) | Old games and crunchers that never flush | 68080: a store into code counts from the next instruction on, in copyback mode too (MEMORY.md section 4). A superset of the 68040's rule. |
| C19 | Shift counts in registers | modulo 64 | modulo 64 (`isa-notes-measured.md`) | - | no conflict |
| C20 | Misaligned and PC-relative destinations | PC-relative destinations illegal | some allowed (`prm/integer-unit.md`), with a known fault (`pitfalls/pc-relative-destination.md`) | 68080 code that writes PC-relative | trap as the 68040; ideas file I204. |
| C21 | MOVE16 with address bits 3-0 not zero | bits ignored: the 16-byte line that holds the address (PRM 4-126) | moves 16 bytes at any address | 68080 copy loops; 68040 code that relies on the masking; cputest MOVE16 | 68080 under the switch. |
| C22 | LSLQ and LSRQ (codes 38, 39) | - | PRM `lsdq.md`: bit 0 of the code 0 = left; vasm 2.0f the same; DS and the comments in the AP68040's tests the other way round | Any program that uses them | As the PRM and the assembler: 38 left, 39 right. |
| C23 | Access error frame | CM with the effective address: MOVEM goes on where it was; CU, CT, CP with a pending exception; write-backs in WB1 to WB3; MA for the second page | 68060 style frames | Virtual memory handlers (none without an MMU), debuggers that read the frame | Format $7, but CM, CU, CT and CP are never set, EA is 0, WB2S and WB3S are 0: MOVEM starts again, a trap or trace is stacked in front of the access error's handler or after it, and every failed store has its own frame with WB1. A MOVE16 store is reported as one long word (SIZE long, TT 0). MA is set only where a protected region begins inside the operand (T019); a bus error in an operand's second page leaves it clear, as the 68040's does. FA is always the operand's. RTE ignores the SSW. |

C7, C8, C9, C10, C15 and C21 each have a program with both expectations, `tb/asm/t_conf_c*.s`; the corpus slices that change with the switch, each with its rows, are in `tb/x080_slices.txt`
(`VERIFICATION.md` section 2). No slice of the corpus differs for another reason.

## 7. Not built, and why

The summary for Paul, with what the Apollo team did, is the table in `FEASIBILITY.md`; the reasoning for each is
in the task file named.

| Item | Kind of reason | Task file |
|---|---|---|
| Third pipe | poor value: 0.5 to 3 % | W301 |
| "3DNOW" FPU | encodings without semantics (FP8-FP31 and three operands through BANK: `FPU_BANK`, T082) | W303 |
| SPLAT in its 64-bit form, PABS, MOVE32, MOVS/MOVZ at $0E00, CLR32, HINT, RPC, BGND | not documented | W304 |
| TEX, REX of the 64-bit form (TEX8, TEX16, TEX24) | belongs to the SAGA chipset; the plain TEX and REX come with `AMMX128` | W305 |
| 68080 "microcode" transcendentals in the core | FSIN, FCOS, FSINCOS, FTAN: built (`FTRANS_HW`). The others conflict with the 68040 (it traps to the library); T072 has a proposal | I201, T072 |
| Line A instructions | in no released 68080 core | W304 |
| MMU | requested: none, as the 68080 | - |

## 8. What the manual leaves open

Found while the reference model was written from the manual (T033); "model" is what `ref/` does until Paul decides or a
run on a real 68080 shows it. Each case has a unit test in `ref/test_x080.cpp`, so a decision is one line there and one in
the model.

| # | Point | What the documents say | Model |
|---|---|---|---|
| 1 | MOVE16 (AMMX) (An)+,(An)+ `$0ED8 $541x`, the same register twice | `move16.md` has the instruction, not this case | the register moves once, as with `$F620` |
| 2 | MASAC with one accumulator for both (type 1, AcA = AcB) | `mac.md` has the single form for types 0 and 3 only | illegal instruction; the AP68040 adds once. The AP68080 does what the model does, here and in 3 to 19, AMMX included |
| 3 | MAC with An as `<nea>`; with E registers | `<nea>` is `<ea>` plus a bank (`address-modes.md`) | both work; the AP68040 refuses both |
| 4 | MAC: a product that overflows when scaled up; reading an accumulator whose overflow byte is in use | nothing | one bit more is kept, bits below 2^24 cut (floor); the read gives bits 39-8, no saturation, and clears all 48 (so bits 47-40 are never seen, and the core does not have them); a write (MOVEC Rn,ACC) sets the lower byte to 0 |
| 5 | LOADI, STOREI: register numbers 24-39; A and B registers | numbers without a register; 64 bits into a 32-bit register | nothing is loaded, 0 is stored; the lower long word is loaded, the upper one is stored as 0 |
| 6 | UNPACK1632, values between 0 and full | only 0 and all ones in the example | the upper bits again as the lower ones |
| 7 | PACK3216 | the example has 0 and FF only | cut, not rounded |
| 8 | PMULA | alpha 255 copies; the rest by formula | product divided by 256, cut; the result's alpha byte is 0, also for alpha 255 |
| 8a | PMULA, the division of alpha x b | "alfa x b", 255 = 100 %; the example ($40 x $FF gives $3F) excludes rounding and division by 255 | the example's: cut at 1/256, so alpha 254 is 254/256 |
| 8b | LOADI: number above 63; LOADI (An)+ or (Bn)+ into the same An or Bn | "modulo 64" is on STOREI's page only; nothing | modulo 64 too; the register keeps the value loaded |
| 8c | Reserved bits: LOADI with ext bits 15-13 or bit 7 of the first word, STOREI with ext bits 11-9 or bit 6, MINTERM and C2P with a b register, A = 1 with mode 7 but for #imm.W, a pair that starts with an odd register | "0" in the encoding, or nothing | line F |
| 9 | STOREM3 bit 6 of the first word; masks and a register as destination | undefined; "memory" only | bit 6 set: line F; to a register all bytes are written |
| 10 | STOREC with a count above 8 or negative | nothing | 8 bytes; none |
| 11 | BANK before an instruction that is not in the list of `integer-unit.md` (ADDQ, SUBQ, BCHG, ADDIW, CMPIW, ADD, ...) | "not correct yet" | illegal instruction at the prefix |
| 12 | BANK before an instruction with one register: AA or BB | PRM: BB; vasm 2.0f sets AA only (`clr.l e1` clears D1) | BB |
| 13 | BANK, bits 63-32 of En after a 32-bit instruction | nothing | unchanged, as for Dn |
| 14 | The `$0E00` forms and `([...])` | PRM: `<nea>` = `<ea>`; the developer: not these modes (`new-instructions-core-12893.md`) | illegal instruction |
| 15 | MOVE2 flags | PRM: from the first; the developer: as two MOVEs | the second |
| 16 | MOVE2, two encodings | PRM: bit 10 = 1 from core 12898, another one to core 12880, which vasm 2.0f still emits | both |
| 17 | MOVEX, MOVEH, MOVE2 to An | "data or address-register" | a word is sign-extended, no flags, as MOVEA |
| 18 | MOVIW, ADDIW with An | nothing | illegal instruction |
| 19 | TOUCH with a full extension word, `$F628`-`$F62F` | `touch.md` contradicts itself: "includes the full extension format", "use only the brief" | line F |
| 20 | FMOVEURZ of a negative number; FPCC after FMOVERZ | nothing | -1 and less: 0 with OPERR; FPCC unchanged, as FMOVE FPn,<ea> |
| 21 | A double in Dn as the source of FADD, FABS and the others | the page names FMOVE only | works for every hardware instruction |
| 22 | MULx.L and DIVx.L with bank bits in the extension word (core 12898) | `muls-mulu.md`, `divs-divu.md`; not in table 3.1 | the bits are ignored, as the 68040 |
| 23 | PCR: what can be written | "ESS" is read and written, id and revision are read only | only ESS changes, EDEBUG and DFP read 0 whatever is written; the key and the hiding: C11 |
| 24 | BANK before an FPU instruction (`FPU_BANK`) | `bank-prefix.md`: AA adds to the first operand, BB to the second, CCccc by xor to the second for the destination; the E registers are the FP registers. No word on exceptions, on denormals, on what is refused | the rows 24a to 24f: **our choice, not Apollo's documentation**. Made for what `maggie.library` 5.0 does |
| 24a | FP8-FP31 and E0-E23 | the same registers | registers of their own in the FPU: a value put into E3 by AMMX is not in FP11. The library uses both kinds but never passes a value from one to the other |
| 24b | What may stand behind the prefix | - | FMOVE, FMOVERZ, FMOVEURZ, FINT, FINTRZ, FSQRT, FABS, FNEG, FADD, FSUB, FMUL, FDIV, FCMP, FTST, the FS and FD forms, FSGLMUL, FSGLDIV: register to register, `<ea>` to register, register to `<ea>`, every size but packed, every address mode. For an operand in memory AA is 0; for a store AA names the register and BB is 0 or the same; FCMP and FTST have no third operand. Everything else (FSIN and its like, FMOVECR, FMOVEM, the control registers, FScc, FBcc, FSAVE, packed numbers, an E register of the integer unit as `<ea>`) is an illegal instruction at the prefix |
| 24c | A trap | - | the PC in the frame and FPIAR are the prefix's. In the FPU's frames the command word has three bits for a register: they are the low bits of the register written. An FPSP cannot finish such an instruction, so none needs it (24d) |
| 24d | Denormal numbers | - | an operand from memory, and one in FP0-FP7 named as the first operand, is normalised by the core (without the prefix: vector 55). A result below the range of the exponent (2^-16382) becomes 0 with its sign, UNFL and INEX2 set, so FP8-FP31 never hold a denormal. The second operand from FP0-FP7 may still be one (FMOVEM can load it): vector 55, as without the prefix, and the FPSP then writes FP0 to FP7 where FP8 to FP31 was meant. Numbers under 2^-16382 only |
| 24e | An enabled exception | - | as without the prefix |
| 24f | FRESTORE of a NULL frame | - | resets FP0-FP7; FP8-FP31 keep their values |
