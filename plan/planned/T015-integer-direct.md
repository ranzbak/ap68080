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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
