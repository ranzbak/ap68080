# T016 Microcoded integer instructions, multiply, divide, bit fields

## Goal

MOVEM, MOVEP, LINK/UNLK, bit fields, BCD, PACK/UNPK, MULx/DIVx (32 and 64 bit), CAS, CAS2, CHK2/CMP2, TAS, MOVE16, RTD, RTR and the rest of the 68040 user set.

## Needs

T015

## Reads

- `doc/ISA.md` section 3
- `doc/ARCHITECTURE.md` sections 3 (stalls), 6 (interrupt points)
- `doc/INTERFACES.md` section 4
- AP68040 `doc/STATUS.md` sections on MOVEM and CAS2 restart

## Files to create or change

- `rtl/ap68080_useq.sv`, `ap68080_exec.sv` (start/done of `ap68040_muldiv`, `ap68040_alu_slow`), `ap68080_commit.sv`

## Tests to write first

- `tb/run_lock.sh` on `t_movem*`, `t_bf*`, `t_bcd*`, `t_muldiv*`, `t_cas*`, `t_chk2*`, `t_move16*` fails first, by instruction
- New `tb/asm/t_movem_irq.s`: an interrupt during a MOVEM to memory and from memory; the frame's PC and the registers after RTE must be those of a 68040 (the instruction restarts)

## Acceptance

```
tb/run_tests.sh $(cat tb/sets/int_all.txt)           # ALL PASSED
for p in $(cat tb/sets/int_all.txt); do tb/run_lock.sh $p || break; done
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 $(sed 's/^/--instruction /' tb/sets/int_all_insn.txt)
```

## If the gate fails

CAS2 and MOVEM with a bus error in the middle belong to T023; if they block here, mark the programs in `tb/sets/` with the task number and go on.

## Notes from other tasks

From T015:
- `ucode` in `tools/isa.py` is 1 for the rows of this task and of T017, T018, T030, T032; `tb/cov_points.txt` needs this task's rows, `tb/cov_check.py` checks them.
- The import has none of the programs named above (`t_movem*`, `t_bf*` ...); `audit_bf*`, `audit_cas2*`, `audit_push*` and `t_integer` are what there is. `t_ea.s`'s generator can take more instructions: `one()` and `case()`.
- The corpus needs `--noexc` until T017; rounds with an exception (DIV by zero, CHK2) are not run by it.

From T014:
- Every instruction of this task already leaves D3 as the right micro-operations (`tb/run_unit.sh useq`). `miss` in `ap68080_issue.sv` holds back those whose operation has no unit: BF, BFSET, CAS, CAS2x, CHK2x, LATCH's users, CHKSR, MISC other than NOP and CINV/CPUSH, MACL. Take an operation out of `miss` when its unit is there.
- `mfc` (MOVES), `mlock`/`mlocke`/`mwi` (TAS, CAS, CAS2) are in the uop; the back end ignores them so far.
- MOVE16 with `X080`=0 has routines of its own (M16UA, M16SA, M16LA) that clear address bits 3-0. BKPT has no routine: it is an illegal word.

From T003:
- MOVE16 at an address that is not a multiple of 16 depends on `X080` (ISA.md C21): test both values.

## Plan

T014 left the right micro-operations for every instruction of this task; T012 left units for multiply, divide, shifts, BCD, PACK and the ALU for the
rest. So the work is four units' worth of operations and a proof of everything:

1. Tests first. `tb/tools/gen_t_ucode.py` (with the addressing modes of `gen_t_ea.py`) writes `t_movem`, `t_bf`, `t_bcd`, `t_muldiv`, `t_cas`,
   `t_chk2`, `t_move16`, `t_frame` (LINK, UNLK, RTD, RTR, TAS, MOVEP): every case loads all 16 registers, runs one instruction, stores all 16, and
   goes on from a checksum over them, the flags and 256 bytes round a 4 KB boundary. The final checksums from the AP68040 (`tb/ref040`) and the model.
