# T031 The `X080` switch: every conflict row proven both ways

## Goal

For rows C7, C8, C9, C10, C15, C21 of `doc/ISA.md` section 6: 68040 behaviour with `X080=0`, 68080 behaviour with `X080=1`, and nothing else differs.

## Needs

T030

## Reads

- `doc/ISA.md` section 6
- `doc/VERIFICATION.md` section 2

## Files to create or change

- `tb/asm/t_conf_c7.s` ... `t_conf_c15.s`, `t_conf_c21.s`
- `tb/x080_slices.txt`: the cputest slices that differ with `X080=1`, by name

## Tests to write first

- Each program has both expectations and picks by a define passed from the bench

## Acceptance

```
DEFS="+define+X080=0" tb/run_tests.sh t_conf_*
DEFS="+define+X080=1" tb/run_tests.sh t_conf_*
DEFS="+define+X080=1 +define+FINT_HW=0" tb/run_cputest.py data040.zip --full --sample 300:24
```
The slices failing in the last run are exactly `tb/corpus_exceptions.txt` plus `tb/x080_slices.txt`.

## If the gate fails

A slice that differs and belongs to no conflict row is a new row for `doc/ISA.md` section 6 and a question for Paul.

## Notes from other tasks

From T017:
- Compare the corpus with X080=1 round by round with the model, not by count: all 14 AE Bcc.B slices (368 rounds; the core takes vector 8, the model 4, on MOVE2 `$0E5x` in user mode)
  and DBcc.W/0005 have equal counts and different rounds. About 60 DBcc.W and 9 CMPIW.L rounds are not explained yet.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
