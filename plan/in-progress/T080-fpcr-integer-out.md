# T080 FMOVE to and from FPCR and FPSR, and FMOVE.L/.W/.B FPn,<ea>, without holding the CPU

## Goal

FMOVE.L <ea>,FPCR and back in 1 to 3 clocks instead of 17 and 19; FMOVE.B, .W, .L FPn to Dn or memory in a few clocks instead of 26. A C compiler sets the rounding mode around each conversion to an integer, so real programs gain.

## Needs

T068

## Reads

- `plan/ideas/I227-fpcr-and-integer-stores.md`; `plan/done/T066-one-step-exg.md` part B (what each costs in the benchmarks); `plan/done/T068-fpu-moves.md` (the short way of FMOVE.S and .D to memory)
- `doc/ARCHITECTURE.md` section 9: "Beside other instructions", "Stores beside the pipeline", FINT and FINTRZ

## Files to create or change

- `rtl/ap68080_fpif.sv`, `rtl/ap68080_iuop.sv`, the FPU, `tools/ucode.py` if the routines change
- T079 runs beside this task and has: the operand classes of the pipeline (NaN, infinity) and `fp_odd`. Leave those alone.

## Tests to write first

- `t_fpstore` for the integer formats: every rounding mode, the largest and smallest number that fits, one more, NaN, infinity, a denormal; to Dn (upper bits of .B and .W unchanged) and to memory at every place of a line; INEX2, OPERR, AINEX in FPSR
- FPCR changed between two operations that are still under way: each has the rounding mode and precision of its own place in the program; an exception switched on or off there
- FPSR read behind operations that are still under way; an interrupt and a bus error on the store
- clocks in `t_overlap`

## Acceptance

```
tb/run_bench.sh                              # Whetstone at least 10 % fewer clocks (374,146 with two pipes)
tb/run_tests.sh ; tb/run_rand.sh 1 300       # ALL PASSED, RAND PASS, with two pipes and with one
tb/run_unit.sh fpu53 +seeds=20 +n=100000     # PASS
```
FPU corpus 300:24 as before: 0 mismatches. Dhrystone, xSysInfo, Savage, FMatrix: not one clock slower; CplxTest and TranTest: report them.
Size: at most 250 LUTs more for the core. Gate on the VM by the main session: WNS at least +0.2 ns with two pipes.

## If the gate fails

The parts are independent: FPCR and FPSR first, FMOVE to an integer second. FMOVEM is not part of this task.

## Plan

### 1. FPCR and FPSR (own commit)

- *Uops.* One per move, no CHK in front: `FPU_K_CR`, four routines of one uop (CRW or CRR, FPCR or FPSR; constant 12 or 13: bits 1-0 the slot as before, bits 3-2 = 3 "alone"). D1 takes them for FMOVE.L of FPCR
  or FPSR alone, with every address that the CHK would accept, but An. FPIAR and FMOVEM of several stay where they are.
- *Write, FPCR.* The uop leaves EX as an operation does and goes through the FPU's request registers and queue as operation class 100, so it changes FPCR in D between the operation before and the one behind it. The
  precision and the rounding of a memory operand are used in D, the sign of a zero in P1; for FINT (P3), a difference of zero (P4) and the rounding (P5) the mode goes with the operation (`p2_rm` to `p4_rm`).
  A value with an exception enabled is seen in EX (`rej_d`): issued again, the old way. With one enabled or pending every uop waits in EX as before; the lone uop then does the CHK's part (the pending exception).
