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
- 2026-12-25: `t_ea.s` (2,204 cases, 128 of them forms of the full extension word) and `t_ea_line.s` run: the core, the model and the AP68040 end
  with the same checksum at the first complete run, and every commit agrees. Corpus with `--noexc`: no slice fails. So no RTL change.
- 2026-12-25: planted faults, each alone in a copy of the RTL:

| Fault | Where | Found by |
|---|---|---|
| Scale 8 taken for 4 | agen | t_ea |
| Second line of a crossing store with the first line's way | dcache | t_ea_line (t_ea passes) |
| Second line of a crossing load: only two bytes noted | dcache | t_ea, t_ea_line |
| No crossing at a 4 KB boundary, only at other lines | dcache | t_ea, t_ea_line |
| A load forwarded from a store in EX that has only a part of it | dcache | not by the first t_ea_line; with its LATER cases it is |
| -(A7).B moves by one | issue | t_ea, t_ea_line |
| Length of a long instruction read before its second row is there | fetch | t_ea, t_ea_line |
| Full extension word of the second address not counted | fetch | t_ea, t_ea_line |
| A branch predicted taken and not taken goes on one word early | agen | t_btb, t_ea (program stops) |
| ADDX does not keep Z | alu | corpus --noexc, Basic ADDX.L 0001: flags |
| Word store at an odd address: wrong byte | dcache | corpus --noexc, Basic MOVE.W 0008: memory |
| DBcc's target one long word off | issue | corpus --noexc, Basic DBcc.W 0002: end PC, registers (slice 0001 is DBT, which never branches) |

- 2026-12-25, beside the acceptance: 74 random programs of `tools/dualrand/gen.py` (60,000 instructions each, the four port modes in turn) in lock
  step: all LOCK PASS. The kept programs in lock step before and after the bench change: `audit_fpu_ea`, `audit_negx_0`, `audit_roxl_0`, `audit_push_0`,
  `audit_push_frame` and `bench_loop` pass now (they STOP after success); `t_fpexc` shows its missing exception one commit further on (T017).

## Result

(2026-12-25, in simulation; no RTL change, so no path is longer and there is nothing to measure in Vivado)

| Command | Result |
|---|---|
| `tb/run_tests.sh $(cat tb/sets/int_direct.txt)` | ALL PASSED: 7 programs, 4 port modes |
| `tb/run_lock.sh`, each of the 7 | LOCK PASS; `t_ea` 380,167 instructions, `t_ea_line` 765,989 |
| `tb/cov_check.py $(cat tb/sets/int_direct.txt)` | 162 of 162 points hit |
| `tb/build_decode.sh` | DECODE PASS (`tools/isa.py` changed) |
| `tb/run_cputest.py data040 --noexc --full --sample 300:24 --jobs 8 $(sed ... int_direct_insn.txt)`, on the VM | PASSED 6273 / 6372 slices, 99 without a round, 0 failures; about 1.02 million rounds |
| The same with `DEFS="+define+X080=0 +define+FINT_HW=0"`, on the VM and before that on this PC | the same numbers |
| 400 random programs of `tools/dualrand/gen.py`, seeds 1000 to 1399, in lock step, on the VM | 400 LOCK PASS |

The 99 slices in which every round needs an exception: AE 36, IRQ 49, ODD_IRQ 8, ODD_STK 6. In all, 82,444 rounds were not run.

Differences to the text above:
- The corpus ran with `--noexc`, on the extracted data040: without exceptions the bench cannot enter or end a round. Not checked by it: SR's high byte, frames, traces, odd addresses, interrupts. T017 runs the same names without `--noexc`.
- `tb/sets/int_direct.txt` has the programs that end by themselves with these instructions (and MOVEC to CACR, CINV, CPUSH). `t_stld`, `t_loops`,
  `t_gshare` and `t_early` agree at every commit up to their TRAP and belong in T017's set.
- A program that reports success and then STOPs passes: the bench waits until a halted core's stores are out. The STOP itself is T017's.
