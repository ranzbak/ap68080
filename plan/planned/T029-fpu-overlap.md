# T029 The FPU beside other instructions

## Goal

Integer, AMMX and load/store instructions run on while an FPU operation is under way, and FPU instructions follow each other at the rate of the pipelined unit. Exceptions stay as they are after T018.

## Needs

T018, T028

## Reads

- `doc/ARCHITECTURE.md` section 9 ("What overlapping the FPU needs") and section 3 ("Late results")
- `plan/*/T018-fpu-attach.md` and `plan/*/T028-overlapped-units.md`: Result

## Files to create or change

- `rtl/ap68080_issue.sv` (fixed `n` for the uops that need no wait), `rtl/ap68080_agen.sv` (busy bits of FP registers and FPSR, FPCR, FPIAR), `rtl/ap68080_units.sv`, `rtl/ap68040_fpif.sv`
- `study/model/skeleton.py`: the measured clocks

## Tests to write first

- `t_fpmove_clk` is red already; `t_overlap` loop 8 gets its limit (4 clocks, not 13)
- `t_fpu_dep.s`: every pair of producer and reader of an FP register, FPSR (FBcc, FScc), FPCR and FPIAR with 0 to 8 instructions in between; random operands, against the model in lock step
- Planted faults: a busy bit set too late, cleared too early, not cleared by a kill

## Acceptance

Step 1, the cheap part (GET, MVR, CRR, LIST and EAL with a fixed `n`), is a commit of its own; step 2 the overlap.
```
tb/run_tests.sh +cap=3 <sets fpu, sup, int_direct> t_overlap t_fpu_late t_fpu_dep t_fpmove_clk   # t_fpmove_clk needs T020 for its clock register: merge it when it is in main
tb/run_lock.sh t_irq_fpu +irq=rand +seeds=24            # and t_fpu_dep, t_fpexc, fpu set
FPU corpus as in T018                                   # 905/905 and 48/48, 0 mismatches
```
The model's Whetstone (`study/model/skeleton.py`) at least 1.9 with the measured clocks. Gate as T018's: at most 0.2 ns below it.

## If the gate fails

Keep step 1. Registers in front of the FPU cost a clock of latency, not the overlap: take that before a slower clock.

## Plan

Step 1, own commit. Uops of the FPU's microcode that have nothing to wait for get a fixed `n`: GET, LIST, MVR and the END of FMOVEM and FMOVE(M) of control registers 3, CRR 4,
EAL, CRW and MVW 0; a control register that is not in the list gets no unit. The CHK of these instructions waits for the pipeline instead of their uops. Test: `t_overlap` loops 11 to 13.

Step 2, the overlap, in this order, each part with its tests:

1. *Arithmetic* (FPm or S, D, X, integer operand to FPn). The fused CHK gets `n` = 0 when RR can tell that no trap can come: no exception enabled or pending, no released operation. It commits
   and goes into a FIFO in `ap68040_fpif.sv` in front of the FPU's request registers. RR holds a reader or writer of FPn until the FPU's forwarding reaches it (5 clocks), and every FPU uop
   behind an operation of the state machine (FDIV, FSQRT, FSGLMUL, integer operands) until it is done; so the FIFO never holds more than what was between RR and EX.
2. *What only EX can know*: an operand that is denormal or unnormal traps. If the memory operand is one, or a source register is one or not decided yet, the group is killed and issued again,
   and then it blocks as before (`frej`).
3. *Everything else* blocks in EX as after T018, and waits there until the FIFO and the FPU are empty.
4. FBcc without a wait in EX, the stores of S, D and X, FMOVEM: as far as the model says that they are needed for its 1.9.

Without the stores' overlap the model gives 1.93 to 2.0, without that of FBcc 1.89 to 1.95 (scratch model with a wait per FP register; it goes into `skeleton.py`).

## Progress

(dated lines, only added to)

2026-12-25: step 1. Clocks with their DBRA: FMOVE.L FPSR,Dn 44 to 20, FMOVE.L Dn,FPCR 41 to 18, FMOVEM of two registers out and in 102 to 55. The fpu set, `t_overlap` and `t_movem_irq` pass in lock step,
`t_fpu` with `X080=0` `FINT_HW=0` too. Planted: CRR with `n` = 3 stops on the check in `ap68080_units.sv` (`t_fpiar_cc`); no wait in the CHK of FMOVEM is not found: behind a CHK of 9 clocks the
pipeline is always empty. It counts from step 2 on.

2026-12-25: step 2, points 1 to 3 of the plan. The simulations stop when an operation that has left EX traps, leaves in the "slow" state, or overfills the queue.
`t_fpu_dep` found one real fault: FMOVE FP0,FP1 and FCMP FP0,FP1 behind each other were not held, for the hold looked at whether the *reader* writes a register. Its first version (one kind of
instruction in between, no chains) had not seen it. A program with 4,000 macro tests took vasm 100 s, so the code is written at run time. It takes 6.6 million clocks, with `+irq=rand`
15 to 20: `tb/run_lock.sh` now lets `+timeout=` on its command line win.

2026-12-25: END with `n` = 0 behind control registers and FMOVEM loads, tried and taken out: 3 clocks for FPSR and FMOVEM, nothing for FPCR (the next operation must see the new enables in RR),
and wrong behind a store that stays in EX, because a load would compare itself with it too early.

