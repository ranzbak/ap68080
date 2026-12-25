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
- 2026-12-25: T030 and T020 merged. A forbidden access (`ex_flt`) wins over a replay in `ap68080_commit.sv`, and `go` stays off for it; `t_fpu_wp` tests that.

## Result

FPU operations that cannot trap run beside everything else, one a clock; stores, conditions, control registers, FMOVEM, frames, and all operations while an exception is enabled wait in EX as after T018.
**Two points of the acceptance are not met:** the model's Whetstone is 1.71, not 1.9 (divides and stores, see Progress), and `t_fpmove_clk` fails (below; ideas I214, I210).
Timing is not measured: `syn/gate_t029.sh` waits for the VM.

Verilator, one pipe, on the tree with T018, T030 and T020 merged (acb7c24), on the VM. What ran again after T032 came in: below the table.

| Command | Result |
|---|---|
| `tb/run_tests.sh +cap=3`, sets `fpu`, `sup`, `int_direct`, and `t_overlap` | all PASS, 4 port modes |
| `tb/run_tests.sh t_fpmove_clk` | **FAIL**, 1090 first; the table below |
| `tb/run_lock.sh`, `+wait=0` and `+wait=rand`: every program of `fpu`, `t_overlap`, `t_ttmode`, `t_region`, `t_accst`, `t_movem_irq`, `t_exceptions` | LOCK PASS, but `t_fpu`: it is written for a 68040; with `X080=0 FINT_HW=0` LOCK PASS, 10,016 instructions |
| `tb/run_lock.sh +irq=rand +wait=rand +seeds=24`: `t_irq_fpu`, `t_fpexc`, `t_irq_fuzz` | LOCK PASS, 2,320,910, 6,672 and 440,398 instructions |
| the same with `t_fpu_dep` | 24 seeds LOCK PASS before T030 and T020 (44,141,336 instructions), 6 seeds LOCK PASS behind them (11,042,815) |
| `tb/run_tests.sh`, set `int_all`; set `fpu` with `+cb` and with `+amiga` | `int_all` ALL PASSED; `+cb` and `+amiga` failed in `t_fpu_dep` only, both the test's fault: it dropped its generated code with CINVA (now CPUSHA; passes, and in lock step with `+cb`), and with `+amiga` and the slowest port it needs 22.9 million clocks, the script allows 20 (passes with more) |
| FPU corpus as in T018 | 905 of 905 slices (223,620 rounds decided by the corpus, 81,892 by the model) and 48 of 48 (22,185, 3,901), 0 mismatches |
| `tb/run_unit.sh useq` (`X080` 1 and 0), `backend` (`PIPES` 1 and 2), `fpu53 +seeds=5` | PASS; fpu53 0 mismatches in 100,006 commands |
| `tb/lint.sh` | LINT PASS |

Again on the tree with T032 (f252bf9): `run_tests.sh` with `fpu`, `sup`, `int_direct`, `ammx`, `t_overlap`, and `fpu` with `+cb`: ALL PASSED. Lock step of `fpu`, `t_overlap`, `t_exc_places`, `t_exceptions` with
`+wait=rand`: PASS but `t_fpu`; `t_irq_fpu` and `t_irq_fuzz` with 24 seeds: PASS. `useq`, `backend`: PASS. Not again: corpus, `int_all`, `fpu53`.

Again on the tree with T021: `run_tests.sh` with `fpu`, `sup`, `int_direct`, `ammx`, `mem`, and `fpu` with `+cb`: ALL PASSED. Lock step of `fpu`, `mem`, `t_exc_places`, `t_exceptions` with `+wait=rand`: PASS but
`t_fpu`, and `t_reset` and `t_m16u`, which fail on main at the same commit (26 and 3877). `t_irq_fpu` (2,348,349 instructions) and `t_irq_fuzz` (440,620) with 24 seeds: PASS. `useq`, `backend`, lint: PASS.

`t_fpmove_clk`, clocks of each move (its loop with the limits taken out, in a copy):