2. `rtl/ap68080_bf.sv`: BFSET (offset, width) and BF. One rotator of 40 bits (a ring of 40 for a field in memory, of 32 for a register), used two or
   three times: align the field, change it or take it out, turn back. 4 clocks, BFINS 5.
3. In `ap68080_units.sv` one compare for CAS, CAS2 and CHK2/CMP2; CAS's result is what is stored, and also what goes to Dc if that is written.
4. Transfers that depend on a unit's result (the head and tail of a bit field in memory: byte, word, long, none; the first store of CAS2): the uop
   carries `rt`, `ap68080_agen.sv` corrects size, displacement and strobes between RR and AG from two registers of the units.
5. Take the operations out of `miss`. Exceptions of these instructions (DIV by zero, CHK2) stop the core as before: T017.
6. `t_movem_irq.s` written and proven on the AP68040 and the model, marked for T017. 7. Corpus with `--noexc`, sets, coverage points, planted faults,
   `syn/gate_t016.sh`.

## Progress

(dated lines, only added to)

- 2026-12-24: base line, T014's RTL in lock step with the new programs: `t_bf`, `t_cas`, `t_chk2` and the `audit_bf*`, `audit_cas2*` stop at their first BFxxx, CAS and CMP2. `t_movem`,
  `t_bcd`, `t_muldiv`, `t_move16`, `t_frame` agree at once: T012's units and T014's routines were right for them.
- 2026-12-24: the bit field unit and the compare are in; all programs in step. Found by the programs on the way: the turn for 1, 2 and 3 bytes (wrong order), the last byte of a 5-byte field taken
  from a rotator that went on turning.
- 2026-12-24: model and AP68040 disagreed on CAS2 with a difference; the manual (UM 7.4.4) and the corpus say the AP68040 is right: model changed.
- 2026-12-25: `t_movem_irq`: its first version never had an interrupt before a MOVEM (a planted fault went through); two NOPs in front, and the program now insists on both cases.
- 2026-12-25: main with T015 merged.

## Result

(2026-12-25, in simulation; the clock is not measured: `syn/gate_t016.sh`)

| Command | Result |
|---|---|
| `tb/run_tests.sh $(cat tb/sets/int_all.txt)` | ALL PASSED: 31 programs, 4 port modes (`t_move16u` also with `X080` = 0) |
| `tb/run_lock.sh`, each of the 31, also with `+wait=rand`, against the model with T033 merged | LOCK PASS (`t_move16u` also with `X080` = 0) |
| `tb/run_cputest.py /root/tools/data040 --full --sample 300:24 --noexc`, `X080=0`, the names of `tb/sets/int_all_insn.txt` | 6,585 slices: 6,477 PASS, 108 EMPTY (no round without an exception), 0 failures; on the final RTL, before the merge of T033 (no RTL in it) |
| `tb/cov_check.py $(cat tb/sets/int_all.txt)` | 212 of 212 points hit (50 new) |
| `tb/run_unit.sh` `useq` (`X080` 1, 0), `backend` (`PIPES` 1, 2), `slow`, `alu`; `tb/build_decode.sh`; `tb/lint.sh` | PASS; DECODE PASS; LINT PASS |
| Every kept program in lock step, before and after | none got worse; the bit field and CAS2 programs pass now |

**Not covered, for want of exceptions (T017).** Of the sampled rounds of this task's instructions 109,036 ran and 17,362 (14 %) did not. DIVS.W 46 % and DIVU.W 47 % not run, DIVL.L 10 %, CHK2.B 56 %,
CHK2.W 46 %, CHK2.L 42 %, RTR 26 %; the slices ODD_EXC DIVS.W, DIVU.W, DIVSL.L, DIVUL.L and AE RTR not at all. All others in full. Of T015's instructions the groups AE, ODD_IRQ,
ODD_STK and nearly all of IRQ are open as before. SR's high byte, frames and traces are not checked for any.

**Programs that wait** (`tb/sets/int_wait.txt`): `t_movem_irq` (T017): passes on the model and on the AP68040 in three port modes, on this core it ends with "no interrupt". `t_integer` (T021).

**Planted faults**, each in a copy, found by the program named:

