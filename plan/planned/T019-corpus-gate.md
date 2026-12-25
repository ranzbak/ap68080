# T019 The 68040 yardstick: sampled cputest corpus and all directed programs

## Goal

Milestone M2 in simulation: with `X080=0`, `FINT_HW=0` the core passes everything the AP68040 passes, MMU aside; FPU results by the rule of `doc/VERIFICATION.md` section 2a.

## Needs

T018, T020, T021, T023

## Reads

- `doc/VERIFICATION.md` section 2
- `tb/corpus_exceptions.txt`, `tb/dropped.txt`

## Files to create or change

- only fixes; `tb/corpus_exceptions.txt` may only shrink

## Tests to write first

- None new. Before the run, apply two planted faults by hand (a store that commits on a flushed path; a stale flag for a Bcc right after a compare) and confirm that the directed set or the corpus fails for each. A suite that passes with a planted fault is not a gate.

## Acceptance

```
DEFS="+define+X080=0 +define+FINT_HW=0" tb/run_tests.sh                      # ALL PASSED
DEFS="+define+X080=0 +define+FINT_HW=0" tb/run_cputest.py data040.zip --full --sample 300:24
```
Every failing slice is in `tb/corpus_exceptions.txt`. Then, on the VM (hours): the same without `--sample`.

## If the gate fails

A slice outside the list that fails is a defect, not an exception. If one cannot be fixed, it goes to Paul as a named exception (stop condition 3).

## Notes from other tasks

From T013:
- The corpus runs on the model with `CPUTEST_SIM=$PWD/build/ref/ref_cputest`, about 40 minutes for the full sample. Result there: 6769 of 6792 integer slices, the other 23 are the listed ones.

## Plan

2026-12-25.

1. `tb/vm_corpus.sh`: the corpus in pieces on the VM, continued by a later run; the sampled run with `X080=0 FINT_HW=0`, nine integer groups and the five FPU sets, on ff9b0bc (main with T046) from a frozen copy.
2. Beside it: the two planted faults; every directed program with `X080=0 FINT_HW=0`; the red ends, each to its cause.
3. The write protection of an operand's second part: manual, AP68040, test, fix. A gate script, for that is RTL.
4. The whole corpus is started by the main session with the same script.

## Progress

- 2026-12-25 16:03 the sampled corpus started on the VM (6 processes)
- 16:06 `useq X080=0`: all 132 mismatches are one bit, `mlocke` on the loads of MOVE16 (T023's `l16`): the bench knows it now and demands it. PASS with two seeds; `X080=1` as before
- 16:08 `t_reset`: the model did not write the data cache back in RESET and before a reset (MEMORY.md section 4). Changed; PASS on the model and in lock step
- 16:09 `t_region` 72, red in `run_ref` since T024: the model cached code of a device. Changed; it still ends there, for it counts the 16-byte blocks. `t_cmodes`, `t_region`, `t_overlap` are now known stops, like `t_cache2`; all four pass in lock step
- 16:12 protection: the core and the model looked at the first part only. The 68040 faults on the second with SSW.MA, the AP68040 too (its frames compared). `t_ttmode` 67-73 red on both, then fixed in both. Memory of the bench: the last megabyte of $01, $02 and $03 is there now, or there is no edge to test
- 16:16 `run_unit.sh fetch`: 25 seeds by default, the threshold stays (it applies from 25 on)

## Result

(test command, result, commit hash)

From T023 (2026-12-25):
- With `X080=1` (the default) 39 of the 234 `buserr_insn` slices fail: AE Bcc.B 14, DBcc.W 10, MOVES 10, MOVE16 5; all pass with `X080=0`. They are put down to the 68080's forms, which T031 lists; check that each stands there.
- A DTT register's write protection looks at the first line of an access only (T020). Not changed: decide whether it matters.
- `tb/run_unit.sh fetch` fails with its default of 10 seeds for its coverage threshold (299 device blocks of 1,000); `+seeds=60` passes. Lower the threshold or raise the default.