| Row | T029 | Limit |
|---|---:|---:|
| 1087 FMOVE.D (An),FPn; 1088 FMOVE.S; 1089 FMOVE.L Dn,FPn | 2.5; 2.2; 2.2 | 7; 6; 9 |
| 1090 FADD.X #1.5,FP1 | **13.5** | 11 |
| 1091 FMOVE.D FPn,(An); 1092 FMOVE.S | **22.5; 18.5** | 9; 8 |
| 1093 FMOVEM of 2 registers out and in; 1094 of 6 | **54.5; 114.5** | 36; 62 |

1090 is not the FPU: an instruction of more than 5 words goes through D1 in steps (`sl` in `ap68080_fetch.sv`) and comes 13 clocks after the one in front; FMOVE.D #imm takes the same.

| Clocks a loop | T018 | T029 |
|---|---:|---:|
| Whetstone | 836,991 (13.55 MWIPS) | 557,408 (20.35 MWIPS) |
| Dhrystone | 58.27 DMIPS | 58.27 DMIPS |
| main with T021, and T029 merged with it: Whetstone | 801,749 (14.15 MWIPS) | 522,166 (21.72 MWIPS) |
| the same: Dhrystone | 68.35 DMIPS | 68.35 DMIPS |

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
| `go` in spite of a refused access | `t_fpu_wp` (new: FPU stores to a write-protected region, T020) |
| Not cleared by a kill: `fv`, `fl`, `frq` (3 faults) | not found, and no fault: what is left ages out or makes one group block, 0 to 5,500 clocks in 6.6 million |
| `fl` missing; `jam` without the queue; no `f_pbusy` wait in the CHK of FMOVEM; `slow` without `pend`; `fr_ns` not pessimistic behind the state machine | not found: another condition covers each (the replay by `fp_jam`; `hv`; the CHK takes longer than the pipeline; a pending exception is an enabled one; `fp_jam` ends later) |

**Defects in earlier work:**
- T018: FSAVE gives NULL after FMOVEM to memory (or FMOVE from a control register) as the first FPU instruction after a reset or a NULL frame; the model gives IDLE. Seen by a second interrupt inside
  a handler. Left as it is ("frames exactly as after T018"); `t_fpu_dep` keeps out of it. The model is right by WinUAE (`fpuop_arithmetic` sets the state for every
  such instruction): `fpu_used` in `ap68080_fpu.sv` has to be set by these two as well.
- T030: `tb_backend` failed on main (its DBcc had no size, which now means DBcc.L); T020 has fixed the bench on main in the same way.
- T018/T020: FMOVEM.X FP1-FP3,-(An) to a write-protected region: the core's frame has the lowest address of the operand as EA ($9FE8), the model the first long word it writes ($A008).
  The same on main without T029. Not decided which is right, nothing changed; `t_fpu_wp` leaves this form out. For T023.
- T018's model row: `skeleton.py` takes a divide as free. Whetstone on the core was 0.99 times today's core, not 1.48; now 1.49 (model 1.71).

**Paths made longer:** EX operands a and b, load data, latch to the test for a denormal, `rej`, and from there `kill`, `go` of the units, `cw` in the data cache (6 LUT levels in a model of the cone, yosys);
`fp_jam`, `fl`, `fc` and four compares of FP register numbers to `rr_hold`; `pipe_issue` to `taken`, the enable of the FPU's request registers and the select of `f_aok` and `f_bok`; the instruction's words to
`u.fp` in `issue`.

**Not covered:** two pipes (no units there); a bus error on the operand of an operation (T023: it must hold back `go`, as `rej` does, or the operation runs twice); `t_fpu_dep` checks FP results in lock step only.

### Gate on the VM (main session, 2026-12-25)

`syn/gate_t029.sh` on cd5ab5a: skel_137 WNS +0.160 at 7.315 ns, full_128 +0.085 at 7.815 ns with 13 filler blocks, 88 % of the LUTs: **+1.09 ns at 8.815 ns in a full device** (T021 +1.05).
Core 23,595 LUTs (T021 23,224), 45 BRAM, 21 DSP. Worst path: `fstate_cmd1` to `fpsr`, inside the FPU. New log messages waived by name.
Accepted without the model's Whetstone of 1.9 (1.71) and with `t_fpmove_clk` red: what is missing is I214 (stores) and I210 (divide), the overlap itself is done. Whetstone 14.15 to 21.72 MWIPS.