- *Read.* A store of a constant as T068's: DC2 reads the register, no unit. It waits in RR until a write in front of it is done (`fc`, 6 clocks, then `fp_jam`).
- *FPSR.* Either way it waits in RR until nothing that sets FPSR is under way (6 clocks from the last FPU uop, then a flag of the FPU).
- *Frames.* A fast read does not visit the FPU, so nothing would mark it as used (FSAVE's NULL frame): until it is, `slow` is on.
- FMOVE.S to memory rounds in DC2 with FPCR as it is: its CHK waits for a write in front as a read does.

### 2. FMOVE.B, .W, .L FPn,<ea> (own commit)

- The store goes through the pipeline as the class it is (011): P1 makes the shift count (16435 - exponent), P2's alignment shifter puts the units place at a fixed bit, a new adder in P3 rounds and negates in one step, P4 checks
  the range, chooses the largest number if it does not fit, and writes `dout`; P6 sets FPSR in the order of the program (OPERR and AIOP, or INEX2 and AINEX). The state machine's integer stores take the same way instead of
  their own two states and adders, which pays for most of it.
- The CHK leaves EX as an operation that reads FPn (it needs no register file, only the forwarding: 5 clocks behind what writes it). DISP waits in RR (`fl`, then `jam_rr` one clock longer) until `dout` has the number and is a constant then.
  A register that may be denormal: rejected in EX, the old way (it traps). NaN, infinity, a large exponent: the state machine takes it out of the request registers, and `jam` holds DISP until it is done.
- About 11 clocks. Not taken: rounding beside the pipeline out of T068's copy of the registers (4 clocks less, but a second shifter and rounder of about 150 LUTs, 12 clocks behind what writes the register).

### Tests

`fpu53`: FPCR as a request between operations under way, integer stores behind each other, against the old FPU. `t_fpcr`: the mode of each of five operations in a row, FPSR behind operations, exceptions switched on and off between them, NULL
frame. `t_fpint`: a table made by `tb/tools/gen_fpint.py` with its own arithmetic. `t_berr_sweep`: bus errors. Interrupts: `t_irq_fuzz`-like loop in `t_fpint`, lock step. Clocks in `t_overlap`.

## Progress

(dated lines, only added to)

- 28 December 2026: plan, and the clocks before. Two pipes / one: Whetstone 374,146 / 381,295; Dhrystone 704.6 / 905.5; xSysInfo 540.4 / 616.3; SysInfo's SPEED 538.5 / 879.5, its MFLOPS loop 277.1 / 278.1;
  Savage 1406.9 / 1415.9; FMath 989.0 / 990.0; FMatrix 395,568 / 427,916; CplxTest 9,957 / 11,038; TranTest 9,615 / 9,693.
- 28 December 2026: part 1, FPCR and FPSR. Whetstone 335,561 clocks a loop with two pipes, 10.3 % fewer. Loops of `t_overlap` with the DBRA: FPSR to Dn 20 to 2, behind FADD 28 to 17, Dn to FPCR 18 to 2,
  two writes with an FADD behind each 50 to 5, written and read 35 to 9, to memory and from there 53 to 8. `t_fpcr`: 16 planted faults, 15 found; the 16th (a write is not issued again when `jam` is on)
  costs a queue entry more and gives no wrong result. Found on the way: an immediate operand went into FPCR as its address when the write blocks; FTAN's first result would have been rounded in the mode of the program, not
  the user's (`p1_uf`).
- 28 December 2026: part 2, FMOVE.B, .W, .L FPn,<ea>. Whetstone 325,091 with two pipes, 13.1 % fewer than before the task. `t_overlap`: 12 clocks with the DBRA (27 before), 17 behind the FADD that makes the number (33), 14 (59) with
  FPCR written in front and behind, as C has it. 18 planted faults: 14 found by `t_fpint`, one by `t_fmoverz`, 2 by `fpu53` (condition codes, the mode of a later operation), and one is a matter of clocks (`s_v`). Found on the way: after an FRESTORE that
  resumes, the state machine took the operation for a store, if the last command was one (`p1_io`, `go_res`); `fpu53` has that now.
- 28 December 2026: main merged, with T079. A register now is ready with infinity or a quiet NaN, so these reach the integer's way: infinity is too large like any other number, a NaN gets a shift count and mode of its own.
  4 more planted faults there, each found.
- 28 December 2026: random seed 294 (two pipes) failed: FMOVE.W to an address that takes an access error had set INEX2 and FPIAR before the handler ran. The status of an integer's store now waits for the END of its
  instruction (`i_st`, `st_end`), and so does FPIAR. No clock more. `t_berr_two` 306 to 308 test it; the RTL as it was and FPIAR alone too early are both found. The stores of T068 (.S, .D, .X) have the same fault in main;
  not touched here.

## Result

(test command, result, commit hash)
