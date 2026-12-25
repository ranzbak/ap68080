# T017 Exceptions, interrupts, trace, privileged instructions

## Goal

The supervisor model of the 68040: all vectors and stack frames (formats $0, $2, $3, $7 for bus errors comes in T023), interrupts with the M bit, both trace bits, STOP, RESET, RTE, MOVEC, MOVE to and from SR and USP, the unimplemented and illegal traps.

## Needs

T016

## Reads

- `doc/ISA.md` sections 3, 4, 6 (C5, C6, C8 to C10 with `X080=0`)
- `doc/ARCHITECTURE.md` sections 3 (flushes), 6
- AP68040 `rtl/ap68040_backend.sv` (imported): the frame sequencing is taken from here
- `doc/TRAPS.md` S1-S5

## Files to create or change

- `rtl/ap68080_commit.sv`, `ap68080_useq.sv`
- `ref/ap68080_ref.cpp` (interrupt injection)

## Tests to write first

- `tb/run_lock.sh` on `t_exc*`, `t_trace*`, `t_irq*`, `t_priv*`, `t_stop*` fails first
- New `tb/asm/t_irq_fuzz.s` with `+irq=rand`: interrupts at random commits for 100,000 instructions; the model takes each at the same commit; the handler counts them (none lost, none doubled)
- Trace on a taken branch, on a microcoded instruction, on an instruction that traps: PC in the frame as on the 68040

## Acceptance

```
tb/run_tests.sh $(cat tb/sets/sup.txt)
tb/run_lock.sh t_irq_fuzz +irq=rand +seeds=50
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 $(sed 's/^/--instruction /' tb/sets/sup_insn.txt)
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 --group ODD_EXC --group ODD_IRQ
```

## If the gate fails

The open item of the project notes (interrupt taken late, `irq-boundary fuzz seeds`) may show up again: an interrupt is recognised in WB only; record the latency in clocks in Result.

## Notes from other tasks

From T016:
- CHK2 out of bounds and DIV by zero stop the core through `halt` of `ap68080_units.sv` (`cm_trap`, `div0`): make them vectors 6 and 5 (format $2). CHK2's flags must reach
  CCR first; DIV by zero changes no register.
- `tb/asm/t_movem_irq.s` waits for this task (`tb/sets/int_wait.txt`): put it into the set. An interrupt is taken at a MOVEM's start or end, never in its middle; proven on the AP68040 and the model.
- Corpus slices of `tb/sets/int_all_insn.txt` that print EMPTY with `--noexc` have not run at all: see T016's Result.

From T015:
- When the core takes exceptions, take `NOEXC` out of `tb/tb_cputest.sv`, `tb/asm/cputest_mon.s` and `tb/run_cputest.py`, and run the corpus of `tb/sets/int_*_insn.txt` again without `--noexc`: only that checks SR's high byte, frames, traces, odd addresses (AE, ODD_STK) and interrupts (IRQ, ODD_IRQ) for them.
- A jump to an odd address runs on at the even one today; the model takes vector 3.

From T014:
- An exception routine can start as a record at `ap68080_issue`: `rt` = UA_EXC_*, all else 0, after the flush; S must be set by then, for S_SSP is the stack that S and M select. `tb/unit/tb_useq.sv` runs all six that way. The uops carry no `exr`.
- `u.exc` comes from D2 (vectors 4, 8, 10, 11, 32 to 47) with `pc` and `ilen`; at present it is also 4 for what the core cannot do yet (`miss` in `ap68080_issue.sv`): that must be gone or told apart before vector 4 is taken.
- A direct branch to an odd address has bit 0 of `u.target` set: address error if it is taken. D2 redirects fetch to the even address meanwhile (`t_ijump`, and `t_bccsx` with `X080`=0).
- `u.t0cof` marks the instructions of the 68040's T0 trace list; taken branches are not marked.

From T003:
- MOVEC reads in user mode depend on `X080`; writes always take vector 8. PFLUSH and PTEST still take the T0 trace. CINV/CPUSH with scope 00 takes vector 11.

From T013:
- The commit port needs the full SR (then `SR_MASK` = FFFF) and `exc`/`vec`.
- `t_exceptions` 142/143 want the interrupt before the trace, UM 8.2.6 says the reverse: settle this with the manual and the corpus before the RTL; do not just follow the test.
- The odd-vector address error frame: the corpus only used VBR = 0.

## Plan

One place recognises everything: the clock in which a group is in WB (`kill`, a register). Nothing speculative needs a cure of
its own: the kill drops it as after a wrong prediction.

1. `ap68080_commit.sv`: `kill` also for a boundary with something waiting (`x_any`, a register: an interrupt above the mask, T1 or
   T0 in force, a trace that is due), for CHK/TRAPcc, for a unit's exception, STOP, RESET, a throwaway frame, and for the oldest
   uop with `exc`. A state machine behind it collects cause, next PC, address, old SR, writes SR and T8 to T12 through the
   address-update write port, and gives `ap68080_issue` a record with the routine's address. The front end stays flushed and
   gets no address until the routine's last uop jumps.