2026-12-25: point 4. With the clocks measured the model gives 1.71, not 1.9. Stores in 2 clocks would make it 1.82, a divide in 38 instead of 71 clocks 1.88: the plan's 1.93 had counted a divide
as 38. Neither alone reaches 1.9 and the stores need a second way through the pipeline, so they are ideas I214 and I210, not part of this task. On the core itself `whet_2` goes from
0.99 to 1.49 times today's core (ARCHITECTURE.md 9 and BUDGET.md have the shares).

2026-12-25: `tb_useq` failed since step 1 (CRR of a register that is not in the list has no register write in the new core); the bench now knows it.

2026-12-25: the acceptance run found a second fault: `t_exc_places` (set `sup`) with FDIV in front of a TRAP. `rej` was looked at also in clocks without a uop in EX; the data cache then noted a replay,
and the exception that the front end had handed over was taken for one: its frame got the SR of the second try. Fixed in `ap68080_backend.sv`. `t_overlap`'s loops with stores missed their limit on the
slowest memory port, because the port cannot take the stores; they now have additions beside them.

## Result

FPU operations that cannot trap run beside everything else, one a clock; stores, conditions, control registers, FMOVEM, frames, and all operations while an exception is enabled wait in EX as after T018.
**Two points of the acceptance are not met:** the model's Whetstone is 1.71, not 1.9 (divides and stores, see Progress), and `t_fpmove_clk` cannot run before T020 and will then miss the limits of
FMOVE.S and FMOVE.D to memory (17 and 21 clocks, limits 8 and 9) and of FMOVEM (53, limit 36). Ideas I214 and I210. Timing is not measured: `syn/gate_t029.sh` waits for the VM.

Verilator, one pipe. The runs marked * are on the tree before T030 came in with main, the others behind it.

| Command | Result |
|---|---|
@@ROWS@@

| Clocks a loop | T018 | T029 |
|---|---:|---:|
| Whetstone | 836,991 (13.55 MWIPS) | 557,408 (20.35 MWIPS) |
| Dhrystone | 58.27 DMIPS | 58.27 DMIPS |

The table of clocks per instruction is in ARCHITECTURE.md section 9.

**Planted faults,** each in a copy, `t_fpu_dep` in lock step and `t_overlap` (loop 15):

| Fault | Found |
|---|---|
| The wait for an FP register missing; set one clock too late; its first clock not looked at | `t_fpu_dep`, `t_overlap` |
| The same wait ends one clock early | `t_overlap` only: the FPU itself still waits, it costs a clock |
| `fp_jam` without the state machine; `rej` without `fp_jam`; a register's or a memory operand's denormal not seen (3 faults); the second try does not block; the rejected group commits as cancelled | `t_fpu_dep` |
| Blocking uops do not wait for the queue, or for the state machine; a queued request marked as an ordinary one | `t_fpu_dep` |
| No wait behind a write of FPCR; `slow` without the released operation | the simulation's own checks (`t_fpu_dep`, `t_fpu_resume`) |
| `go` in spite of a kill; `go` in spite of `rej` | `t_fpu_dep` |
| Not cleared by a kill: `fv`, `fl`, `frq` (3 faults) | not found, and no fault: what is left ages out or makes one group block, 0 to 5,500 clocks in 6.6 million |
| `fl` missing; `jam` without the queue; no `f_pbusy` wait in the CHK of FMOVEM; `slow` without `pend`; `fr_ns` not pessimistic behind the state machine | not found: another condition covers each (the replay by `fp_jam`; `hv`; the CHK takes longer than the pipeline; a pending exception is an enabled one; `fp_jam` ends later) |

**Defects in earlier work:**
- T018: FSAVE gives NULL after FMOVEM to memory (or FMOVE from a control register) as the first FPU instruction after a reset or a NULL frame; the model gives IDLE. Seen by a second interrupt inside
  a handler. Left as it is ("frames exactly as after T018"); `t_fpu_dep` keeps out of it. The model is right by WinUAE (`fpuop_arithmetic` sets the state for every
  such instruction): `fpu_used` in `ap68080_fpu.sv` has to be set by these two as well.
- T030: `tb_backend` failed on main (30 errors with one pipe, 54 with two): its DBcc had no size, which now means DBcc.L. Fixed here in the bench.
- T018's model row: `skeleton.py` takes a divide as free. Whetstone on the core was 0.99 times today's core, not 1.48; now 1.49 (model 1.71).

**Paths made longer:** EX operands a and b, load data, latch to the test for a denormal, `rej`, and from there `kill`, `go` of the units, `cw` in the data cache (6 LUT levels in a model of the cone, yosys);
`fp_jam`, `fl`, `fc` and four compares of FP register numbers to `rr_hold`; `pipe_issue` to `taken`, the enable of the FPU's request registers and the select of `f_aok` and `f_bok`; the instruction's words to
`u.fp` in `issue`.

**Not covered:** two pipes (no units there); a bus error on the operand of an operation (T023: it must hold back `go`, as `rej` does, or the operation runs twice); `t_fpu_dep` checks FP results in lock step only.
