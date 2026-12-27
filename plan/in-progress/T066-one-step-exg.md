# T066 Instructions the 68080 does in one step

## Goal

EXG in one micro-operation instead of three, and a list of every other instruction that takes more steps here than on the 68080, each with its decision.

## Needs

T042

## Reads

- `tools/ucode.py` (`EXG_DD`, `EXG_AA`, `EXG_DA`); `doc/ARCHITECTURE.md` sections 3 and 4
- ApolloKnowledgeBase `core/cpu-68080/prm/instruction-timing.md`, `decoder/`
- `study/README.md` E15: 40 EXG in a pass of SysInfo's loop

- `plan/done/T068-fpu-moves.md`, "Row 1090": the change in `rtl/ap68080_fetch.sv` that FADD.X #imm waits for (its own commit)

## Files to create or change

- `tools/ucode.py`, `rtl/ap68080_exec.sv`, `rtl/ap68080_issue.sv` (the second result can use the write port of the address update)

## Tests to write first

- EXG of every register pair, the same register twice, A7 with both stack pointers, each result used by the next instruction as data and as address; a bus error and an interrupt on both sides

## Acceptance

```
tb/run_tests.sh ; tb/run_rand.sh 1 200
tb/tools/sysinfo.py run <hex> <sim>         # at most 940 clocks a pass with one pipe (1,011 before)
```
`t_fpmove_clk` passes and leaves `tb/sets/int_wait.txt` (row 1090).
VM gate (27 December 2026, main after T068: 28,789 LUTs / +0.288 ns with two pipes, 24,407 / +0.554 with one; the image has 93 % of its slices in use and +0.013 ns): slack of the core alone not below +0.2 ns with
either pipe count, at most 150 LUTs more. (The 1,011 clocks are from before T061; measure both pipe counts first and write them here.)

## If the gate fails

EXG in two steps.

## Plan

### What the clocks are before the change

Main fd54f6b in a simulator, 27 December 2026, before any change of this task (the same programs as in T068):

| | one pipe | two pipes (`PIPES=2 FUSE=1`) |
|---|---|---|
| SysInfo SPEED, clocks a pass | 959.4 | 619.3 |
| SysInfo MFLOPS, clocks a pass | 82.5 | 81.5 |
| Whetstone, clocks a pass | 381,760 | 374,146 |
| FMath / FMatrix | 990.0 / 428,060 | 989.0 / 395,688 |
| CplxTest / Savage / TranTest | 11,203 / 1,418.6 / 9,702 | 10,081 / 1,409.6 / 9,615 |
| xSysInfo's Dhrystone | 616.3 | 540.4 |

### A. EXG