| Program | Faults it found |
|---|---|
| `t_bf` | last byte at 4 instead of 2; always a long word at the first address; last byte always stored; BFFFO of an empty 32-bit field; BFEXTS without sign; wrong ring for BFEXTU; BFINS flags from the old field; rotator goes on turning |
| `t_cas` | first store of CAS2 not left out; CAS2's compare without `N_WAIT`; CAS writes Dc when equal; CAS2 flags after the first difference; CAS2 loads Dc with the wrong upper word; its uop one clock too short |
| `t_chk2` | An compared with its low word only; bounds in the wrong order; equal to the upper bound |
| `t_movem` | loaded An wins over (An)+; list with the base register, no copy of the address; MOVEM.W without sign |
| `t_frame` | last byte of MOVEP; LINK A7 stores the old A7; RTD's displacement |
| `t_bcd` | correction of ABCD only from 11; NBCD without correction; carry of SBCD from the wrong difference; UNPK writes a long word |
| `t_muldiv_mul`, `t_muldiv_div` | DIVL writes the remainder on overflow; V of MULS.L; range of DIVS.W |
| `t_move16`, `t_move16u` | (Ax)+ by 12; (Ay)+ by 8 with an absolute address; third long word wrong; address mask with `X080` = 0 |
| `t_mix` | 8 of the bit field and CAS faults; not the MOVEM and MOVE16 ones |
| `t_movem_irq` (model) | a register changed at the interrupt; PC behind the MOVEM's first word; An already changed |

**Defects in earlier work:** none in T012's and T014's RTL. Model (T013): CAS2 with a difference stored nothing for the second operand and loaded Dc1 last. Bench (T015): a halted core had 400 clocks to end
its accesses, too few for the fetch queue in the slowest port modes: 2,000.

**Paths made longer** (yosys: `ap68080_bf` 5 levels, 680 LUTs; the compare 2 levels and a carry chain, 350 LUTs):
- `agen`: RR to `ag_disp`, `ag_de`, size, `rd`, `wr` (one term of `bf_nb`, `cas2_eq` and `rt` each); the window is 2 bits wider;
- `units`: the multiplexer before `u_res` has two more inputs (the shift stays its last one); `dk` has one more term, it goes to RR's wait and the register write;
- `issue`: I1's unit and clock count have six more operations, `m` to `u.rt` in I2 is new;
- new: operands `ua`, `ub` to the rotator's first turn and to the compare; the rotator to itself; its result to `u_res`.

**Differences to the text above:** the files changed are `ap68080_units.sv`, `ap68080_bf.sv` (new), `ap68080_agen.sv`, `ap68080_issue.sv`; there is no `ap68080_useq.sv`. `t_muldiv` is two programs: in one it needs more than the 8 million clocks a run may take in the slowest port mode. MOVEM is not restarted by an
interrupt but finished, as on the AP68040. Bus locks of TAS, CAS and CAS2 are not there (T022). Commits: 9f3ef5c, 9c1d712, b334be5, 97fe5c5.

**Timing (VM, `syn/gate_t016.sh`, 2026-12-25):**

| Fit | T014 | T016 | Reaches | Margin at 8.815 ns |
|---|---:|---:|---:|---:|
| Core alone at 8.815 ns | +0.903 | +0.667 | | |
| Core alone at 7.315 ns | +0.261 | +0.155 | 7.16 ns | +1.66 |
| Full device (43,316 LUTs) at 7.815 ns | +0.457 | +0.523 | 7.29 ns | **+1.52** |

The script says FAIL for two reasons, both looked at by the main session and accepted: nine log messages (one-clock variables, two bits that
are constant by design; now in `syn/log_waivers.txt`), and the first fit, 0.036 ns under the allowed 0.2 ns loss. Its worst path is `f_din` ->
`p1_ae` in the FPU, which this task did not touch; the tighter fits, which measure the reach, are as good as or better than T014's. Later gates should compare
the two tight fits only. Size: 19,382 LUTs (18,285): bit fields 750, compare and multiplexers the rest.
