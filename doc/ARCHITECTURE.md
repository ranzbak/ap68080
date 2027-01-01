# Architecture

Marks: (M) measured in `study/`, (P) published, (E) estimated. Experiments are named E1..E11 as in
`study/README.md`.

## 1. Shape

An in-order pipeline of 17 stages that issues **groups**: one instruction per clock with `PIPES=1`, up to two
with `PIPES=2`. A group moves through the stages as one unit; there
is no reordering, no renaming and no slot sliding. This is the structure of the real 68080 (15 stages, groups,
two pipes in released cores: `ORIGIN.md`).

The pipeline is written for a 8.815 ns clock; the clock gate (task T012) has confirmed it (`BUDGET.md` section 4).

Build parameters (all in `ap68080_pkg.sv`; the complete list with defaults is in `INTERFACES.md`):

| Parameter | Values | Default | Meaning |
|---|---|---|---|
| `PIPES` | 1, 2 | 2 (T062) | instructions issued per clock |
| `FUSE` | 0, 1 | 1 | a compare and its branch in one group (section 5), with `PIPES=2` |
| `PAIR_ST` | 0, 1 | 1 | a store in slot 0 of a pair (section 4, T069), with `PIPES=2` |
| `PAIR_MA` | 0, 1 | 1 | ... MOVEA.L Rn,An in slot 0 beside an address |
| `PAIR_LU` | 0, 1 | 1 | ... the last uop of a MOVE from memory to memory or a PEA in slot 0 |
| `PAIR_UN` | 0, 1 | 1 | ... NEG, NEGX and NOT |
| `PAIR_V` | 0, 1 | 0 | an integer instruction beside an AMMX step (section 4, T087), with `PIPES=2` and `LSW=16` |
| `X080` | 0, 1 | 1 | 68080 behaviour where it conflicts with the 68040 (`ISA.md` section 6) |
| `FINT_HW` | 0, 1 | 1 | FINT/FINTRZ in hardware |
| `FTRANS_HW` | 0, 1 | 1 | FSIN, FCOS, FSINCOS, FTAN by a program in the FPU (section 9); 0: vector 11, as a 68040 |
| `FPU_BANK` | 0, 1, 2 | 0 | FP8 to FP31 behind a BANK prefix; 2: three operands too (section 9; `ISA.md` 8.24) |
| `PCR_MODE` | 0, 1, 2 | 1 | PCR never readable, after the key, always (`ISA.md` C11) |
| `DC_KB` | 16, 32, 64, 128 | 64 | data cache size |
| `FPU_DIV` | 1, 2 | 1 | core clocks per FPU step; 2 is the fallback of task T026 |
| `XC7` | 0, 1 | 0 | Artix-7 specific mapping (rule: vendor neutral by default) |

## 2. Stages