2. A boundary counts only when the group commits in its last clock (never on a replay), so no noncachable read is lost.
3. An exception routine carries the PC of its instruction (an interrupt's and a trace's: the stacked PC), so the commit port has
   the harness's rules without a table.
4. Order at a boundary: the instruction's own exception; trace; interrupt; the interrupt also right behind an exception routine,
   before its handler's first instruction. No order between two causes is left to timing.
5. Address errors: a direct branch to an odd address becomes vector 3 in D3 (its uop does nothing); RTS, RTD, RTR, RTE, JMP and
   JSR through a register: bit 0 of the target in EX, which also stops the update of the stack pointer and the push.
6. A mask written by an instruction holds at that instruction's own boundary: MOVE to SR stays in EX until the comparison with
   the pins has seen it.
7. IPL: a level counts when two samples in a row are the same; level 7 by its edge and by comparison. Autovectors only, so
   `IACKV` goes out of the microcode.
8. RESET: the bus unit finishes what it has and starts nothing, then `nresetout` is low for 512 bus clocks of 4.
9. What the core cannot do yet gets `exc` = $FF: the core halts, as before. Vector 4 is then a real one.
10. Benches: SR with 16 bits, `exc`/`vec`; `+irq=rand` in `tb_ap68080.sv`; `t_irq_fuzz.s`, `t_exc.s` (exceptions in bad places), `t_trace`
    cases; sets; then NOEXC out and T015's set again. Interrupt latency measured in the bench.

Trace against interrupt: decided for the manual, see Progress.

## Progress

(dated lines, only added to)

- 2026-12-25: trace and interrupt at one boundary. UM 8.2.6: with an interrupt pending at the end of a traced instruction, the
  trace comes first; table 8-4: trace is priority 6, interrupt 8; 8.3, first bullet: after the exception processing of the
  first, that of the interrupt starts at once, before the first handler runs. The 68040 corpus says nothing: all 125 slices of
  its groups IRQ and ODD_IRQ (sampled 300:24) give the same result on the model with either order (117 pass, 8 listed in both
  runs). `t_exceptions` 142/143 pinned the order of the AP68040; their comment calls it an open divergence, its hardware
  argument (a nested address error stacks the accepted mask) only says that the interrupt was accepted. So: trace first, its frame
  below, PC = the next instruction; then the interrupt, PC = the trace handler. Model, core and 142/143 changed to this.

## Result

(2026-12-25, in simulation, T016 merged; the clock is not measured: `syn/gate_t017.sh`)

| Command | Result |
|---|---|
| `tb/run_tests.sh $(cat tb/sets/sup.txt)` | 22 programs, 4 port modes. First run: 85 of 88; `audit_irq_slowlo`, `t_ipendsr`, `t_movem_irq` failed with `+wait=rand +noburst +slowack=6`, all three for want of time in the test, not in the core (in lock step up to the end). Tests changed; these three and the two that share the change: 20 of 20 |
| `tb/run_tests.sh $(cat tb/sets/int_all.txt)` | ALL PASSED: 31 programs, 4 port modes |
| the same for `t_exceptions t_exc_places t_sr080 t_irq_fuzz t_move16u`, `X080=0` | ALL PASSED |
| `tb/run_lock.sh`, each of the 53 programs, `+wait=0` and `+wait=rand` | 106 of 106 LOCK PASS |
| `tb/run_lock.sh t_irq_fuzz +irq=rand +seeds=50`; 20 seeds with `+wait=rand +slowack=60` | LOCK PASS, 948,346 and 934,619 instructions; no interrupt lost or doubled |
| Corpus, `tb/sets/sup_insn.txt`, `X080=0`, with ODD_EXC, ODD_IRQ, ODD_STK, IRQ, AE (before the merge of T016) | 497 slices: 474 PASS, 23 XFAIL as listed, 0 other |
| the same, `X080=1` (before the merge) | 427 PASS, 23 XFAIL, 47 others, all of the 68080's part: odd displacements of Bcc.B, BSR.B, DBcc.W, operation words $06xx and $4Bxx, SR bit 11, MOVE from SR in user mode |
| Corpus, DIVU, DIVS, DIVL, DIVUL, DIVSL, CHK2, RTR, `X080=0` (after the merge; the slices T016 could not run) | 45 slices: 37 PASS, 8 XFAIL (ODD_EXC DIV*), each with exactly the model's number of mismatches |
| Corpus, `tb/sets/int_all_insn.txt` without `--noexc`, whole set | **NOT FINISHED** (6,585 slices; no result yet, neither way) |
| `tb/run_unit.sh` `useq` (`X080` 1, 0), `backend` (`PIPES` 1, 2), `slow`, `alu`; `tb/build_decode.sh`; `tb/lint.sh` | PASS; DECODE PASS; LINT PASS |