The uop: `MOV.L a=Rx, b=Ry -> d=Ry` with condition 12, last of its instruction. The ALU gives Rx's value to Ry as for any MOVE. The other operand (Ry) leaves EX on the way of an address-register update
(`ex_upd_*`, then commit's `upd_*`, then port 0 of the register file) to register `a_reg` (Rx). Decode names it `uop_t.swp`.

The same with one and with two pipes. Not taken: the second result out of AG (Ry would be read as an address: four clocks of wait in a chain of EXG); two MOVEs in the two slots (needs an exception in
commit's cut, and there is no second slot with one pipe). It goes alone: the pairing table leaves out a MOV with a condition, so issue has no new logic. Pairing would gain nothing in SysInfo's loop
(`exg d0,d1` stands before `clr.l d1 ; neg.l d0`) and would need a third write port or a rule in commit.

Hidden reads: who tracks what a uop writes, and what each does about the second register:

| Place | What it does now |
|---|---|
| issue, pairing table (`gen/ap68080_pair.svh`) | EXG is not in it, so no uop shares its group; no dependency check inside a group |
| decode (`iuop`) | the flag from the uop's condition 12; no other MOV of the ROM has one but MOVE16's (13, 14), and EXG has no operand in memory, so no pointer load either |
| agen `slot1()`, group rules (assertions) | slot 1 has no flag; the assertion forbids EXG in a pair |
| agen RR, registers still to be written by EX (`pv`, `pr`) | the second register takes entry 1 (with one pipe too: entry 1 is new there); an address waits for either |
| ... the clock in which the result is taken from `wb_res` | entry 1 of an EXG is not in `wb_res[1]`: the address waits one clock more (`sw[4]`) and takes it through the write bypass |
| ... `spec` (the front file is newer than the register file), the ADDQ banks | cleared for both registers |
| ... bus and port conflicts (`l_hold`) | a late result may not use the port of the update in that clock: EXG counts as an update there |
| ... late results still to come (`bx`, `ba`) | EXG reads both registers that it writes, so the read's wait is enough |
| exec DC3, operands of the next groups | the source "update of the group in EX" (`ue`) has the second register and the value b |
| commit: `upd_v`, `t_we` (shared port), `un_*` (update without a commit) | as an update; the uop is the last of its instruction |
| kill, exceptions, trace | one commit a group with both writes: `ue.v` needs `v3[0]`, and commit writes the update only with its uop |
| store forwarding in the D-cache | takes `wb_res` of the store's own operand, which EX already has; nothing to do |
| units (FPU, AMMX, multiplier) | read their operands in EX; nothing to do |
| lock step (`tb/sim/lockstep.cpp`, commit port) | `upd_we/upd_reg/upd_val` is already compared; the reference model runs the instruction, not the uop |
| benches: `tb_useq` (its own interpreter of the ROM), `backend_model.py` | both know the second result |

Tests: the back end alone (`tb_backend`: directed distances with clocks, random EXG), the ROM (`tb_useq`), `t_exg` (all 192 operation words in a generated sequence, checked by a table of the registers before each
instruction; plain, traced, interrupted at every clock, with bus errors before and behind; USP, ISP, MSP), clocks in `t_overlap`, lock step. A fault planted for each row of the table above.

### B. The list

From the ROM (uops) and `tb/asm/bench_insn.s` (clocks on both pipe counts) against Apollo's table of times.

### C. Row 1090

T068's change of `fetch.sv`, read again after T077, with `t_fpmove_clk`.

## Progress

- 27 December 2026: plan and the clocks before the change. The table of hidden reads was made before the RTL.
- First version of the RTL: `tb_backend` seed 0 (its new cases have the clocks of the plan) and 19 random seeds passed at once with both pipe counts.
- `tb_backend +events=-1` failed from seed 4 on, on main too, since f9d15c8 (T074): an interrupt that is still waiting at the end cuts the CPUSHA that the *bench* gives before it compares memory. Bench only, own commit. The
  leg had not run since T069.
- `t_exg` first stood still with MSP: RTE of the two frames of an interrupt takes about 40 clocks, so the next interrupt always came before the first instruction. The distance goes to 71 now.
- Faults planted one at a time, each in a copy; B `tb_backend` seeds 0 to 11, E the same with every event, X `t_exg`, O `t_overlap`:

  | Fault | pipes | found by |
  |---|---|---|
  | `spec` stays set for the second register | 1, 2 | B X (E with one pipe) |
  | the second register not in `pv` | 1, 2 | B E X O |
  | no extra clock for the second register as an address | 1, 2 | B E X O |
  | `pr` has the wrong register | 2 | B E X O |
  | the port of the update not claimed against late results | 1, 2 | B E X (the check in `ap68080_backend.sv`) |
  | a killed EXG writes its second register | 2 | B E X |
  | the second value is an update's; is a's | 2 | B E X |
  | the second register is an update's; is b's | 2 | B E X |
  | no second write | 2 | B E X |
  | DC3 does not see the second result | 2 | B E X |
  | EXG An,Am in the ROM with its operands in the wrong order | 2 | X O |

### Part B: what takes more steps here than on the 68080

Clocks here: a loop of each form on this branch, code and data in the caches, 8 copies a round, without the loop's own 0.4 clocks; one and two pipes agree to 0.2 unless two numbers stand there. 68080: Apollo's tables of times
and of efficiency (core of June 2026); "1" where only "normally 1" covers it. How often: instructions a round in AIBB 6.5's tests, SysInfo's SPEED and Whetstone (`+pairlog`), with the clocks of that round with two pipes.
**Gain** is an upper bound: every such instruction at the 68080's clocks and nothing else in the way.

| Instruction | uops | clocks here | 68080 | where it counts, gain at most | Decision |
|---|---:|---:|---:|---|---|
| EXG | 1 (was 3) | 1 (was 3) | 1 | SysInfo 40 of 849 instructions: 619 to 539 clocks, InstTest 25, EmuTest 14 a round | done, part A |
| MOVEM, n registers | n | n + 1 | 1 + n/2 | InstTest 84 of 12 registers: 521 clocks of about 4,500, **11 %**; EmuTest 98 of 5: 296 of 3,850, **8 %**; Dhrystone 0.9 % | **idea, I226**: two registers a clock need two writes of the register file; with two pipes slot 1's port is free |
| FMOVE to and from FPCR, FPSR | 2 to 3 | 17, 19 | 1 | Whetstone 2,100 a pass: 36,000 of 374,000 clocks, **10 %** (a C compiler sets the rounding mode around each conversion to an integer) | **idea, I227** |
| FMOVE.L FPn,Dn | 3 | 26 | 2 | CplxTest 36 a round, 9 %; TranTest 34, 8 %; Savage 4, 7 %; Whetstone 700, 4 % | **idea, I227** (T068's short way for .S and .D stores, with the rounding to an integer) |
| FMOVEM, n registers | 3 n + 2 | 26 in, 16 out for 4 | n | CplxTest 25 in and 22 out of 2 registers a round: about 4 %; TranTest the same; Whetstone 1 % | not worth it alone: I227 has it as its last part |
| FPU operand .D from memory, .X | 2, 3 | 2, 3 | 1 | FMatrix 4.6 % of its clocks; Whetstone 9,400 a pass: 2.5 %; CplxTest 100: 1 % | not worth it now: the data cache gives 64 bits (`msz` Q), but the FPU takes 32 a clock, at the word lines of `dn`: into the paths of P1 |
| FPU operand .X, .D immediate | 3, 2 | 10 for more than 5 words (was 13) | 1 | CplxTest 214 a round: 5 % by part C's 3 clocks | part C; more needs a wider window in D1, not worth it |
| MOVE memory to memory | 2 | 2; the second one may take a partner (T069) | 1? not listed | CplxTest 1,640 a round of 10,000 clocks: 16 %; Dhrystone 60 of 461: 13 %; Matrix 3 % | not now: two addresses and two looks at the tags in one clock, on the path to the data cache's address, the critical one. First find out what a V4 needs for it (I218's way) |
| PEA | 2 | 2; the second one may take a partner | 1 | none in these programs | not worth it: 0 % |
| JSR with a calculated address | 2 | 3.5 with its RTS | 4 + 1 | TranTest 23, InstTest 78 a round | nothing to do: faster than the 68080 |
| LINK; UNLK | 2 or 3 behind a jump of the microcode; 1 | 4 to 5 for both | not listed | InstTest 8 a round: 0.4 % if LINK took 1 | not worth it: 0.4 % |
| BFEXTU, BFFFO, BFTST Dn | 3 | 8 | 3 (BFFFO) | none in these programs | **idea, I228** with the next line: the largest gap of all, but no program at hand gains |
| BFEXTU (An); BFINS, BFSET (An) | 7 to 10 | 16; 21 to 22 | 1; not listed | none | I228 |
| MULU.L, MULS.L to 32 bits | 1 | 4 to the reader, 1 to the next one | 2 or 3 | IMath 16 of 190 clocks | not worth it: the 4 clocks are the DSP blocks' registers at 113 MHz |
| MULU.L, MULS.L to 64 bits | 3 | 6 | 3 | none | not worth it: 0 % |
| DIVx.W, DIVx.L | 1; 2 or 3 | 15; 17 | 18, 19 | | nothing to do since T065 |
| PACK, UNPK Dn; memory | 2; 3 | 3; 4 | 1? | none | not worth it: 0 %; the unit's result goes through a temporary register because the ALU merges the byte |
| ADDX, SUBX, CMPM, ABCD, SBCD memory | 2 | 2; BCD 8 | 1? | none | not worth it: 0 %; two operands from memory, one read a clock. BCD waits for a late result as data of a store |
| EXTUW | 2 | 2 (not measured) | 1 | none: 68080 code only | not worth it: 0 %; one uop if the constant of the microcode had 16 bits |
| RTD, RTR | 2, 3 | 20 to 28 | not listed | none | not worth it: the return stack does not have them; no compiler for AmigaOS uses them |
| MOVEP | 3 to 10 | 10 to 11 for .L | 1? | none | not worth it: 0 % |
| CAS; CAS2, CHK2, CMP2 | 2; 5 and more | 9; 8 for CHK2 | not listed | none | not worth it: 0 % |
| MOVE16 | 2 | 14, with its bus transfers | 4 | none | not worth it here: the line write goes to the bus, whose 4 beats alone are 4 clocks; see I220 |
| Memory-indirect address | 1 more | 5 more | 4 more | none | not worth it: 1 clock |
| MOVE CCR,Dn | 1 | 3 | 1? | none | not worth it: 0 % |
| FDIV, FSQRT | 1 | 22, 24, one at a time | 10, 22, one a clock | | T067, I210 |

Order by gain for the clocks of the whole programs: I227 (FPCR and FMOVE.L out: up to 14 % of Whetstone, 9 % of CplxTest, 8 % of TranTest), I226 (MOVEM: up to 11 % of InstTest, 8 % of EmuTest), I228. None is built; Paul decides.

## Result

(test command, result, commit hash)
