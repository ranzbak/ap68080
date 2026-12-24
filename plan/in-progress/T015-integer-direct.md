# T015 Integer instructions that are one micro-operation

## Goal

All 68040 integer instructions that need no microcode run through the pipeline and agree with the reference model at every commit.

## Needs

T013, T014

## Reads

- `doc/ISA.md` section 3
- `doc/ARCHITECTURE.md` sections 3, 6
- `doc/VERIFICATION.md` sections 2, 3
- `tools/isa.py` (attribute `ucode == 0` gives the list)
- `doc/TRAPS.md` S1-S5, B1-B9

## Files to create or change

- `rtl/ap68080_exec.sv`, `ap68080_agen.sv`, `ap68080_issue.sv`, `ap68080_commit.sv`
- `tb/cov_points.txt` (first version: one line per decoder row of this task)

## Tests to write first

- Before any RTL change: `tb/run_lock.sh` on the directed integer programs must FAIL at a named instruction for each instruction class not yet built (this is the list of work).
- All addressing modes of the 68020 (memory indirect, scaled index, full extension words) with every size: `tb/asm/t_ea*.s` of the import; add `t_ea_line.s` for operands that cross a 64-byte line and a 4 KB boundary

## Acceptance

```
tb/run_tests.sh $(cat tb/sets/int_direct.txt)        # ALL PASSED
for p in $(cat tb/sets/int_direct.txt); do tb/run_lock.sh $p || break; done    # LOCK PASS each
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 $(sed 's/^/--instruction /' tb/sets/int_direct_insn.txt)
# every slice passes except those in tb/corpus_exceptions.txt
```
`tb/sets/int_direct.txt` (directed programs that use only these instructions) and `tb/sets/int_direct_insn.txt` (the corpus instruction names, one per line, as `run_cputest.py --instruction` takes them) are created here. Later tasks add their own pair of files in the same way.

## If the gate fails

A corpus slice that fails only in undefined flags: compare with the AP68040's ALU path for that instruction; the imported ALU already has the 68040's undefined-flag behaviour, the difference is in how the pipeline feeds it.

## Plan

What T014 left: all 162 rows of `tools/isa.py` that need no routine of their own already leave D3 as the right micro-operations and have a
unit. So no instruction class fails by decoding, and the list of work is what shows whether they are right:

1. `ucode` in `tools/isa.py` (it did not exist): 0 for the rows of this task. BCD, PACK, MUL, DIV, LINK, UNLK, RTD, RTR, TAS, MOVEM, MOVEP, bit
   fields, CAS, CHK2 and MOVE16 are T016's; SR, TRAP, CHK, MOVEC and what stops the CPU T017's.
2. The base line: every kept program in lock step. Programs stop at STOP or TRAP; a bench change lets the last stores of a halted core drain, so
   one that reports success and then STOPs passes.
3. The import has no `t_ea*`. `t_ea.s` (generated): every addressing mode with every size, all full extension words. `t_ea_line.s`: operands,
   pointers, stack and long instructions over a line and a 4 KB boundary. Expected values from the AP68040 (`tb/ref040`) and the model.
4. The corpus cannot run before T017: its bench enters a round by RTE and ends it in an exception handler. `--noexc` enters by JMP and ends where
   the core stops, at the round's ILLEGAL; registers and flags come from the commit port. Rounds that need another exception are counted, not run.
5. What fails: found by the first difference, fixed at its root. 6. `tb/sets/`, `tb/cov_points.txt` with a check. 7. Planted faults.

## Progress

- 2026-12-24: base line in lock step on T014's RTL: no program stops or differs at an instruction of this task. `t_integer` stops at its first bit field,
  `t_stld` (133,614 instructions), `t_loops`, `t_gshare` and `t_early` at a TRAP. The LOCK FAILs are exceptions, self-modifying code, cache modes, 68080
  parts the model does not have, and `t_sbuf` (a load by a mirror address overtakes the store: T021).

## Result

(test command, result, commit hash)