| # | Stage | Work in this clock | Registers at its end |
|---|---|---|---|
| 1 | F1 | The address chosen in the clock before is in the BTC RAM (1024 entries, 4 ways) and the direction table (4096 two-bit counters): tag compare, direction. The same address goes to the I-cache tag and data RAMs. | per way: entry taken, target, order in the block |
| 2 | F2 | The first taken branch of the block gives the next fetch address, else a redirect, else the next block. I-cache tag compare. | next fetch address (inside the RAMs), hit way |
| 3 | F3 | I-cache way select: 16 bytes of the 64-byte line plus their predecode bits. | 8 words + 8 x 4 predecode bits |
| 4 | F4 | Into the instruction window (two rows of 8 words) or the queue behind it (8 rows). An empty window takes the block one clock earlier, from F3. | window |
| 5 | D1 | Instruction lengths from the predecode bits; pick the first instruction (and the second with `PIPES=2`); move the read pointer. | operation word, extension words, PC per slot |
| 6-8 | D2 Q R S | (The operation word table, a block RAM, is read in D1, with the word D1 has just picked.) Q: the parts of a long instruction collected; decoder entry (the table's, or for 148 operation words another one, found from the word itself beside the table), lengths; attribute ROM (block RAM). A BANK prefix (68080) stops here and goes with the instruction behind it; `ap68080_x080.sv` finds what the 68080's integer additions need beside the table. R: words of both operand addresses, first micro-instruction, exceptions. S: operand addresses, branch target; redirect for a branch fetch did not know. Nothing here waits. | record per instruction (`drec_t`) into a queue of 16 |
| 9-10 | D3 I1 I2 | I1: record and microcode word (block RAM) together: operand selectors, next word. I2: the uop: base, index, displacement, update, immediates, unit and its clocks. | uop into the window of 16 |
| 11 | RR | Base and index read; the wait for address operands. Behind it nothing waits (section 3). | base, index |
| 12 | AG | Address add: base + index x scale + displacement. One address per group. | effective address |
| 13 | DC1 | Address to the D-cache tag and data RAMs; compare with every older store. | (RAM registers) |
| 14 | DC2 | Tag compare; the store to forward from is chosen and read. | hit per way, forwarded bytes; data RAM output registers |
| 15 | DC3 | Way select, byte alignment, sign/zero extension. ALU operands read from the register file. | load data, operands |
| 16 | EX | ALU per slot, flags, branch resolution, start of multi-cycle units. | result, CCR, redirect |
| 17 | WB | Commit: register file write, store into the store buffer, exception or interrupt taken. | architectural state |

Why this depth (all M, E3..E10, at 8.815 ns, small modules alone on the device):

- D2 and D3 as five clocks (T012; planned as two): three block RAMs in a row (operation word table, attributes,
  microcode), each with a register behind it, then the operand addresses. A wrong prediction costs 15 clocks (M, `t_skel`
  with `+wrong_cost=15`), two more than with the 14 stages planned; a branch that only D2 knows costs 8 (counted).
- F1/F2 as two clocks: the one-clock next-address loop has +1.22 ns, the two-clock one +2.21 ns. Two clocks cost
  one bubble on every taken branch (the model has it: `TB=1`).
- D-cache in three clocks (DC1..DC3): +1.08 ns for 128 KB against +0.50 ns in two. A two-clock cache would give
  1 to 5 % more speed in the model (`study/results/sweep.txt`, row C8 is the inverse step); it is not worth
  half the margin.
- The window is not shifted (T010, unlike the trial `x_ifq.sv`): blocks stay aligned as in memory, a pointer
  selects the words, and a used-up row is replaced by the next. That needs a multiplexer of 8 per output word instead
  of a shifter, and the PC needs no adder: it is the row's address and the pointer.
- In the trial the window shift in D1 is the tightest loop of the whole design: +1.76 ns with one decoder, +0.37 ns with two,
  **-1.85 ns with three** (E6). This is why there is no third pipe.

### Which clocks can be joined

Delay of the worst path of each clock in the fit of the full device at 7.815 ns (M, `dense_128`, T012; paths below the 400
worst are at most 7.0 ns), and what joining would leave at 8.815 ns:

| Clock | Worst path | ns | Join |
|---|---|---:|---|
| F4 | block out of the way select, into the window | - | **Done** for an empty window, which is what a redirect leaves: one more input of the window's multiplexer. Its condition is made of registers only. E: 4.5 ns, +4 |
| D1 + first clock of D2 | operation word picked (8 to 1) and into the table's address | - | **Done.** The old clock had no logic. E: 5.5 to 6 ns, +2.5; the choice of the word is not the loop of D1 (that is the length) |
| Q | table to attribute ROM's address | 7.1 | with R: no. R starts at that ROM's output |
| R | attribute ROM, first micro-address; words of the operand addresses | <= 7.0 | with S: no. ROM output (2.2), jump condition, exception, microcode address: 9 to 10 ns, -1 |
| S | exception rules to the microcode ROM's address | 7.0 | with I1: no, 13 ns |
| I1 | microcode word to the operand selectors | 7.3 | with I2: no, 13 ns |
| I2 | record to the uop in RR | 6.9 | with RR: no. RR reads the register file and compares with all pending registers |

So 17 became 15. **Proposal for 14** (not built): after a redirect read the instruction cache with the target itself, in the
clock in which the branch cache is read, instead of one clock later. The block then reaches the empty window in the clock in
which the branch cache's answer for it is worked out, so `stop`, `pred_taken` and `pred_target` must go into the window straight
from F2. E: the RAM address gets one more input, +4; F2 to the window about +1.5 (the next-address loop has +2.2 alone, and
fetch is not among the worst paths of the full device). Cost: a second way through F2 and F3, next to
the held block after a miss, the most intricate part of the fetch unit; so it wants its own task. Below 14 only the decoder is left,
and there every clock holds a block RAM or a full 7 ns.

## 3. Forwarding, stalls and flushes

Every path is listed here. A path not in this table does not exist; the implementer adds a row before adding a
path.

Forwarding into EX (operands of the ALUs):

| From | To | Select computed in |
|---|---|---|
| EX result of slot 0, previous clock (it is in WB now) | EX operand a/b of slot 0 and 1 | DC3 (encoded, registered) |
| EX result of slot 1, previous clock | same | DC3 |
| WB result and WB address update | operand register, in DC3 | the register file's write bypass |
| Address update of the group in EX | operand register, in DC3 | DC3 |
| Second result of an EXG in EX (its operand b, `uop_t.swp`) | operand register, in DC3 | DC3: the same way, `ue` has a's register then |
| The uop's own address update (`a_upd`, `b_upd`) | operand register, in DC3 | fixed |
| DC3 load data | EX operand of the same group | fixed (the instruction's own memory operand) |
| Late result of a unit (`u_res`; T028), in the clock in which it is written | EX operand a/b (with two pipes: a clock before, from `n_res`, into the operand register in DC3); operand register in DC3 through the write bypass | DC3, from `ln_v`, `ln_d` one clock ahead |
| Store data one group ahead: its EX result | load operand of EX | DC2: same bytes, same address |
| Store data two groups ahead: its WB result | operand register, in DC3 | DC2: same bytes, same address |
| Store data three groups ahead or more (WB, store buffer) | bytes into the way select of DC3 | DC2: every byte of the load is there |

The ALU operands are read in DC3, not in RR: read in RR they would miss the results of the four groups in between. So
EX needs one forwarding source per slot, not two.
| CCR of the previous clock | condition of Bcc/Scc/DBcc/ADDX... | fixed |
| CCR of slot 0, same clock | none: with `FUSE` slot 1's Bcc looks at the CCR in WB (section 5) | - |

Forwarding into AG (base and index registers):

| From | To | Rule |
|---|---|---|
| WB result | AG base/index | select computed in RR |
| Late result of a unit, in the clock in which it is written (one pipe only) | AG base/index | select computed in RR |
| Address update of an uncommitted group further ahead | RR base/index | from the front file: a second copy of the registers that AG writes, valid where the newest writer is an address update; a kill clears the marks |
| Sum of an ADDQ to An, value of a MOVEA.L Rn,An (`aq`, two pipes), two groups ahead or more | RR base/index | from its bank of the front file; the group right behind waits one clock |
| EX result | AG base/index | **not built at first.** The group waits in RR until the producer is in WB. |
| Address register update of AG (postincrement, predecrement) of the previous group | AG base | built: the update is computed in AG itself and forwarded AG to AG |
| Second result of an EXG | AG base/index | none: the reader leaves RR a clock later than for a result (r + 6), when the register file's write bypass has it |

**EXG** (T066) is one uop, alone in its group: MOVE.L of a (Rx) to b's register (Ry). The value of b, which the ALU has no use for, leaves EX on the way of an address-register update: DC3's forwarding, commit, port 0 of
the register file, with a's register instead of the update's. In RR the registers still to be written by EX have two entries a stage; the second one, slot 1's, is Rx's for an EXG.

Forwarding inside the AMMX unit, from the results in T+3 and T+4 of a uop:

| To | Select computed in |
|---|---|
| Operand registers a and b (T+1) of a uop two or three clocks behind | T |
| The register that DC2 reads for a store | DC2 |

The wait "result of EX needed as an address" is 4 clocks (AG, DC1, DC2, DC3 lie between). The real 68080
documents the same effect as a bubble of 2 or more. In the traces it is one of the three
largest losses, with multi-cycle instructions and data-cache misses (`study/results/validation.txt`).

Stalls (no stall signal is combinational across more than one stage). Behind RR **nothing is ever held**: no clock
enables, no way back. D3's groups enter a window of 16 (`ap68080_agen.sv`) and stay in it until they have committed;
`in_rdy`, the only stall towards the front end, is a register that says the window has room.

| Cause | Detected in | What happens |
|---|---|---|
| Window has no complete instruction | D1 | D1 issues nothing; later stages run on |
| Address operand not ready | RR | RR waits |
| D-cache miss, noncachable load, access over a line end, overlap with a store that cannot be forwarded, store buffer full | DC2, EX | **replay**: the group is killed in WB with everything younger, the cache does what is missing, the window issues it again |
| FP register written less than 5 clocks ago, FPU not ready for an operation | RR | FPU uops wait (section 9) |
| FPU operation whose operand makes it trap | EX | replay; the second time it stays in EX |
| Register, flag or AMMX register that a unit still owes (late result, below) | RR | the reader waits, and a uop that writes the same register; from registered busy bits and counts |
| Result bus: an address update (or the second result of an EXG) or a late result would come in the same clock as an earlier late result | RR | the uop waits a clock |
| Uop that stays in EX (divide, bit fields, compares, FPU, control registers, a unit's uop that stores) | RR | waits until no late result is under way; then RR waits: for the clocks the uop says (`n`), or until the unit's last clock (`N_WAIT`) |
| Microcode sequence running, window without room | D3 | the queue of 16 records behind D2 fills; at 8 it holds D1 |

A replay costs 8 clocks beside the wait for the memory (kill in WB, then the window's read, RR .. EX). It keeps the order rules for
nothing: only the oldest group ever reaches the bus. The accesses that need it, and what follows, are listed at the
top of `ap68080_dcache.sv`; the frequent ones (a load behind a store, a long word at an address that is 2 modulo 4)
do not. An access over the end of a 64-byte line takes two replays.

**Late results** (T028). Shift, BCD, PACK, multiply and AMMX uops without a store (`late`) leave EX after one clock and commit in WB
like a uop that writes nothing. The unit works on beside the pipeline and takes one uop a clock (ROXL, ROXR: every second). With RR in
clock r, EX in T = r + 5, the result is in `u_res` in clock w = T + `n` and is written then, through the port of the address updates.

| Uop | `n` | Reader as operand, or writer of the same register, leaves RR in | as an address | of N Z V C, X |
|---|---:|---|---|---|
| ALU, for comparison | - | r + 1 | r + 5 | r + 1 |
| Shift, rotate, BCD, PACK, UNPK | 2 | r + 2 | r + 6 | r + 3 |
| ROXL, ROXR (the next uop one clock later) | 3 | r + 3 | r + 7 | r + 4 |
| MULU, MULS; for 64 bits three uops: the product, high half, low half | 4 | r + 4 | r + 8 | r + 5 |
| AMMX, result in D0-D7 | 4 | r + 4 | r + 8 | - |
| AMMX, result in any register: for the next AMMX uop, for STORE | | r + 2, r + 5 | - | - |

With two pipes a reader as address is one clock later, through the write bypass of the register file; the others are as in the table. The forwarding inputs `S_R1`
and `F_WB1` belong to slot 1 then, so an operand takes the result where `u_res` takes it (`n_res`), into its register. The same for the address would cost
one or two more levels behind the units' longest path; it would bring Dhrystone 1.0 % and Whetstone 0.4 %.

- *Who waits* is known in RR only, from registers: 16 busy bits for operands and 16 for addresses (late results go to D0-D7 and the
  microcode's T0 to T7 only), two counts for the flags, the AMMX registers written in the last four clocks, and one bit per coming clock in
  which the result bus is taken. A store of an AMMX register is no unit's uop: DC2 reads the register beside the pipeline.
- *Program order.* A register has one writer under way at most. For each flag the CCR knows which uop owes it (its clock in EX modulo 8, `owt`); a younger
  writer of the flag ends that, and the late one is dropped. `ccr_arch` has the same for what has committed, so a kill restores both.
  A shift takes X from the shift right before it inside the unit.
- *Exceptions stay precise* because a late uop cannot trap: what can (divide, CHK2, FPU) stays in EX. A kill never takes back what has committed; the result
  still comes. The state machine of the exceptions waits for it (`u_late`, at most 2 clocks) before it reads the CCR and uses the write port.

**Units that hold EX** (`ap68080_units.sv`). Their uop stays in EX (`ex_w`) from its first clock T until the unit's result is there; in
its last clock the result stands in for both operands and the uop passes the ALU as a MOVE (or as a Bcc whose condition the FPU
gave). So the units add nothing to the paths of EX but one input of the operand multiplexer. With two pipes that input is slot 1's: the operand
registers of slot 0 take the result instead, together with `u_res` (`n_res`; one input more in DC3). Nothing is behind the uop, because RR
has waited: no stage needs a clock enable for it except EX itself. From T+1 on the uop is the oldest one and commits, so the units
write their own state (FPU registers, AMMX registers, SR, latches) directly.

| Uop | Clocks added | |
|---|---:|---|
| Read of SR, CCR; read or write of control registers | 2 | |
| Write of SR | 6, and until the store buffer is empty | section 6 |
| Bit field | BFSET 2, BF 4, BFINS 5 | offset and width; field to the top, changed, back |
| CHK2, CMP2: compare | 3 | |
| CAS, CAS2: compare | 2 to 3 + 5 | a register that is not written, or a store that waits for the result |
| Divide | 14 | DIVx.W: 15 clocks from its start to that of the next instruction, whatever the operands; DIVx.L 17, 64 by 32 bits too: one uop in front for the high half, one behind for the remainder. Before T065 41 and 56 |
| FPU: all but operations that cannot trap (section 9) | its own + 5; 3 or 4 for uops that only move data | |
| a unit's uop that stores | its own + 5 | |

**Transfers that depend on a unit** (`rt` of the uop, T016): the bytes of a bit field in memory at its first address (byte, word,
long word), the one behind them (or none), the first store of CAS2 (or none), the register of an FMOVEM slot (or none) and the
words of an FSAVE or FRESTORE frame (all, those of UNIMP and BUSY, those of BUSY). The microcode is the same for all; the
back end corrects size, displacement and strobes between RR and AG, from registers of the units (`bf_nb`, `cas2_eq`, `fp_slots`,
`fp_frame`). A cancelled FMOVEM slot also leaves the address register. The
unit's uop before them is `N_WAIT`, or two uops away, so that the registers are right by then.

Other costs of D3 in clocks: a microcode jump 2 instead of 0, MOVEM one more at its start, a memory-indirect address one more per
uop.

Flushes (all take effect on a clock edge; the redirect address is a register):

| Cause | From | Kills | Refetch at |
|---|---|---|---|
| Taken branch predicted in F2 | F2 | the F1 fetch behind it | target |
| Decode finds a branch the BTC did not know (BRA, BSR, JSR/JMP absolute, RTS) | D2 | F1..D1 | target, for RTS the return stack's top |
| A predicted branch is not one, or ends inside an instruction (stale entry) | D1 | F1..D1 | the same instruction; the entry is removed |
| Instruction cache miss | F3 | F1, F2 | after the fill the block is read again, fetch goes on behind it |
| Mispredicted direction or target | EX (registered: acts in WB) | F1..EX younger than the branch | correct address |
| Something between the two uops of a pair (section 4) | WB | slot 1 and everything younger | slot 1's instruction |
| RTE, MOVE to SR, CINV, MOVEC, NOP | WB, as a jump | everything | the address popped, or next instruction |
| Exception, access error, trace, interrupt, STOP, RESET | WB | everything; the front end then stays empty (`hold`) | nothing: the microcode of `ap68080_commit.sv`'s choice comes from D3's queue; its last uop jumps |
| Store into a line of code that is in the I-cache or on its way (MEMORY.md section 4) | WB, at the end of the instruction | everything; through `ap68080_commit.sv` as an interrupt | next instruction, when the line is invalid |

A branch is resolved in EX from the **registered** flags, or in WB if its compare is in the same group (section 5). Resolving every branch in the clock of its compare would give +1 to +10 % (model row
C7) and is ideas file I206.

## 4. Issue rules (`PIPES=2`)

Slot 1 goes with slot 0 only if all of these hold; otherwise it waits one clock and becomes slot 0:

1. Both records wait in D3's queues. (Any two neighbours can be a pair; slot 0 and slot 1 are not tied to the slots of D1.)
2. Both are instructions of one uop (slot 0: or the second and last one of a MOVE from memory to memory or a PEA, `PAIR_LU`) that needs the ALU for one clock at most: no unit (shift, multiply, divide, bit field, FPU, AMMX), not
   privileged, no E or B register, no memory-indirect address. A branch predicted taken only in slot 1; slot 0 may be a branch predicted not
   taken; one branch at most. A store in either (slot 0: `PAIR_ST`).
3. One address per clock: memory operand, LEA, MOVEA, ADDA, SUBA, ADDQ and SUBQ to An, push and pop use it. But ADDQ or SUBQ to An, and in slot 0
   MOVEA.L Rn,An (`PAIR_MA`), goes beside any address without an index: its sum comes from its slot's ALU then (`aq`), and AG also works it out for the addresses that follow.
4. Slot 1 reads no register and no flag that slot 0 writes (except a Bcc the flags, section 5), and writes no register that
   slot 0 writes.
5. (Not needed any more: slot 1 may write an address register that slot 0 uses; AG has read it; that holds when the pair is replayed too.)
6. No trace bit is set. No interrupt is pending. The back end sees to this one (below).

Which first uops qualify, and what they read and write, comes from the microcode: `tools/ucode.py` writes `gen/ap68080_pair.svh`. The registers and the
rest are worked out when a record enters its queue (`pat_t`, a few bits beside the record), so at the heads only the compares of rule 4 are left.

**The way of two instructions through D1 to I2.** D1 gives out a second instruction only if the predecoder allows it (`lane1()` in `tools/ucode.py`): at most three
words, no full extension word, none that takes an exception in D2, none of the FPU, AMMX or the wide registers, no PC-relative operand, and none that a BANK prefix may be in front of.
That covers all that can be in a pair but some long ones, and lane 1 of D2 is a small decoder. The others go into lane 0 a clock later. The four predecode
bits of a word say it too (`pd_enc`): lengths go to 5, so codes are left. Lane 1 runs one clock behind lane 0: its table address is a register then. So lane 1's record is the
older of the two that come out together; lane 0's record says whether its follower is in lane 1 (`fol`). Each lane has its own queue of 16, and `turn` points at the
lane with the oldest record. A redirect of lane 1 (a branch only D2 knows) also drops lane 0's record of the same clock. The microcode ROM has a second
port for slot 1.

### What the back end asks of a pair, and what may come between its two uops (T060b)

`ap68080_agen.sv` stops the simulation with a message when a pair breaks one of these: both uops are the only one of their instruction (slot 0's the last one at least), without exception, without
a unit, not CHK, not TRAPcc; at most one has an address (but `aq`); at most one is a branch, and in slot 0 only one predicted not taken; rule 4. Rule 6 and
the place of a store are *not* asked: `ap68080_commit.sv` sees to them.

A pair commits as one. Where something has to come between the two, it is **cut**: slot 0 commits, slot 1 has no effect at all, its instruction is fetched
again and is in slot 0 then, where everything works as with one pipe.

| Cause | How it goes on |
|---|---|
| Wrong prediction in slot 0 | redirect to the target, as for a branch alone |
| Slot 1's access is forbidden, had a bus error, or waited for a store that had one | the state machine, without an exception: to slot 1's PC. The access comes again and faults in slot 0 |
| T1, T0 or a trace that is due; `x_any` in front of a late branch (section 5) | the state machine: the trace of slot 0's instruction |
| Store of slot 0 into code | the state machine: slot 1's instruction is fetched when the line is invalid |

An interrupt, a store's bus error and a chipset write into code are taken behind slot 1: the pair commits whole. That is the end of an instruction too, and it
must be so: the read of slot 1 may have reached a device. For the same reason a cut is known in EX the first time a pair comes there, before its access can go to the
bus; only the bus error comes later. An exception of slot 0 (access error, jump to an odd address) reports slot 0's PC: a second small table beside the window has it.
A slow access of either slot replays both.

**Why the rules are there, and which are not needed** (T069; the clocks of each: `plan/`, T069):

- *A store in slot 0* was left out for the code it may change: slot 1 could be that code. The cut above does it, as for all else that can come between, and what else a store can
  start is the same as with one pipe: a forbidden address is slot 0's exception (nothing commits), a bus error of a posted store comes at a later end of an instruction,
  the data and its forwarding know their slot. Slot 1 has no access then: rule 3.
- *A branch predicted taken in slot 0*: slot 1 would be the target's instruction. The queue has it in the right order, but its PC, the restart behind a cut and the return stack all take slot 1 as
  the instruction behind slot 0. With stores in slot 0 it brings 0.2 to 1.4 % at most: not built.
- *Two addresses*: one address stage, one port of the data cache. That stays; MOVEA.L Rn,An needs neither. Only in slot 0: the group behind it waits a clock for the value as an address, and
  a MOVEA in slot 1 is there right before the instruction that uses it (Dhrystone 0.6 % slower).
- *A register that slot 0 writes*: both read their operands in the same clock. Up to 11 % on AIBB's Sieve, but a second ALU behind the first does not fit into the clock.
- *One uop*: what can come between two instructions comes behind the last uop of the first; the ones before it have committed. So the last one may have a partner. It is allowed where the uops
  before it leave only T0 and an address register (MOVE.2, PEA.0). Not in slot 1: the first uop is no end of an instruction, and a cut there would be one more case.
- *NEG, NEGX, NOT* went alone because NBCD, which needs the slow unit, had the same microcode routine.

**An integer instruction beside an AMMX step** (`PAIR_V`, off). The AMMX instruction's last step is in slot 0, the integer instruction behind it in slot 1; the other order does not
pair, for the unit's words come through slot 0. Rules 1 and 3 to 6 hold as they are; rule 2 lets these AMMX instructions in (`pat_t.vs`): operations, LOAD and STORE of both forms. Not those whose result goes to D0-D7
(64-bit form: it comes late, and `wst` has no slot 1), a counted or masked move, a register list, a B register as base and a memory-indirect address. Slot 1 then takes nothing with an operand in memory or a stack (`pat_t.mm`),
and no DBcc. `alt` has the AMMX instruction's words, so a Bcc brings its target, or the way on if it was predicted taken, as its own operand a (`ex_t.v` in slot 1). Clocks in the cache:
5 to 15 % fewer in loops with a pointer or a counter beside the unit's steps, 2 % in long blocks (IDCT, YUV to RGB).

**ADDQ and SUBQ #,An beside another use of the address stage** (`uop_t.aq`; on the clock model most of what the second pipe brings to Dhrystone: 4.5 % fewer
clocks without it, 12.6 with it, 6.1 if the sum only comes out of the ALU). The uop is an `ADD.L #imm,An` of the ALU without flags, so commit, replay and cuts know
nothing of it. A small adder in AG makes the sum once more for the addresses that follow. An comes through the read port and the forwarding of the index, so the
other uop has no index (that costs nothing on Dhrystone). MOVEA.L Rn,An in slot 0 goes the same way: the ALU copies Rn, the port reads Rn, the adder adds 0, and the bank is that of the
destination. The sum goes into a bank of its own beside the front file at the end of AG: the next group waits one clock for it as base or
index, a later one does not. That clock costs nothing on the traces either, and without it the adder of the address, the
critical path, would have one more input. An `aq` never comes alone, and there is at most one in a group.

Measured on the traces (`study/results/sweep.txt`): 80 to 89 % of the clocks issue one instruction even with
three slots allowed; the second pipe plus fusing gives 5 to 15 %.

## 5. Compare and branch in one group (`FUSE=1`, T061; two pipes only)

Not a fused uop: an instruction that writes the flags in slot 0 and a Bcc that reads them in slot 1 are an ordinary pair with a mark (`ex_t.lb`, "late
branch"; not DBcc). Rule 4 allows it. Everything said about pairs in section 4 holds, but for this:

- **The branch is resolved in WB**, from the CCR, which has slot 0's flags then: flags, condition and "wrong" are three levels; behind the ALU in the same clock they
  do not fit. A Bcc in the group behind its compare is resolved in the same clock as this one, so a wrong prediction costs what it costs without the pair.
- **A wrong prediction** (`lmis` in `ap68080_commit.sv`): the group behind is in EX then. It does not commit, and its access has not been on the bus. The redirect
  comes in the next clock; the CCR comes back from the committed one, as after every kill.
- **`res` comes in WB, a clock before the redirect** (`bres_t.was`). The way from the CCR ends in registers of the fetch unit: the address of the direction table looks at
  `bres_t.tk_r`, a register, because no late branch is reported in the clock of a redirect.
  So a redirect in the clock of `res` does not say whether that branch was predicted wrong: for a late one it comes a clock later (T084: the direction table did not learn from those).
- **A uop for a unit** does not leave RR directly behind such a pair: a unit cannot take its start back. It waits one clock.
- **Cut**: with `x_any` set (an interrupt and the like) the pair is cut in front of the branch.

The other pairs of the 68080's manual (MOVE + op, MOVEQ + op, zero and sign extending loads, two MOVE.L to one 64-bit store) bring 2.1 to 2.7 % of Dhrystone together
on the model, and less than 1 % of the other traces (`study/results/fuse.txt`): not built.

## 6. Precise state

Nothing changes architectural state before WB: registers, CCR/SR, memory (stores wait in the store buffer and
leave it only after their instruction has committed), the address-register updates of predecrement and
postincrement (carried with the uop, written in WB). Write-protect faults and bus errors of loads are attached to the uop
and taken in WB. This is what makes the 68040 format $7 frame simple here: the faulting instruction is restarted from its beginning
(`ISA.md` section 4).

**Access errors** (T023). The error flag of a read ends in a register of the data cache; the group is issued again as after every slow access, and only then the flag joins
the write-protect fault on its way to WB. The restart needs three things. The (An)+ or -(An) of an earlier uop is put back: one entry in `ap68080_commit.sv` (`un_*`). MOVEM and MOVE2 write a loaded
base or index last. And registers that MOVEM has loaded are loaded again.
A posted store is over for its instruction when its error comes. `ap68080_werr.sv` keeps it (32 long words), `x_any` stops the program at the next boundary, and the state machine puts it into the
frame's WB1 or PD0 to PD3. A load that had to wait for stores ends there too (`we_ld`): it would see the old memory. S_NEXT waits for the bus in front of an access or address
error's frame and of STOP. Order at a boundary: the instruction's own exception, RESET, trace, a store's error, interrupt, STOP.
A fetch error is asked for a second time when the program is sure to get there, then `fe_v` goes to WB beside the window, which is empty.

Interrupts are taken in WB between two instructions, never inside a
microcode sequence. (The AP68040 also takes them inside MOVEM, MOVE16 and bit fields; not built, for they are done in tens of
clocks here.)

**CPUSHA and CPUSHP** (T074) take up to 2.7 ms, so an interrupt ends them early (MEMORY.md section 2). The unit then ends with `X_AGAIN`: attention without an exception. The uop is no commit, its instruction
is not traced, and `x_pc` is its own PC, so the frame of the interrupt holds the address of the CPUSH itself. If the request has gone away before the choice, the program goes on there too. From the pins
to the read of a clock by the handler's first instruction: at most 504 clocks (4.4 us) with 15 clocks in front of every access (`t_cpushirq`). The fetch unit begins no line while the exception is written (`exc`, T081): one
that the predictor asked for came between the vector and the handler, 85 clocks.

**One place decides** (`ap68080_commit.sv`, T017). `x_any` is a register: an interrupt above the mask, T1 or T0 in force, a trace
that is due, a store or a chipset write into code (MEMORY.md section 4). With it, the last uop of an instruction ends in a flush without a jump, as an instruction with an exception
does. The state machine behind it needs three clocks (cause, next PC, choice) and then writes T8 to T12, one a clock, through the
write port of address updates, while the routine is already on its way through D3. Nothing of this is in the path of issue
or forwarding; EX to `kill` has one more term.

The order (UM table 8-4): the instruction's own exception, RESET, trace, a store's bus error, interrupt, STOP. After an exception's routine the
same choice is made again before the handler's first instruction: an interrupt that waits comes there, as the UM (8.3) says, and a
trace of the instruction that trapped (T1; CHK, TRAPV, TRAPcc, divide by zero, TRAP, format error).

**A request must stay until it is taken** (UM 8.2.9), at every level. One that goes away before the choice (`S_PICK`) is
forgotten, also the edge of level 7, and the program goes on; one that goes away after it is taken with the level it had. Level 7 that
has been on the pins since the reset is no edge: Minimig's IPL register reads 7 for some clocks after a reset (`t_nmi_gone`).

**Vector 20** (`ipl_v20`, for the audio unit of the Minimig). The input is a fourth pin of the level: it goes through the same two samples, which must agree in all four, and `v20` changes with `lvl`.
So S_PICK takes level and vector of one sample: if the source at vector 20 goes away and another at level 4 comes before the choice, it is the autovector. Any other level with the pin high is that level's autovector.
With the pin at 0 all of it is constant (`t_vec20`, 2 LUTs and 4 flip-flops by yosys).

**SR and stores.** A write of SR (MOVE, ANDI, ORI, EORI to SR, RTE, STOP) waits until the stores in front of it have been
answered on the bus, then five clocks more until the level on the pins has met the new mask. So a handler may clear its
request with its last store and return at once; without this the interrupt was taken twice (`t_irq_fuzz`). NOP waits for the answer too.

**Latency of an interrupt**: from the pins two samples that must agree, one register for the mask, one for `x_any`, the end of
the instruction in EX, then 11 clocks to the first uop of the routine in WB. Measured numbers: `VERIFICATION.md` section 3b.

## 7. Units

| Module | Source | Change |
|---|---|---|
| `ap68080_pkg.sv` | new, with the uop struct of `ap68040_pkg.sv` | fields for the E and B registers, 64-bit size, fused forms |
| `ap68080_fetch.sv` | new (trial: `study/rtl/x_ifq.sv`, `x_btc.sv`) | F1..F4, I-cache 32 KB (the ways of a set in turn: `MEMORY.md` section 2), predecode at line fill, BTC, gshare, return stack 16, register-call prediction (the AP68040's `predict-fpu` findings) |
| `ap68080_predec.sv` | `ap68040_predec.sv` | run at line fill, from a block RAM of 1024 x 36 that `tools/ucode.py` makes (`emit_predec`, with `AMMX128` a pair of tables of its own; `tb/unit/tb_predec.sv` compares all operation words with the decoder's table), 4 bits per word: length (3) and "branch" (1); with two pipes also "lane 1 of D2 can do it", in the codes that are left |
| `ap68080_decode.sv` | `ap68040_decode.sv`, `tools/isa.py`, `tools/ucode.py` | D2; the decoder itself, once for each lane, is `ap68080_dlane.sv`. The attribute ROM has a register behind it (the AP68040's worst path starts in this RAM: E9); a table of its own (`rtl/gen/ap68080_pd_rom.svh`); no MMU instructions. Reference of `tb/tb_decode.sv` and `tb/unit/tb_useq.sv` |
| `ap68080_issue.sv` | `ap68040_useq.sv` (trial: `study/rtl/x_join.sv`) | D3 with the microcode sequencer; the microcode is kept. No update of an address register is delayed into a later uop, and MOVEM loads its registers in order from a copy of the address. Groups: section 4. I1 and I2 of one slot are `ap68080_iuop.sv` |
| `ap68080_rf.sv` | new (trial: `study/rtl/x_rf.sv`) | section 8 |
| `ap68080_agen.sv` | new | AG |
| `ap68080_dcache.sv` | new (trial: `study/rtl/x_dc.sv`) | DC1..DC3, store buffer, cache modes, the way of the next line: `MEMORY.md` |
| `ap68080_exec.sv` | new (trial: `study/rtl/x_ex.sv`) | one `ap68080_alu.sv` per pipe |
| `ap68080_alu.sv`, `ap68080_alu_pkg.sv` | `ap68040_alu.sv` | controls decoded in DC3; Z of a sum beside the adder. The old module is the reference of `tb/unit/tb_alu.sv` |
| `ap68080_units.sv` | new, around the next three, the multiplier and the FPU | only in pipe 0 |
| `ap68080_div.sv` | new (T065) | divide: below |
| `ap68080_slow.sv` | `ap68040_alu_slow.sv` | shifts, BCD, PACK; the shifter is one right funnel whose amount is formed one clock earlier. Reference of `tb/unit/tb_slow.sv` |
| `ap68080_bf.sv` | new; function of `ap68040_backend.sv` | bit fields: one rotator of 40 bits used two or three times (T016) |
| `ap68080_werr.sv` | new | the stores that had a bus error, until commit has made their frames |
| `ap68080_commit.sv` | new, exception sequencing taken from `ap68040_backend.sv` | WB, frames, interrupts, trace, control registers |
| `ap68080_cmtq.sv` | new | simulation only: the commit port in program order (`INTERFACES.md` section 3) |
| `ap68080_biu.sv` | `ap68040_biu.sv` | speaks the memory port of `MEMORY.md` directly; 64-byte fills |
| `ap68080_snoop.sv` | new | the chipset's writes into code, `MEMORY.md` section 4 |
| `ap68080_fpu.sv` | new arithmetic, from `rtl/fpu/ap040_fpu.v` | section 9: 53-bit mantissa, full clock |
| `ap68040_fpif.sv` | nearly unchanged | FPU instruction interface, frames, exceptions |
| `ap68080_ammx.sv` | `ap68040_ammx.sv` | three clocks (T012; reference of `tb/unit/tb_ammx.sv`); PMULA, BFLYB, MINTERM, LSLQ, LSRQ (T032) |
| `ap68080_ammxv.sv` | new | the same unit with the 128-bit form and V0-V31, in place of `ap68080_ammx.sv` with `AMMX128=1` (T087) |
| `ap68080.sv` | new | top |

**The microcode ROM has 1,024 words, and 954 of them are used** (`tools/ucode.py` prints the number at every run; a jump has 10 bits). Look here before adding a routine: 70 words are left.

**Divide** (`ap68080_div.sv`, T065). Not iterative: twelve clocks in a row, each with its own multipliers, so nothing is multiplexed; it uses DSP blocks (18), which are free, instead of LUTs.
Divisor and dividend are multiplied by the same power of two, each with its own sign, so that both are positive and the divisor is D' in [2^31, 2^32]. A table of 512 straight lines gives
1/D' from below with an error under 2^-17.9. Two estimates of 16 bits (q1, q2) follow, each with its exact remainder; q1 * 2^16 + q2 is the quotient or one more, and the sign of the second
remainder says which. `tools/divrom.py` makes the table and has the proof, over every D'; the assertions in the module check its two bounds in every simulation. The remainder is n - q * a in 32
bits, of the operands as they came. A quotient that does not fit is seen at the shifted dividend (more than 64 bits) or at the quotient itself (34 bits and a sign).
The length is fixed, so RR restarts before the end (`wake`), as it does for the units with a known `n`. Two things differ: a divisor of 0 ends the uop in T+1, with a trap; and a quotient that
overflows leaves the register alone, so at the end (`u_no`) the address stage forgets that EX writes it. DIVx.L writes Dq like DIVx.W; the uop behind it (MDRES) brings Dr as a late result, and none
if Dr is Dq or if the quotient has overflowed.

`ap68040_atc.sv` and the table-walk part of `ap68040_dmu.sv` are not carried over.

**Prediction** (`ap68080_fetch.sv`). The BTC is indexed by the 16-byte block; an entry is a branch that was taken once: place of
its last word, kind, target, 14 tag bits. Not-taken branches are not in it. The direction table is read with the block's
address against a history of 9 bits that only *taken* branches change (two bits further, then the low bits of the branch's
address), without the last one before the block, so that it is known when the address is. Measured with the traces of
E2b, mispredicted conditional branches per 1000 instructions (Dhrystone / mpega / Ink C): this 3.2 / 15.4 / 3.8, a
gshare with the outcomes of 12 branches as in E2b 7.9 / 14.4 / 3.9. The return stack and the history exist twice: ahead with
fetch, and behind with the resolved branches; a redirect from EX copies pointer, top and history. A redirect from D2 or D1
repairs nothing: what wrong-path blocks did to them stays until the next redirect from EX.

**Training** (T084). An update takes the table's second port for two clocks, read and write; a branch resolved in the clock between waits (`h_n`, one place, the newest gets it: only the third of four or more
in a row does not train the table). Every branch counts, not only those predicted wrong: compare and branch pairs in a row are resolved in every clock, and one that never trains stays wrong for ever once another
branch with the same counter has turned it. Wrong conditional branches per 1000 instructions with the second of two dropped / kept if it was wrong / always kept (`study/model/brupd.py`): mpega 21.6 / 14.7 / 14.2,
Dhrystone 6.3 / 3.2 / 3.2, Ink C 4.1 / 2.4 / 2.4.  The model takes more branches for neighbours than the core does: simulated, Dhrystone and Ink do not change, two demo pictures gain 3 and 18 %, AIBB EmuTest loses 1.2 %
(a branch that goes the other way every time: a counter that learns is always wrong there, a stuck one every second time).

## 8. Register files

- **Low file**: 32 entries x 32 bits (D0-D7, A0-A7 with the active stack pointer, 14 microcode temporaries). Ports: a result per pipe and one address-register update (there is
  one address per group) to write; a and b per pipe, base and index to read: 2W 4R, or 3W 6R with two pipes.
  Built from distributed RAM with a last-writer table. Measured (E4, 32 bits wide): 573 LUTs for one pipe, 2,036 for
  two, and with 64 entries 3,180 for two and 7,226 for three.
- **Wide file** (inside `ap68080_ammx.sv`): 32 entries x 64 bits: E0-E23 in full, the upper halves of D0-D7 and, in the lower
  halves of those entries, B0-B7. The two halves have their own write enables. 1 write and 3 reads.
  Every instruction that touches it (BANK prefix, AMMX, the 64-bit integer forms) issues alone in slot 0, so the
  second pipe adds no port here. 332 LUTs (E4). This split is what keeps the files small: one 64-entry file
  with the ports of two pipes is 3,180 LUTs.
- USP/ISP/MSP, VBR, SFC/DFC, CACR, ITT/DTT, PCR: plain registers in `ap68080_units.sv` (USP, ISP, MSP: register file). Whether PCR may be read or written is decided there too, not in decode: the key is data.

Ordinary 68040 instructions never write the wide file (`ISA.md` C13).

**E and B registers in integer instructions** (T030). The integer pipeline has no port to the wide file. An instruction with
one or two such registers runs its ordinary microcode routine on temporaries, T4 for the first and T5 for the second:
the record's `rt` is then a word or two that load them (`PRE_*`, an AMMX store of bits 31 to 0 into a temporary), the jump
`RT2` leads to the routine (`rt2`), whose register fields are renamed (`ren`), and behind the routine's last word the
sequencer goes on to `POST_*`, which writes back what `wr` names (an AMMX load of bits 31 to 0; the upper half stays).
Exceptions come before the write back, interrupts and traces behind it. DBcc with an E register has a routine of its own
that writes back before it branches. Cost: 1 or 2 uops in front, 1 or 2 and an empty clock behind, and the waits for them.

## 9. FPU

Decision D6 (Paul, 2026-12-24): 64-bit precision like the 68080, not the 68040's 80 bits. The FPU is a new arithmetic
unit on the full clock (task T026) behind the AP68040's instruction interface.

**Format inside.** Sign, 15 exponent bits, 53 mantissa bits (69 bits per register). The mantissa is that of a
double, so every result in a double's range is the double an IEEE 64-bit unit gives. The exponent keeps the
68040's range: 4 bits per register buy unchanged FMOVEM/FSAVE images, no new overflow cases, and the exponent
range that 68040.library's FPSP works with. The 68080 has 11 exponent bits.

**Rules** (the 68080 documents do not describe these; they are our choice, nearest to the 68040):

- FPCR precision "extended" and "double" both round to 53 bits; "extended" keeps the 15-bit exponent range,
  "double" keeps the 68040's double range checks; "single" as the 68040. All four rounding modes are IEEE.
- FMOVEM.X and FMOVE.X use the Motorola memory layout; the 11 lowest mantissa bits are written as zero. A register
  saved and restored is unchanged, so the 68080's 47-bit loss at a task switch does not exist here.
- An extended operand from memory with more than 53 mantissa bits is rounded: by the FPCR mode in arithmetic and
  FMOVE, to nearest in FMOVEM. This input rounding does not set INEX2.
- FSAVE frames of a trapped instruction hold the memory operand unrounded (all 64 mantissa bits), so the FPSP sees
  what the program gave it.
- FDIV and FSQRT are correctly rounded to 53 bits (the 68080: about 40).

- A NaN with ones below the 53 bits keeps one of them (bit 11 set), so it stays a NaN. The 68040's default NaN is
  all ones in 53 bits.
- WBTEMP of a frame: 53 bits, bit 10 guard, bit 9 zero, bit 8 sticky (one in any place below the guard bit;
  a quotient below 1 has no true round bit), bit 0 = the result was rounded up; the
  frame's GRS field is 0 for it. ETEMP of a denormal single or double from memory: its fraction in extended
  format, integer bit 0, under the exponent $3F80 or $3C00 as WinUAE (Motorola's FPSP puts in its own); the 80-bit unit loses 16 bits of the operand there.

**68040.library's FPSP on 53 bits** (T027, measured with 46.3; `sw/fpacc/run.sh`). The FPSP counts on 64 bits in five places. FSIN, FCOS and FTAN are useless from |x| = 15 pi on (FSIN(100) = -7e17)
and lose up to 5 digits next to multiples of pi below it; FMOVE.P to memory is mostly one too small in the last digit (100 gives 99.9); FTENTOX is up to 586 units off from x = 256; the logarithms up to 18 units for
x = 0.7 to 0.94. All others are within 5 units of a double's last place, FMOD, FREM and FSCALE exact, special values and exceptions right. The causes are listed in T027.
**Repair:** `sw/fixfpsp/FixFPSP`, an Amiga program run after SetPatch, changes the constants in memory (T071; 46.3, 40.2 and 37.30). In the model every function is then within 3.5 units, FSIN, FCOS and FTAN against
the FPSP's own pi/2; packed output is right in 15 digits in 95 %. Not yet run on a board.

**Speed.** One pipeline: D reads the registers, P1 forwards, compares and swaps, P2 aligns or subtracts (nine 24 x 17
products), P3 adds or counts leading zeros, P4 normalises, P5 rounds, P6 writes and forwards. FADD, FSUB, FCMP, FMUL,
FMOVE: one per clock, a dependent one 5 clocks later, after FMUL 5 or 6 (68080: 6 and 5), for operands that are zero or have an exponent
within +-60 of the bias, infinities and quiet NaNs, and with no exception enabled. Everything else goes through the same stages under a state
machine: 12 clocks, one at a time; arithmetic with an integer operand 6 (two passes, T068). FDIV and FSQRT: 21 and 24 clocks from start to start, not
pipelined (68080: 10 and 22, pipelined); a divide by a power of two 12.

**Infinities and quiet NaNs** (T079). No ordinary operand has both upper exponent bits set, so P1 sees from those two bits that an operand is special and from mantissa bit 51 that it is a NaN; the
registers have no class bits. P1 chooses the operand that is the result (two NaNs: the destination's; two infinities: the destination's) and sends it down the adder's far path as a move, without a rounding place. P6
makes the condition codes I and NAN out of the result's own bits. Infinity minus infinity and zero times infinity (OPERR) go the same way, for nobody can tell them at issue: with no exception
enabled they cannot trap, exponent bit 15 marks them, and P6 writes the default NaN and the status. After a reset the registers are default NaNs and ready. With the state machine: signalling NaNs, everything while an exception is
enabled, FDIV, FSQRT and FSGLMUL (7 clocks with such an operand), and a zero that FMOVEM loaded with an exponent.

**FDIV, FSQRT** (T067, `ap68080_fdiv.sv`; 67 and 66 clocks before). Three digits of 18 bits, three clocks each, a root four: E multiplies the 25 upper bits of the remainder by the table's value of 1/a or
1/(2 sqrt x) (1024 x 36, one block RAM, value and slope), M multiplies the digit by the divisor or by twice the root so far, S takes the product out of the remainder. The remainder is exact, so an estimate
need not be: the next digit, which overlaps, takes in what it left. `tools/fdiv.py` makes the table and proves from its 1,024 intervals that the last digit is off by less than one unit of place 54. So the
sign of the last remainder says whether the quotient is one unit less (P2's subtraction takes it off, `p2_bo`) and whether it is 0 is the sticky bit; P5 rounds as for any other result. Every precision, mode, denormal result and
exception goes that way, so nothing is rounded twice. The table and the first remainder come while the state machine classifies. 6 DSP blocks.

`FPU_DIV` = 2 (half clock, two-clock constraint on the cells of `u_fpu`) was the fallback had T026 missed the full clock;
it is not needed (`BUDGET.md` section 4).

Effect (model, full clock against half clock): one pipe 2.03 against 1.29 on Whetstone, +15 % on Ink C, +7 % on
Ink AMMX (`study/README.md` E12).

An FPU instruction issues alone in slot 0. Its exceptions are taken in WB (pre- and post-instruction
frames as in `ap68040_fpif.sv`).

**FINT, FINTRZ** (`FINT_HW`) are moves in the same pipeline, one a clock, a dependent operation 5 clocks later: only the place at which they round is another one. The
mantissa is not shifted. P2 counts the bits below the binary point from the exponent, P3 makes a mask of them and decides (guard, sticky, mode), P5's incrementer adds
one below the last place, the carry running through the masked bits, and clears those. A value below 1 enters P4 with the exponent of 0.5 and all bits masked: it is 0,
or 1 by the carry. The same mask is the 29 low bits of a single result. FMOVERZ and FMOVEURZ are integer stores that round in P3 with the mode RZ (`p1_rz`).
An enabled INEX2 of FINT leaves FPTEMP of the frame 0.

**FP8 to FP31, three operands** (`FPU_BANK`, T082). Decode hands the prefix on as `fb`: two bits for each of the two register fields and the whole number of the register
written (the xor is done there). From there on only numbers get wider, no operand and no result has a longer way in the arithmetic: the register file is 64 deep (a program of
`ap68080_ftrans.sv` has the upper half), the copy that stores and compares read 32. Whether a register can be read next clock is asked for the two numbers of the next request (`rdy`) and no
longer kept for all: one 5-bit compare for each stage. In RR the results on their way (`fd`) are compared with 5 bits; `fp_bsy`, which holds back a store or a compare, still knows 8 registers,
so FP9 waits for FP1. What would need an FPSP cannot get one (a frame has three bits for a register): a denormal source is normalised as for a program, a result below the range is 0.

**FSIN, FCOS, FSINCOS, FTAN** (`FTRANS_HW`, T072) are programs of 103 to 163 operations in the same pipeline. `ap68080_ftrans.sv` is a counter, a ROM with the programs (1024 x 36) and
one with constants and the table (1024 x 69): 3 block RAMs. `tools/ftrans.py` makes both, schedules them and describes the method: x times 1/(2 pi) by Payne and Hanek for any size of x, 128
table angles a quadrant, two terms of the series, the result as a sum of two registers. There are no branches and no interlocks: a program is linear, every latency is in it as empty words, so it
always ends. The working registers are 8 to 31 of the register file, whose LUT RAM is 32 deep anyway; constants come in through its write port.
To the rest of the core the instruction is one for the state machine, like FDIV (`left`, `lng`, `fp_jam`): integer code and interrupts go on, FPU instructions and FSAVE wait. The state machine
handles what is special (`S_DEC`), starts the program (`S_T0`), waits for its `fin` word (`S_TU`), and adds the two halves (FTAN: divides them) with the user's rounding as it does an FADD; so nothing is visible
before the end, and an operation that is thrown away leaves nothing. FSINCOS runs the last words again for the sine (`tail`). While a program runs, `rm_q` holds "to nearest".

| | clocks to the result, \|x\| < 2^17 | above | through 68040.library |
|---|---:|---:|---:|
| FSIN, FCOS | 152 | 192 | 2,489 |
| FSINCOS | 179 | 219 | |
| FTAN | 184 | 224 | |

Right to 0.54 units of a double (FTAN 1.7), measured with 4,000 random arguments in each range up to 2^1023; next to a multiple of pi/2 up to 6e4 units (a 68040, T027: 6e14). Below 2^-63 the sine is x and the cosine 1 (in RZ and RM the number before 1).
As 68040.library leaves it: INEX2 for every finite operand but 0; an infinity gives the default NaN and OPERR; the register is written with INEX2 or UNFL enabled and kept with OPERR or SNAN; the exception
comes with the next FPU instruction. A denormal operand does not trap. An operand in packed decimal still goes to the library (vector 11).

**A double in Dn** (X080) is two halves in two register files. `FPU_K_LDQ` gets the upper one out of the wide file as an AMMX store does, then runs the operation with
T0 and Dn; `FPU_K_OUTQ` stores into T0 and Dn and loads T0 back into the wide file. T0 has the old upper half until the result comes, and a GET of a store that
traps writes nothing, so Dn is unchanged then.

**Beside other instructions** (T029). An *operation* (FMOVE, FADD, FCMP ... to a register: the fused CHK) that cannot trap leaves EX after one clock and commits; the
FPU works on alone. FP registers are not in the commit port, so nothing else has to know when it is done.

| What | Known in | What happens |
|---|---|---|
| The instruction's words are in order, the hardware has the operation | D3 (`fp.ov` of the uop, `freg_t`) | else the uop blocks |
| No exception enabled or pending, no operation released (`fp_slow`) | RR | else it blocks, with `n` = N_WAIT as after T018 |
| A frame, or FPCR in EX (an exception enabled, FMOVEM), was written in the last 5 clocks (`fc`, `fcs`) | RR | it waits |
| An FP register it reads was written by one of the last 4 uops (`fv`, `fd`) | RR | it waits, a dependent operation is 5 clocks behind |
| Arithmetic with an integer, and one of the last 2 uops wrote its other operand, not as a move from an integer or a single (`fw`, `fp.u`; T085) | RR | it waits: EX has to know whether the operand is denormal |
| An operation for the state machine is on its way (`fl`: FDIV, FSQRT, FSGLMUL, FSGLDIV), or the FPU has not taken one into its pipeline (`fp_jam`) | RR | no FPU uop leaves RR until 5 clocks before the state machine is done (`soon`): so long is the way to EX |
| The FPU gave one to its state machine that was not marked so (a signalling NaN, a large exponent), and the next one came too early (`fp_odd`, until the pipeline takes one) | RR | an operation that writes a register is treated as one for the state machine: waiting costs less than a replay each |
| Its operand is denormal or unnormal (memory operand, or `ns` of the register), so it traps | EX | **replay**: killed in WB, issued again, and then it blocks (`frej`, `frq`) |
| The state machine is not done (`jam`: it came while the uop was on its way, or the result overflowed and takes longer) | EX | replay |

The operand itself is known late in EX, behind the forwarding multiplexer, so its test (`rej_d`) is not in `again`, the signal that keeps the group from everything it would do (T046). It
goes to what must know in this clock: `kill`, `att`, `redir`, `v` and `upd_v` of the commit stage, `frej`, and the valid bit of the units' FPU uop. The rest takes the uop as if it left EX; without
that valid bit nothing comes of it. Such a uop has no store and no trap of its own: whoever gives it one must look here. A branch it may have (FBcc, T081): `redir` and `v` know of `rej_d`.

A replay costs 10 clocks and is the only way back; once an operation has left EX it is never taken back and never traps (simulation stops if it does).
What a kill leaves in `fl` and `fc` ages out: it can cost clocks, not order. Operations wait for the FPU's request registers in a queue of four; two is the most there can be.

**Arithmetic with an integer** (T068). An integer has to be normalised before it can be added or multiplied, or the other operand would lose bits. FADD.L <ea>,FPn and its like (.W, .B, Dn, FCMP,
FTST) go through the pipeline twice: as a move that writes nothing (`nm`), then, 5 clocks later, as an operation that gets its operand by the forwarding from P6 to P1. The other operand is
needed only then. So 6 clocks from one to the next, also when all add to the same register, and 10 to an instruction that reads the result. RR holds back the FPU's next uop for the 5 clocks (`fl`
from bit 2) and enters the register in `fv` behind them (`fn`); the request that waits for its second pass does not count as `jam` (`nmw`).
EX must know in the first pass already whether the other operand traps. The pipeline takes only ordinary operands, and what comes of these is never denormal; the state machine can make a denormal, and `jam` tells
of it 3 clocks behind the operation. So RR keeps an integer operation 3 clocks behind what writes its other operand (`fw`; that costs 2 clocks if nothing stands between them), but for a move from an integer or a single, which cannot
be denormal. And `nmw` holds only while the other operand is ordinary or itself in the pipeline (`d_fly`): one at rest that is not ordinary goes to the state machine. Until T085 both were missing: the trap was lost, and the FPU never
finished the operation, so the next instruction that waits for it waited for ever (`t_fpu_lateden`). When the other operand is not ordinary, or an exception is
enabled, the state machine does it as before. FDIV and FSGLMUL with an integer still go there.

**Stores beside the pipeline** (T068). FMOVE.S, .D and .X of a register to memory need no unit when the register is ordinary (`okv`: zero, an exponent in single's range, infinity, a quiet NaN), no exception is
enabled and no frame is waiting: nothing can come of them but INEX2. Then the CHK leaves EX at once, and what follows is a store of a constant, as with an AMMX register (`wst`): DC2 reads a
third copy of FP0 to FP7 (`rf_st`), rounds a single, and writes the long word into the constant of the uop, one a clock.
- *The way* is chosen in RR for the CHK (`way_n`), goes with it as bit 0 of its constant, and the uops behind it take the same (`f_way`). EX rejects a CHK whose register is not ordinary
  (`st_ok`) and one that comes while an operation waits (`jam`); the replay (`frq`) and stores beside unusual operands (`fp_odd`) take the old way, where only the CHK leaves early.
- *The status* (FPSR exception byte, INEX2, FPIAR) goes through the FPU's pipeline in the order of the program, as FSMOVE or FDMOVE with the operation class 001: it writes no register and no
  condition codes. The rounding in DC2 and the one in the pipeline are two circuits; `t_fpstore` compares them.
  It is written with the store's END, as an integer's is (below): `st_n` counts the ENDs that were there before their status, which P6 writes at once then; a status that comes first waits in `i_st`.
- *The register* has to be in the register file, not only ready: a store leaves RR 12 clocks or more behind what writes it. `fv` knows the first 6 of them, from then on the FPU says it
  (`fp_bsy`: written by what is in P1 to P4, or by one that waits). FMOVEM's writes are there 3 clocks after the last MVW, and its END takes longer.
- *A bus error or an interrupt* finds the store as it finds any other: the CHK's status is sent again when the instruction is, and is the same.
- FMOVEM of a static list to memory takes the same uops: iuop walks the list (`ml`). Packed formats, singles and doubles in Dn, dynamic lists and stores with an exception enabled block as before.

**Stores of an integer** (T080). FMOVE.B, .W and .L of a register, to memory or Dn, go through the pipeline as the class they are (011), without a destination operand:
- P1 takes 16435 minus the exponent as the shift count, P2's alignment shifter so puts the place of 1 at bit 3 of `p3_sv`. P3 rounds and, for a negative number, negates with one adder (`p4_i`, 33 bits: the inverted number needs a
  one when it is *not* rounded up). P4 sees whether that fits the format, takes the largest number if not, and writes the low bits of `dout`'s first long word. No condition codes. An exponent that is far too large says so by the borrow of the shift count (`p2_big`).
- The CHK takes the way of T068's (`way_n`) and leaves EX as an operation that reads the register: 5 clocks behind what writes it, by forwarding. The uops behind it wait in RR until `dout` has the number (`fl`, then `fp_jam`,
  a clock longer for class 011) and are a store of a constant then; into Dn a MOVE of the format's size, so the upper bits stay.
- *The status* (INEX2, or OPERR and AIOP) waits in the FPU (`i_st`) until the instruction's END is in EX (`st_end`), which writes FPIAR too: if the store takes an access error, the instruction has not begun, and the handler
  must find both as they were. A status whose store has failed goes with the next request that the state machine or the pipeline takes. With an exception enabled, or an unusual operand, FPSR is written before the store.
- Only a register that may hold a denormal is rejected in EX (`ns`). Infinity is a number that is far too large. Of a quiet NaN the upper bits are the result: P1 gives the shift count that puts them there
  (`p2_in`), nothing rounds, negates or limits it. A signalling NaN and the other unusual operands go to the state machine, which holds `jam` until it is done; for a number it uses the same pipeline (`X_INT`).
- Behind its CHK an integer's store may still turn to the unit (C04): beside an unusual operand (`fp_odd`) a store of another format behind it takes the old way, and its CHK has written `f_way` when the integer's access is issued again (a line that
  is not in the cache). The unit then converts the same register once more; the status replaces the one that waits in `i_st`, and END writes it once. Other formats keep the way of their CHK (what turns it for them comes with a kill). `ap68080_units.sv` checks both.
- 12 clocks from one to the next with the loop's DBRA, 5 more behind the operation that makes the number.

**FPCR and FPSR beside the pipeline** (T080). FMOVE.L of FPCR or FPSR alone is one uop, a CRW or a CRR without a CHK (bit 3 of its constant), for every address mode but An; FPIAR and FMOVEM of several
keep the routine `FPU_CR`. With no exception enabled or pending it does not block:
- *A write* goes through the request registers and the queue as an operation does, with the operation class 100, and is done in D: behind what the operation in front of it takes from FPCR there, before the one
  behind it. The precision and the rounding of a memory operand are taken in D, so is the mode, which then goes with the operation to P5 (`p2_rm` to `p4_rm`; FINT rounds in P3, a difference of zero takes its sign
  in P4). So operations around it wait for nothing.
- A value that enables an exception is seen in EX (`rej_d`): the uop is issued again and does it there, and what follows waits for `fp_slow` (`fcs`).
- *A read* is a store of a constant like that of an FP register: DC2 reads FPCR or FPSR (`st_rd`, long word 3, which no format has). It leaves RR 7 clocks or more behind a write (`fc`, then `fp_jam`), and so does a
  store of a single, which DC2 rounds.
- *FPSR*, read or written, waits in RR until nothing is under way that writes it: 6 clocks from the last FPU uop (`fs`), then the FPU says it (`fp_stsy`).
- While an exception is enabled or pending they block, and then take the pending exception as a CHK does, before they have done anything.
- A read that does not visit the FPU does not mark it as used, which FSAVE's NULL frame shows. So as long as it is not (`fpu_used`), `fp_slow` is on.

**FBcc as a branch** (T081). FBcc is one uop, a COND with bit 3 of its constant set, that waits in RR and leaves EX as a Bcc does: predicted, resolved in EX in slot 0, its condition from the FPU (`fbc_tk`) in place of the
CCR's. Three places have the condition codes; `bsr` in RR knows which one, from the last uop that sets them, and sends it with the branch (constant, bits 1-0, `CC_*`):
- *An answer of its own* (`cc_e`): behind FCMP or FTST of registers that are in the register file (what a store asks for, `fp_bsy` and `fv`). The compare reads them in DC2 (FPn) and DC3 (FPm) by the stores' copy of the
  registers, `rf_st`: no store of a register can come right behind a compare, for a CHK is in front of it. One comparison of {exponent, mantissa} as an integer, while the compare is in EX; the branch may be in the next clock. So a pair takes 2
  clocks, and 3 with the wait for a pair's other half. FPSR is written in P6 as before.
- *P2* (`cc_p`, `p2_s` and `p2_z`, then a copy): behind any other FCMP or FTST. The branch is 5 clocks behind it, 10 with an integer operand (`bct`).
- *FPSR*: behind everything else, and after every kill, so an answer of a compare that was thrown away is never looked at. The branch waits until the condition codes will be there when it is in EX (`fs`, then `fp_ccb`).

The branch is issued again if its answer is not there (`bc_no`: an operand that is not ordinary has none, or the compare did not get straight through the pipeline); then it looks at FPSR. A signalling predicate with a NaN is issued again
too (`rej_d`) and blocks in EX as before T081, where it sets BSUN and AIOP or traps; so does every FBcc while an exception is enabled or pending, and it takes the pending one. FScc, FDBcc and FTRAPcc are unchanged.
Two simulation checks: what P2 said is what P6 writes, and no store reads the registers right behind a compare.

FNOP is one uop, the CHK of an FBcc that is never taken (T068): it waits for the pipeline as every condition does. If the branch cache says "taken" for it, it goes the way of FBF.

*Everything else blocks in EX as after T018*, and waits there first until the queue and the state machine are empty (`fbusy`) and, if it reads what the pipeline writes, that too (`f_pbusy`):
stores that do not take the way above, FScc, FDBcc and FTRAPcc, FMOVEM (also of control registers), FPIAR, FSAVE, FRESTORE, packed operands, FMOVECR, operations for the FPSP, and all operations
while an exception is enabled. So exceptions, frames and trace are those of T018. The CHK in front of a store or a condition does not wait. There GET, LIST, MVR and END have a fixed length of 3 clocks, CRR 4.

State that passes from uop to uop of one instruction without a register number (`opw_q`, `ext_q`, `eaa`, `get_q`, `sx_v` ...) belongs to these blocking instructions only.

| Clocks (`t_overlap`, without DBRA) | T018 | T029 (divide: T067) | T068 |
|---|---:|---:|---:|
| FADD.X, FMOVE.X, FMUL.X, FMOVE.D (An),FPn | 9 to 10 | 1; for a dependent one 5 | |
| FADD.L (An),FPn; a dependent one | | 19 | 6; 10 |
| FDIV.X; FSQRT.X | 72; 71 | 1; for the next FPU instruction 21; 24 | |
| FMOVE.S FPn,(An); FMOVE.D | 28; 36 | 17; 21 | 3; 4 |
| FCMP or FTST, and FBcc | 23 | 14 | T081: 2; 5 behind what makes the operand, 10 with an integer |
| FADD.X, FCMP.X of its result, FBcc; FADD.X and FBcc | | | T081: 11; 11, with DBRA |
| FMOVE.L FPSR,Dn; Dn,FPCR | 42; 39 | 18; 16 | T080: 1; 1 |
| FADD.X and FMOVE.L FPSR,Dn; Dn,FPCR and FPCR,Dn | | 26; 33 | T080: 15; 7 |
| FMOVE.L FPn,Dn; FMOVE.W FPn,(An) | | 26 | T080: 11 |
| FMOVEM.X of two registers, out and in | 100 | 53 | 45 |

Whetstone: 836,991 clocks a loop before, 557,408 now. Of these 33 % are clocks in which a store holds the CPU: about half of them its own 17 or 21, the rest the wait for its operand, often a
quotient; control registers 7 %, FMOVEM 7 %. With T067's divide 470,484 clocks a loop, 522,166 just before; with T068's stores 381,760.
With two pipes 374,146; 335,561 with T080's FPCR and FPSR, 325,091 with its integer stores.
With two pipes the FPU stays in slot 0: `fv`, `fl` and `fc` count clocks, not uops.

## 10. AMMX unit

Operands come from the low and wide files or from memory (64-bit load: two cache reads when the 8 bytes cross a
line, else one read of the 64-bit lane). One AMMX uop per clock, alone in slot 0; which one waits for which: section 3. The multiply forms
(PMULL, PMULH, PMUL88, PMULA) and a load are two uops. `ISA.md` section 3.2 is the list; nothing outside it is decoded.

- **Logic** is one LUT per bit: a truth table of <vea>, b and a third value. It makes PAND, POR, PEOR, PANDN, LOAD, BSEL (d), the second
  result of a pair, and MINTERM, whose table is the fourth register (TR2 reads c and the table, TR1 a and b).
- **PMULA** uses PMUL's four multipliers, 25 x 18 bits: alpha times B and G in one, times R in the other. The sum with saturation is in BS2.
- **BFLYB** takes the adder for d and BFLYW's subtracters, the borrow cut between the bytes, for d2.
- **LSLQ, LSRQ**: one shifter to the right in four steps, the bits turned round before and behind it for the left.

**With the 128-bit form** (`AMMX128=1`, `ap68080_ammxv.sv`; the 64-bit one works in the upper half of the same 128 bits):

- **Adder**: eight words, each cut between its bytes or not. A difference is b - a = ~(a + ~b), so a goes straight into the carry chain and one
  LUT per bit is enough; where PMULA and VMULA add, the products take b's place. Shifts by one bit and the average take the neighbour's sum bit.
- **Byte network**: each of the upper 8 bytes of a result is one of 16, for VPERM, TRANS, VMERGE, SPLAT and STORE's upper half. The lower 8
  have a smaller choice, for VMERGE and SPLAT only.
- **Second results** (BFLY, UNPACK, VMERGE: register d + 1) are made in the next clock from a and b, which then keep their values.
- **Eight multipliers**, 25 x 18 bits, one per word.
- The file is 64 x 64 bits for the upper half (0-31 the wide file, 32-63 V0-V31) and 32 x 64 for the lower one, three copies: 396 LUTs.
**Clocks** of both forms with `LSW=16` (steps measured in the whole core, data in the cache, 1,600 times each; the waits measured for add, multiply, VMERGE and LOAD, for the others they follow from section 3; the 64-bit form costs the same as the 128-bit one
wherever both have the instruction; an operand in memory costs nothing extra):

| Instruction | Steps = clocks | Next AMMX step that uses the result | A store of the result |
|---|---:|---:|---:|
| Any operation with one result, not in a row below: add, subtract, average, compare, minimum, logic, VLSR1, C2P, SPLAT (from Dn, En, V or memory), LSLQ, LSRQ | 1 | 1 clock wait | 1 clock wait |
| PACK to a register | 1 | 1 | 1 |
| PACK to memory | 2 | - | - |
| LOAD, STORE, STOREMask; VLOADM and VSTOREM: for each register | 1 | 1 | 1 (of a loaded register) |
| Multiply: VMULA, VMULHW and the 64-bit PMULL, PMULH, PMUL88, PMULA | 2 | 1 | 1 |
| BSEL, VPERM | 2 | 1 | 1 |
| Two results: VMERGE, UNPACK, BFLY | 2 | first 0, second 1 | 1 |
| TRANSHI, TRANSLO | 3 | 1 | 1 |
| TEX, REX (integer microcode, no step of the unit; 2 to 5 more with one or two of D8-D31) | 13 | - | - |
| With a full `#imm` of 8 or 16 bytes | 10 | 1 | 1 |

The `#imm` rows are the fetch's: an instruction of more than five words takes its slow way, with the length worked out first. A constant belongs in a register.
Without `PAIR_V` nothing goes beside an AMMX step: an integer instruction in between costs a clock, two that pair with each other cost one clock together. With it, one without an operand in memory goes
beside the AMMX step in front of it and costs nothing (section 4).

What a program should avoid:
- **An `#imm` of 8 or 16 bytes in a loop**: 10 clocks each time. Load it into a register in front of the loop, or from memory (1 clock).
- **Five or more 16-byte stores in a row with a load right behind them**: 1 to 3 clocks. A store of 16 bytes needs both ports of the data cache, so it leaves the store buffer (4 entries) only in a clock without a
  load, and the load waits in RR until the buffer has room (`ap68080_agen.sv`; without that wait the buffer was full and it cost 9 to 11 clocks). Two or three instructions without an operand in memory between them take the place of the wait.
  The wait does not see every case: in 960 loops of such stores, loads and integer instructions (`PAIR_V=1`) the buffer still gets full in some. Beside the pairing rule that was there before (the fifth
  store in a row went alone), 294 of them take fewer clocks, 32 take more, at most 9 a turn, and all together 1.5 % fewer.

- **A B register as base** goes through section 8's wrapper: `PRE_X` loads it into T4, the record's `ba` puts T4 in the place of the address register,
  `POST_X` writes it back after (Bn)+ and -(Bn).
- **LOADI, STOREI**: the number of the register goes to the units (`LATCH`) and comes back to D3 as `ix`. The microcode waits for it (`JC_IX_WAIT`); `issue`
  writes it into the record as if the instruction had named the register. So every wait and every forwarding path sees the real one.
- **Register files**: three copies in distributed RAM (`ap68080_lutram`). Of the AP68040's description two became block RAM.
