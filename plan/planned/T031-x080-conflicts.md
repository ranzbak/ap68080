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

(2026-12-25)
1. **One program per row**, `t_conf_c7`, `c8`, `c9`, `c10`, `c15`, `c21`, with a common frame `tb/asm/conf.i`: every check has two expectations, the bench's
   `$F2E8` bit 3 (`X080`) picks. Written from the manuals and `doc/ISA.md`, tried on the model first, then on the core with both values. Planted faults in both directions:
   a 68080 rule missing with `X080=1`, one that leaks into `X080=0`.
2. **The corpus, round by round.** `tb/run_cputest.py` with `X080=1`: the model runs the same job with `+x080`; every round must have the same mismatches (what, expected, got).
   So the model carries E, B and accumulators from round to round, as the core does. Each differing round gets its row of section 6 from its instruction, or it is a FAIL.
3. **`tb/x080_slices.txt`**: slice, mismatches, rows; the runner holds the run to it, as to `corpus_exceptions.txt`.
4. The whole corpus once with `X080=1`, in shards that go on where they stopped. With `X080=0` only the slices of MOVEC2, ILLEGAL and MVSR2.

## Progress

(dated lines, only added to)

- 2026-12-25: the six programs pass on the model and on the core, both values of `X080`. Basic MOVEC2/0001 with `X080=0`: 16 mismatches again, Default MOVEC2/0001 4.
- 2026-12-25: the model with `X080=1` over the whole corpus (6,792 slices, a quarter of an hour): 74 slices differ from the 68040, and the two of MOVEC2. Every round has a row.
- 2026-12-25: core against model: 4 rounds of AE DBcc.W differed, all landings in data with reserved bits. The model was the odd one (below); changed.
- 2026-12-25: main merged with T032 in it; the rest of the corpus runs on the merged tree.

## Result

@@
