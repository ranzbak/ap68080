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
- 2026-12-25: the slices from before T021 and T029 run again; merges of T022, then T023, T024, T036. T036's double in Dn: the 56 FILLG slices are in the list now.

## Result

(2026-12-25, in simulation; no RTL changed, so no fit: `syn/gate_t031.sh` is not needed)

**Every row holds in both directions, and nothing else differs.** No new row, no question for Paul from the integer part. No defect found in the core.

| Command | Result |
|---|---|
| `DEFS="+define+X080=0" tb/run_tests.sh 't_conf_*'` | ALL PASSED, 6 programs, 4 port modes (quote the pattern in zsh) |
| `DEFS="+define+X080=1" tb/run_tests.sh 't_conf_*'` | ALL PASSED |
| The six in lock step, both values, `+wait=0`, `+wait=rand`, `+cap=3` | 24 of 24 LOCK PASS |
| The six on the model, both values | 12 passed |
| `DEFS="+define+X080=1 +define+FINT_HW=0" tb/run_cputest.py <data040> --full --sample 300:24` | 6,792 slices, 1,546,445 rounds: 6,695 pass, 97 fail, exactly the 23 + 74 listed; 0 other failures. **In parts, on three trees, see below** |
| `X080=0`: MOVEC2, ILLEGAL, MVSR2.W, all groups (33 slices) | 31 pass, 2 as listed: **Basic MOVEC2/0001 is back at 16 mismatches, Default at 4** |
| `ref/test_x080`; `tb/lint.sh` | PASS, 1,534 tests; LINT PASS |
| FILLG of T018's FPU corpus on the core, `X080=1 FINT_HW=0` (773 slices) | 717 pass, 56 as listed (C15), 0 other |

All but the third line from the end (`X080=0` corpus, on the first tree) and the six on the model ran on e4e7e0f too.

**The corpus run.** Every round of the core has exactly the mismatches of the model with the same option. It ran in parts, not in one command, on three
trees, because main moved on (all have T021, T029 and T032): f06ace7 1,264 slices, 425,089 rounds; 3e2b1e5, with T022, 1,688 and 952,067; e4e7e0f, with T022, T023, T024 and T036, 3,840 and 169,289 (3,733 for the first time, 107 as a sample, 43 of them
listed slices).  **The large slices have not run with T023, T024 and T036 in the core.**
Failing slices: the 23 of `corpus_exceptions.txt` that this corpus has (it has no BasicFPU) and the 74 of `tb/x080_slices.txt`:

| Row | Slices | Rounds that differ |
|---|---|---|
| C7 | AE Bcc.B 14, DBcc.W 10, BSR.B 2; ODD_STK BSR.B 2 | 63,034: every round of these slices |
| C8 | MVSR2.W: Basic 2, Default 3, IRQ 2, ODD_EXC 2 | 3,740 |
| C9 | MV2SR.W: Basic 2, Default 2; Default EORSR.W | 66, all of them SR bit 11 that reads back |
| C10 | (MOVEC2/0001 of Basic and Default, in `corpus_exceptions.txt` for the MMU) | 223, and 20 for TC |
| C15 | ILLEGAL: Basic 6, Default 2, ODD_EXC 4; MOVES.B, .W, .L: Basic 6, Default 9 | 8,252 |
| C21 | MOVE16: Basic 2, Default 3 | 1,966 |

**What T017 and T030 left open:** ILLEGAL of Default and MOVES.W of Basic: in step, C15 (B and E registers now go from round to round in the model too). AE Bcc.B, the core's vector 8 for MOVE2 in user mode, and the 60 DBcc.W and
9 CMPIW.L rounds: cured by T030's DBcc.L and its new instructions, in step now. AE DBcc.W/0004 and /0008 had four rounds left: the branch lands in data, on a reserved index mode (full extension word, bits 2-0 = 4) and on
FMOVE of a control register with reserved bits set. The model took a memory indirection and line F, the core and the AP68040 ignore the bits. Nothing documents either; the model follows the core now. Not a matter of `X080`.

**Red first and planted faults.** The programs were green on the core at once, so the faults show what they see: 22 of 22 found, each in a copy (12 with `X080=1`: a rule missing or too wide; 10 with `X080=0`: a rule that leaks into
the 68040), every program at least twice. The runner: DBcc.L counting 16 bits (5,525 mismatches in the slice as before, 76 rounds wrong: a count alone does not see it), MOVEH treated as MOVES, ORI to SR too wide: 3 of 3 found.

**FPU corpus.** 56 slices of FILLG differ since T036: a double in Dn as source, and FMOVE.D FPn,Dn. They are the 68080's (section 3.3), but no row named them: **C15 does now; Paul may want to look at it.** They are in `tb/x080_slices.txt`.

**For later tasks**
- T019: the 39 `buserr_insn` slices that fail with `X080=1` are in the list: AE Bcc.B and DBcc.W C7, MOVES C15, MOVE16 C21. It is the place for the whole corpus on one tree.
- Everybody: `tb/run_cputest.py` with `X080=1` needs no manual comparison any more. The model alone gives a new list in a quarter of an hour (command in `x080_slices.txt`); `--shard K/N`, `--skip-log`.
- The whole run took about 900 processor minutes here, not two hours with 6 cores: the groups AE, Basic and Default are 95% of the rounds.

**Not checked:** the whole corpus on one tree (above); `X080=0` beyond the 33 slices here (T023 ran 234); two pipes; the corpus unsampled; FBASIC, FINT and FPACK with this runner (T036 ran them); the lists with `FINT_HW=1`.
