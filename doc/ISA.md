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
| A0-A7, USP, ISP, MSP | 32 | As the 68040, M bit and both supervisor stacks included. The PRM draws them 64 wide; no documented instruction reads or writes bits 63-32, so they do not exist here. |
| B0-B7 (= A8-A15) | 32 | Long data and AMMX addressing only (`prm/b-registers.md`). |
| PC, SR, CCR, VBR, SFC, DFC, CACR | | As the 68040. SR bit 11 is the Apollo bit (section 6). |
| FP0-FP7, FPCR, FPSR, FPIAR | 80 | As the 68040. FP8-FP31: not built, section 7. |
| ITT0/1, DTT0/1 | 32 | As the 68040 (section 4). |
| TC, URP, SRP, MMUSR | | Section 4. |
| V0-V31 (128-bit AMMX) | | Not built, section 7. |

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

Status: **build** = documented well enough, in the plan; **have** = already in the AP68040 with tests;
**trap** = not built, takes the 68040's exception; the reason is in section 7.

### 3.1 Integer

| Instruction | Encoding source | Semantics source | Status |
|---|---|---|---|
| Bcc.S+, BRA.S+, BSR.S+ (odd 8-bit displacement) | PRM `prm/integer/bcc-s-plus.md`, `branches-and-prediction.md` | PRM | have |
| DBcc.L (odd displacement word: 32-bit counter) | PRM `prm/integer/dbcc-l.md` | PRM | have |
| ADDIW.L, CMPIW.L, MOVIW.L | PRM `prm/integer/addiw.md`, `cmpiw.md`, `moviw.md` | PRM | have (MOVIW: build) |
| EXTUB.L, EXTUW.L | PRM `prm/integer/extub-extuw.md` | PRM | have |
| MACL family (MAAC, MSAC, MASAC, MSSAC, MAAAC), ACC0/ACC1 through MOVEC $81C/$81D | PRM `prm/integer/mac.md`, DS `decoder/int-4.md` | PRM | have |
| MOVE SR,<ea> and MOVEC Rc,Rn in user mode; ORI #$800,SR / ANDI #$F7FF,SR in user mode | PRM `prm/integer/move-sr.md`, `movec.md`, `prm/apollo-bit.md` | PRM | have for SR; section 6 |
| BANK prefix `$71xx` (E registers on 68000-family instructions) | PRM `prm/integer/bank.md`, `bank-prefix.md` | PRM, with the list of instructions where banking is "not correct yet" (`prm/integer-unit.md`) | build, for the instructions the PRM lists as working; the others trap with the prefix |
| B registers: MOVEA.L <ea>,Bn; MOVE.L Bn,<ea>; LEA <ea>,Bn; LEA (Bn),An; ADDQ/SUBQ #,Bn; CMP.L Bn,Dn | PRM `prm/b-registers.md`, `prm/integer/*-bn.md` | PRM | build |
| MOVEX (byte-swapping move) | PRM `prm/integer/movex.md` | PRM | build |
| PERM | PRM `prm/integer/perm.md` | PRM | build |
| MOVE2, MOVZ2 | PRM `prm/integer/move2.md`, `movz2.md` | PRM; the developer has acknowledged wrong flags in current cores (`new-instructions-core-12893.md`), MOVZ2 is "planned" in DS | build MOVE2 with the intended flags (those of two MOVEs); MOVZ2 trap |
| MOVEH | PRM `prm/integer/moveh.md` | PRM | build |
| TOUCH | PRM `prm/integer/touch.md`; DS marks it planned again | PRM: a prefetch hint | build as a no-operation that computes its address and faults on nothing |
| CLR8, CLR16 | PRM `prm/integer/clr8.md`, DS `decoder/int-0.md` | PRM; address steps from G (`new-instructions-core-12893.md`) | build |
| MOVS.B/W, MOVZ.B/W at `$0E00`/`$0E40` | DS `decoder/int-0.md` | Names only | trap |
| MOVE16 (AMMX) `$0EC0`/`$0ED8`, MOVE8, MOVE32, the .bm/.wm forms, MOV16Count | DS; PRM pages `move8-16-32.md`, `move16c.md` | Modes from G; register form uses V0-V31 | trap |
| CLR32, MOVE.byte/word/tripple/long, HINT | DS, marked planned | none | trap |
| RPC `$4E78`, BGND `$4AFA` | DS | none | trap |
| Line A: CLR.Q, MOV3Q, MOVS, MOVZ | PRM | In no released core (`isa-notes-measured.md`) | Line A trap, vector 10, as the 68040 |
| ABS, MIN, MAX, ANDN `$0E81` | old PRM only | not in DS | trap |
| 64-bit integer add/sub | web pages only | does not exist (`isa-notes-measured.md`) | - |