**What runs:** vectors 3 to 11, 14, 24 to 31, 32 to 47 with formats $0, $1, $2, $3 (odd addresses); interrupts with the M bit; T1 and T0; STOP, RESET, RTE, MOVEC, SR, USP; CHK2 and
divide by zero. One place decides (ARCHITECTURE.md section 6). **What still stops the core** (`halted`, never vector 4): FSAVE, FRESTORE and FMOVEM with a list in Dn (T018), a double fault, a multiply-accumulate.
FPU exceptions are not tried (T018); no bus errors (T023).

**Latency of an interrupt:** VERIFICATION.md section 3b. Typical 23 to 31 clocks to the first uop of the routine, 50 to 60 to its last; worst 159 and 208 with fast memory (an RTE of a throwaway frame in front),
815 and 1,372 with a very slow port; never more than 7 instructions in between. "Taken late" of the AP68040 did not show up; "taken twice" did: a handler that clears its request and returns
at once was entered again, as its store was still in the store buffer. Writes of SR wait for the stores now.

**Planted faults** (each in a copy; all 18 found):

| Program | Faults |
|---|---|
| `t_irq_fuzz +irq=rand` | level 7 taken twice; interrupt in the middle of a routine; its PC behind a branch; M stays set; an interrupt does not end STOP; RTE does not wait for the stores (needs `+wait=rand +slowack=60`) |
| `t_irq7`, `t_iplglitch +iplskew=5` | level 7 lost; one sample of IPL is enough |
| `t_exc_places` | odd address keeps the new SP; no trace behind a trap; T0 not behind RTE; T0 not on a taken branch; divide by zero drops (An)+; the store of an odd JSR stays; PC of an odd JMP (d8,An,Xn); VBR ignored |
| `t_exceptions` | interrupt before trace |
| `t_dblfault` | RESET does not wait for the bus |

**T028's rule** (late results of units, its task file): no clash with the interrupt point. Its wait for `u_late` in `S_NEXT` needs one thing more: `x_add` is added to `x_pc` in
every clock of `S_NEXT`, so the state must do that once only.

**Defects in earlier work:**
- T014, `ap68080_decode.sv`: FDBcc with displacement -1 or -2 went 128 KB back (`useq`, seeds 1 and 4). Fixed.
- T013, model, and `t_exceptions` 142/143: interrupt before trace; see Progress. Changed.
- T003, `audit_irq_slowlo`, `_vecpath`, `_wrongpath`, `t_movem_irq`: looked at the count while the store that raises the interrupt was still under way, or swept too few clocks for slow memory. Changed.

**Paths made longer:** decode's stage S to the queue's write data and write enable in `issue` (the record of a routine, `x_v`); `issue/m` to `u` (odd target, `exc`); EX operands and the CHK compare to `kill` and `att`;
`fp_x` and the side RAM of `agen` are wider; the clock counter of the units looks at `dw_busy`.

**Not covered:** exceptions with two pipes (no units there, T060); interrupts while the FPU or AMMX is in a long sequence (T018, T032; `t_ammxirq` stays red); bus errors. `t_ec040`, `t_x080`, `t_integer`, `t_halt`,
`t_xnest`, `t_xinv`, `audit_rte_natural_*`, `audit_rte_fault_*` stay red for T018 to T023, T031; `audit_iack_vector` and `t_snirq` are dropped programs.

**Added by the main session, 2026-12-25 03:25**

The open corpus run finished: `int_all_insn.txt` without NOEXC, X080=0: **6,569 of 6,585 slices pass, 16 fail as listed in `corpus_exceptions.txt`, no other
failure**, no slice without a round. T015's 82,444 rounds are in it.

Timing (VM, `syn/gate_t017.sh`):

| Fit | T016 | T017 | Reaches | Margin at 8.815 ns |
|---|---:|---:|---:|---:|
| Core alone at 7.315 ns | +0.155 | +0.116 | 7.20 ns | +1.62 |
| Full device (44,176 LUTs) at 7.815 ns | +0.523 | +0.210 | 7.61 ns | **+1.21** |

The script says FAIL: 0.31 ns less than T016 in the full device (allowed 0.2) and 11 log messages. Accepted: the plan's gate is a margin of +0.5 ns, and the messages
are constants by design (now waived by name). But the way down is to be watched: the worst paths are `issue/uw_raw` -> `issue/m` and `issue/h` -> `uw_raw` (the microcode's
next address), 0.2 ns in front of all others. T063 or an earlier task shortens it if a gate falls under +1.0 ns. Size: 20,241 LUTs (19,382), `commit` 539.
