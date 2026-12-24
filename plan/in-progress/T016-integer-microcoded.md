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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
