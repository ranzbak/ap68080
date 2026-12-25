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

(test command, result, commit hash)