68080-only encodings share opcode space that a 68040 treats as MOVES with reserved extension bits, or as illegal.
Rule for the decoder: a 68080 form is recognised only where the 68040 would take an illegal-instruction or
line F exception, or where the 68040's own decoding requires bits that "must be zero" to be non-zero.

### 3.2 AMMX, 64-bit: the definite list

Line F, coprocessor id 7: first word `1111 111A BD EA(6)`, second word `Reg-B(4) Reg-D(4) Code(8)`.
A, B, D extend the register numbers to E0-E23. Operand `<vea>`: PRM `prm/address-modes.md`,
`prm/ammx/ammx-format.md`. No AMMX instruction changes the condition codes.
"Doc" says whether the PRM page defines the result completely: **full**, **part** (an open point is named), **none**.

| Code | Instruction | Source | Doc | Status |
|---|---|---|---|---|
| 01 | LOAD <vea>,d | `prm/ammx/load.md` | full | have |
| 01 (ext bit 12) | LOADi | `prm/ammx/loadi.md` | full; DS: discontinued | build (cheap, used by SAGA drivers only) |
| 01 (ext 4/C/8) | SPLATB, SPLATW, SPLATL | DS only | none | trap |
| 02, 03 | TRANSHI, TRANSLO (and TRANSi-LO) | `prm/ammx/trans.md` | full for HI/LO; TRANSi none; DS: discontinued | have HI/LO; TRANSi trap |
| 04 | STORE b,<vea> | `prm/ammx/store.md` | full | have |
| 04 (ext bit 8) | STOREi | `prm/ammx/storei.md` | full; DS: discontinued | build |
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
| 19 | PMULA | `prm/ammx/pmula.md` | full | build |
| 1A, 1B | PMULH, PMULL | `prm/ammx/pmul.md` | full | have |
| 1C | BFLYB | `prm/ammx/bfly.md` | full | build |
| 1D | BFLYW | same | full | have |
| 1E | UNPACK1632 (DS: UNPACKPIX) | `prm/ammx/unpack1632.md` | part: only components 0 and all-ones are shown | have |
| 20-23 | PCMPEQB/W, PCMPHIB/W | `prm/ammx/pcmpccb.md`, `pcmpccw.md` | full | have |
| 24 | STOREC | `prm/ammx/storec.md` | full | have |
| 25 | STOREILM (DS: STOREM2) | `prm/ammx/storeilm.md` | full | have |
| 26 | STOREM3 | `prm/ammx/storem3.md` | part: bit 6 of the first word | have |
| 28 | C2P | `prm/ammx/c2p.md` | part: a second operand is not defined | have |
| 29 | BSEL | `prm/ammx/bsel.md` | full | have |
| 2A | MINTERM | `prm/ammx/minterm.md` | full; DS: discontinued | build |
| 2C-2F | PCMPGEB/W, PCMPGTB/W | `prm/ammx/pcmpccb.md`, `pcmpccw.md` | full | have |
| 30-37 | PMINSB/W, PMINUB/W, PMAXSB/W, PMAXUB/W | `prm/ammx/pminb.md` ... | full | have |
| 38, 39 | LSRQ, LSLQ | `prm/ammx/lsdq.md` | full | build |
| 3E | TEX | `prm/ammx/tex.md` | part: it reads SAGA texture state | trap (belongs to the SAGA chipset, section 7) |
| 3F | REX | `prm/ammx/rex.md` | part | trap |
| - | VPERM #n,a,b,d | `prm/ammx/vperm.md` | full for registers | have, registers; memory form build |
| | B registers as AMMX address registers | `prm/b-registers.md` | full | build |
| | FREE codes 0D, 1F, 2B, 3A-3D | DS | - | trap |

"Full AMMX" in this plan is every row marked have or build: the complete 64-bit AMMX of the PRM. That is the
set real software uses (survey of released programs in the AP68040's `doc/AMMX.md`, "How the subset was chosen").

### 3.3 FPU additions of the 68080

| Item | Source | Status |
|---|---|---|
| Three-operand FPU through BANK (FADD/FMUL with E registers as FP registers) | `prm/fpu-unit.md`, `prm/fpu/*-3op.md` | trap: Apollo has dropped BANK on FPU instructions for future cores (`bank-prefix.md`, G 2026-10-26) |
| "3DNOW" FPU forms in the AMMX space, FP8-FP31 | DS `decoder/3dnow.md` | trap: encodings only, scalar or packed is not documented |
| FMOVE.D between D0-D7 and FPn (64-bit Dn) | `prm/fpu/fmove-dn.md` | build (T036); the .X form traps: its layout in a 64-bit register is not documented |
| FDBcc.L | `prm/fpu/fdbcc-l.md` | build (same rule as DBcc.L) |
| FMOVERZ | `prm/fpu/fmoverz.md` | build |

## 4. No MMU: what each instruction and register does

The model is the real chip that is a 68040 without MMU: the MC68EC040 (MC68040UM appendix B), plus the FPU.

| Item | 68040 | 68EC040 | 68080 | This core |
|---|---|---|---|---|
| ITT0/1, DTT0/1 (MOVEC $004-$007) | transparent translation: enable, base/mask, S field, cache mode, write protect | the same registers under the names IACR0/1, DACR0/1; they still set cache mode and write protection | not documented | Fully implemented as on the 68040. They are the only source of the cache mode (cachable write-through, copyback, noncachable serialized, noncachable) and of write protection (access error, format $7). With no register matching: cachable, write-through, as the EC040 after reset. |
| TC, URP, SRP, MMUSR (MOVEC $003, $806, $807, $805) | MMU registers | not implemented; the manual forbids their use | PMMU illegal (`core-at-a-glance.md`) | Supervisor: read as zero, writes ignored (TC.E can never be set, so software that tests for an MMU by enabling it sees none). User: privilege violation. |
| PFLUSH, PFLUSHA, PFLUSHN, PFLUSHAN | flush ATC | not to be used | DS lists PFLUSH as decoded; `core-at-a-glance.md` says illegal | Supervisor: no operation. User: privilege violation. |
| PTESTR, PTESTW | ATC search, result in MMUSR | not to be used | as PFLUSH | Supervisor: no operation, MMUSR stays 0. User: privilege violation. |
| MOVES | moves with SFC/DFC function codes | same | DS lists MOVES.B/W/L | Implemented; the function code only reaches the bus signals. |
| CINV, CPUSH (line, page, all) | cache maintenance | same | DS lists them | Implemented. "Page" uses 4 KB. |
| MOVE16 | 16-byte line move | same | same, and at any address | Implemented, at any address (as the AP68040 does today). |
| CACR | bit 31 DE, bit 15 IE | same | not documented | The 68040's two bits; other bits read as zero. |
| Access errors | bus error, MMU faults | bus error, ACR write protect | 68060-style frames (`isa-notes-measured.md`) | Format $7 frames as the 68040, from bus errors and DTT/ITT write protection only. |

What software does with this:

| Software | Behaviour | Source or check |
|---|---|---|
| Kickstart 3.x exec | Uses no MMU. Detects the CPU and FPU by trying instructions; sets the 68040 flag. | to be confirmed on the board in task T041 |
| 68040.library (Commodore, and the MuLib/Phase5 replacements) | Installs the FPSP for the unimplemented FPU instructions and patches CachePreDMA/CachePostDMA and CacheControl. Commodore's does not need translation. Libraries that build an MMU tree (mmu.library based) find no MMU and stay passive or refuse. | check on the board with Commodore's 40.x and the 3.2 one (T041) |
| SetPatch | Loads 68040.library when AttnFlags says 68040. | same |
| Enforcer, MuForce, MuGuardianAngel, CyberGuard, VMM, GigaMem | Need the MMU. They stop working. **This is a loss against today's AP68040, which has the MMU.** | by design; FEASIBILITY, decision D3 |
| Programs that set DTT/ITT for cache modes (CPU tools, some demos, our own boot code) | Work unchanged. | T020 tests |
| Chip RAM and I/O regions | Today the superproject marks them through the wrapper; see `MEMORY.md`. | |

## 5. 68060 instructions

| Item | Who needs it | Decision |
|---|---|---|
| FINT, FINTRZ in hardware | Code built with `-m68060` (mpega.library, faad: project notes of 2026-12-23). On a 68040 they trap and 68040.library emulates them: same result, about 100 times slower. | Execute in hardware. Invisible to 68040 software except for speed. Parameter `FINT_HW`, default 1; with 0 they trap as on the 68040 (needed for the cputest FINT groups, which pin the trap frames). |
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
| C3 | Unimplemented FPU instructions (FSIN, FETOX, ...; FINT on the 040) | trap to FPSP (68040.library) | run in "microcode", E23 destroyed (`prm/fpu-unit.md`) | Only speed, and code that runs with no 68040.library | 68040 traps; FINT/FINTRZ in hardware (section 5). A program for the 68080 that uses FSIN without the library gets a line F exception here: needs 68040.library loaded, which SetPatch does. |
| C4 | FSAVE/FRESTORE frames | 68040 NULL/IDLE/UNIMP/BUSY frames | not documented | exec's task switch, FPSP | 68040. |
| C5 | Trace (SR T1, T0) | both | T1 only, and only in special cores (`pitfalls/no-trace-mode-on-regular-cores.md`) | Debuggers (MonAm, HRTmon single step), copy protections | 68040, complete. A fused pair is not fused while a trace bit is set. |
| C6 | Exception frames | formats $0, $2, $3, $4 (FPU), $7 | 68060 style; divide-by-zero and CHK frames point to the next instruction | Debuggers, exec's alert code, 68040.library | 68040. |
| C7 | Bcc/BRA/BSR with an odd 8-bit displacement; DBcc with an odd displacement | address error at the odd target | longer branch; 32-bit counter | 68080 programs (mpega.library crashed without it). On a 68040 such code only ever faults. cputest ODD_EXC slices for Bcc/DBcc | 68080 under the switch. The corpus runs with the switch off. |
| C8 | MOVE SR,<ea> in user mode | privilege violation | allowed | Old 68000 programs that read SR in user mode are fixed by it; exec's handler never sees them. cputest privilege slices | 68080 under the switch. |
| C9 | ORI #$800,SR / ANDI #$F7FF,SR in user mode (Apollo bit, SR bit 11) | privilege violation | allowed; the bit is per program | AMMX programs | 68080 under the switch. SR bit 11 reads back as written; it does nothing else (the OS must be patched to save the registers: `Set68080` README). |
| C10 | MOVEC Rc,Rn in user mode | privilege violation | allowed | 68080 detection code that reads PCR in user mode | 68080 under the switch, for the registers this core has. |
| C11 | PCR ($808) | does not exist: illegal instruction | id $0440, revision, ESS, DFP | **Kickstart's CPU detection** may take a readable PCR for a 68060 and then load 68060.library, which expects 68060 frames. 68080 programs that read the id. | **Decision D4 for Paul.** Default: PCR is readable only after a write of the key value by `Set68080` (so the boot-time detection sees a 68040). Task T043 measures what exec 3.1, 3.2 and SetPatch do. |
| C12 | AttnFlags bit 10 | - | set by the 68080's boot ROM | 68080 programs refuse to start without it | Not CPU hardware. `amiga_sw/Set68080` in the superproject sets it. |
| C13 | Upper halves of D0-D7 on ordinary instructions | do not exist | bit-field instructions write them | Nothing documented | Never changed by 68040 instructions. |
| C14 | Line A opcodes | Line A exception | planned instructions, in no released core | Programs with a Line A handler | 68040. |
| C15 | Opcodes the 68080 reuses (`$0E00` area with extension bits, `$71xx`, `$FE00`-`$FFFF`, `$4C00` MAC forms, odd displacements) | illegal, line F, or reserved bits | new instructions | Code that expects the exception: FPU-less detection of coprocessor 7, cputest illegal-opcode slices | 68080 under the switch for the forms section 3 builds; everything else traps exactly as the 68040. |
| C16 | PADDUSW/PSUBUSW (codes 15, 17) | - | PRM and vasm: unsigned; decoder sheet of Core 12883+: signed | AVIF and WebP decoders | **Decision D5 for Paul.** Default: unsigned, as the PRM and every assembler. Not knowable without a run on a real 68080. |
| C17 | MMU instructions | work | illegal (text) or decoded (sheet) | Section 4 | EC040 behaviour. |
| C18 | Self-modifying code | needs CINV/CacheClearU | detected by the core (`prm/specs.md`) | Old games and crunchers that never flush | 68080: a store into a cached instruction line drops the line and refetches (the AP68040's `xinv` path, kept). A superset of the 68040's rule. |
| C19 | Shift counts in registers | modulo 64 | modulo 64 (`isa-notes-measured.md`) | - | no conflict |
| C20 | Misaligned and PC-relative destinations | PC-relative destinations illegal | some allowed (`prm/integer-unit.md`), with a known fault (`pitfalls/pc-relative-destination.md`) | 68080 code that writes PC-relative | trap as the 68040; ideas file I204. |

## 7. Not built, and why

The summary for Paul, with what the Apollo team did, is the table in `FEASIBILITY.md`; the reasoning for each is
in the task file named.

| Item | Kind of reason | Task file |
|---|---|---|
| Third pipe | poor value: 0.5 to 3 % | W301 |
| 128-bit AMMX, V0-V31 | not documented; not in released 68080 cores | W302 |
| FP8-FP31, three-operand and "3DNOW" FPU | encodings without semantics; BANK form dropped by Apollo | W303 |
| SPLAT, PABS, new MOVE8/16/32 forms, MOVS/MOVZ at $0E00, CLR32, HINT, RPC, BGND | not documented | W304 |
| TEX, REX | belongs to the SAGA chipset | W305 |
| 68080 "microcode" transcendentals in the core | conflicts with the 68040 (it traps to the library); possible later behind a parameter | I201 |
| Line A instructions | in no released 68080 core | W304 |
| MMU | requested: none, as the 68080 | - |
