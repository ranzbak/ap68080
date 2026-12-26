# T035 Random programs, differentials, coverage

## Goal

Random programs in lock-step with the model find what directed tests cannot; coverage shows what was never exercised.

## Needs

T019, T033

## Reads

- `doc/VERIFICATION.md` sections 3, 5
- `tools/dualrand/gen.py`
- `study/README.md` (instruction mix of the traces)

## Files to create or change

- `tools/rand/gen.py`, `tb/run_rand.sh [first seed] [count]`, `tb/cov_points.txt`, `tb/cov_check.py`

## Tests to write first

- Before the first real run: `tb/run_rand.sh 1 20` with one mutant of T034's list applied by hand must fail within 20 seeds

## Acceptance

```
tb/run_rand.sh 1 200                      # local: LOCK PASS for all
tb/cov_check.py                           # every point of tb/cov_points.txt hit; the ones not hit are listed and fail the gate
```
On the VM: `tb/run_rand.sh 1 10000` and the differentials `FUSE=0/1`, caches on/off (and `PIPES=1/2` once T060 exists).

## If the gate fails

A failing seed is kept as `tb/asm/rand_<seed>.s` and becomes a directed test with the fix.

## Plan

2026-12-25.

1. `tools/rand/frame.s`: vectors, handlers, tables, once for all programs. A trap whose stacked PC is the instruction's own is left over the
   instruction: a table has the length of every one, so any instruction may stand anywhere, whatever the options and the mode are.
2. `tools/rand/gen.py <seed>`: the instructions come from the rows of `tools/isa.py`, the 68080's from `gen_x080_rnd.py`'s functions, FPU and AMMX
   from their field lists; groups around them: loops, calls, forward branches, stores into the code ahead, bad addresses, SR, CACR, DTT, RTE,
   fresh pointers. Address registers A0-A3 only drift, so nothing needs tracking. `--drop` leaves groups out (to make a failing seed small).
3. `tb/run_rand.sh`: seeds in lock step, the options and the port mode by the seed; memory compared at the end.
4. Mutants in copies before the first real run, then triage.
5. Coverage: a tap in the bench; `tb/cov_check.py` over the logs of a run.

## Progress

(dated lines, only added to)

- 2026-12-25: generator, runner, final memory compare; the first seeds found defects on all three sides (list in Result).
- 2026-12-25: coverage tap and `tb/cov_check.py`; two mutant series; two changes of rtl/ (BSUN, a protected second half).
- 2026-12-25: `main` merged (T019, T051, the store buffer index). First long run on the VM (1466 seeds of the generator at 34cc4d5): 9 real
  failures. One defect of the core (a double fault that was none), one of the model (a dropped dirty line written back at a reset), two holes of
  the generator (pointers that became small numbers), and four programs that only needed more than 3 million clocks. Second start (819 seeds):
  two more, both the model's or the comparison's (FMOVEM.X in an access error). Third (2276 seeds): one more, the model's (FPSR).
- 2026-12-25: the interrupts' own random numbers from T050; run_rand.sh no longer builds a simulator when another one is given. Last start on the VM.
- 2026-12-25: that run's first two failures, seeds 4388 (model) and 4855 (comparison), fixed with directed tests while it went on; the core did not change.
- 2026-12-25: `main` merged again (T050, T027, T071); the 10,000 seeds once more on the VM with the fixed model.
- 2026-12-26: `main` merged (T043); the local checks repeated on it.

## Result

Commits d81f2e8, 34cc4d5, 86bedc6, 1b9c1fa, 6cabb54, 649be03, 243a0c7 (T050's random numbers for the interrupts, cherry-picked), 3531eb5, f95de75, 3db92de, on branch t035.
All results of random programs are from after 243a0c7, on the core with the three changes below; which model a run on the VM had is in the table.

| Command | Result |
|---|---|
| `COV=1 tb/run_rand.sh 1 200` (this PC, JOBS=2, 3.5 minutes) | 200 seeds in step, 0 failed, 819,492 instructions, 35,281,794 clocks, RAND PASS (with T043 merged) |
| `tb/cov_check.py` | 552 of 552 points hit |
| VM: `tb/run_rand.sh 1 10000` | first run, model of 3531eb5: 9,995 in step, 5 failed (4388, 4855, 6389, 7149, 8577; 42,566,665 instructions), RAND FAIL. All five are the two defects fixed in f95de75 and 3db92de and pass with them. Second run, the branch with T050 merged (291e8f5), stopped before the VM's end: 9,402 in step (seeds 1 to 9403 without one that still ran), 0 failed, 39,981,196 instructions, 1,871,741,937 clocks; seeds 9404 to 10000 not repeated |
| VM: `GEN="--caches 0" tb/run_rand.sh 20001 1500` | 1,499 in step, 1 failed (20401, the defect of f95de75; passes with it), RAND FAIL |
| VM: `GEN="--caches 1" tb/run_rand.sh 20001 1500` (the same programs, caches on) | 1,498 in step, 2 failed (20401, and 20483, the defect of 3db92de; both pass with the fixes), RAND FAIL; not repeated as a whole |
| `tb/run_tests.sh` | ALL PASSED (t_fpmove_clk WAITS for T068, as on main) |
| `DEFS="+define+X080=0 +define+FINT_HW=0" tb/run_tests.sh` | ALL PASSED (the same one waits); before T043 was merged |
| `ref/run_ref.sh all`; `make -C ref test` | 166 passed, 8 stop at a known difference, 0 failed; 1535 tests, 0 failed |
| `tb/run_lock.sh` t_fpexc t_fpiar_cc t_fpu t_fpu_dep t_ttmode t_berr t_x080_rnd t_fbsun t_wpframe t_berr_two t_cache2 t_smc_near t_xinv t_movem t_sbyoung t_pcr t_cpushcode t_cpushpatch, `+wait=rand` | LOCK PASS each |
| `tb/lint.sh`; `tb/run_unit.sh useq`, `backend` | LINT PASS; PASS |

`FUSE=0/1`: not run, the core has no fusing yet. `PIPES=2`: `DEFS="+define+PIPES=2" tb/run_rand.sh ...` once T060 exists; the comparison of the wide and
FP writes in `tb/lock_tap.sv` and the unit points of `tb/cov_tap.sv` are under `PIPES == 1` and need the second pipe's names.

**Defects of the core** (rtl/ changed, the corpus run of T019 started without it):

1. `rtl/ap68040_fpif.sv`: FScc and FDBcc that take BSUN (vector 48) had written their destination, the counter or memory. The exception is a
   pre-instruction one. `t_fbsun`.
2. `rtl/ap68080_dcache.sv`: a read-modify-write or a store over a line end whose second half DTT protects read or filled that half all the same; without memory there
   the bus error hid the protection. `t_wpframe` 10, 11.
3. `rtl/ap68080_commit.sv`: a store over a line end with no memory on either side gives two bus errors. If the first came in the very clock between the last
   check for pending stores and the choice of the exception (an interrupt, a changed instruction cache), the second counted as an error in the processing of the first:
   the core halted. `t_berr_two`; random seeds 588, 814, 922.

**Defects of the model** (ref/): a pending FP exception comes before the illegal and line F vectors; SSW.TM of MOVES with FC 0, 3, 4, 7; the frame of a MOVE16 store; protection
before the read of an operand that is written too, and before the FPU store's own exceptions, and before BSUN of an FScc to memory (`t_wpframe` 13, seed 4388); a dirty line that MOVE16 or CINV had dropped was written back at a RESET (`t_cache2` 30);
the fault address of FMOVEM.X to -(An); FPSR behind an unimplemented instruction with an impossible operand (`t_fbsun` 9: no manual says it; the model
now does what the core does, which passes the corpus). **Of the comparison:** forwarding from stores that failed; undefined frame bytes; FMOVEM.X that loads a register and then ends in an access
error (the core keeps the register, RTE loads it again: doc/ISA.md 4.1);
the same for MOVEM and MOVE2 that an earlier store's bus error stops (`t_berr_two` 301 to 305, seed 4855).

**Planted faults** (copies, 20 seeds each, `X=11`):

| Fault | Seeds that fail |
|---|---|
| address update not forwarded to an operand (exec) | 20 |
| store over a line end: second half with the first's rotation (dcache) | 20 |
| ADDX, SUBX: Z not sticky (alu) | 15 |
| predicted return address not checked (exec) | 11 |
| FPU: round to minus infinity without the sticky bit | 9 |
| AMMX: saturation of subtraction | 9 |
| WB1S without its size (exception frame) | 4 |
| late result not forwarded to the index (agen) | 3 |
| trace frame with the next PC as its address; no trace behind TRAP #n (commit) | 20 each |
| defect 1 put back | 2 (0 before the generator made BSUN more often) |
| a store over a line end into code of the second line only (dcache) | **0**: `t_smc_near` 1011 finds it. In a random program the line in front of code is always code too |
| trace frame's address from `x_ipc` instead of `tr_pc` | 0, believed equal: in one pipe both are the same instruction. T060 must look at it again |

**Coverage.** Not in the list of points because nothing can reach them: two rows of `tools/isa.py` that are always illegal, vectors 24 and 57 to 63 (nothing raises them), a fused pair, the second pipe. One point
(a push whose write fails) needs the bench's help and comes from `t_berr`, which `COV=1` runs with the seeds. The seeds that failed are not kept as `tb/asm/rand_<seed>.s`: each became
a directed test with numbers (named above); the generator has changed since, so a seed number alone means nothing.

**Not checked:** time (a program that is only slow passes), the corpus with the three changes of rtl/, timing. Longer paths: fpif's condition to `dkill` and `st_kill`; `np` (a flop and one LUT) into
`miss3`, `ev3`, `fl3`, `c3` of the data cache; `st_busy` into `x_add`, `x_un` and `sx` of commit. `syn/gate_t019.sh` measures them unchanged.

**After the merge into main** (26 December): `tb/run_rand.sh 9000 1001` on the VM on 7b38484 (with T043 and T062f): 1,001 seeds in step, 0 failed, 4,291,188 instructions,
196,326,345 clocks, RAND PASS. With the second run (9,402 seeds, 0 failed; its log read again) every seed from 1 to 10,000 has passed since the last fix of model and
comparison, on two states of the RTL. The directed set, the core fit and the netlist of 107cd78 run beside this; the sampled corpus with the three changes of rtl/ is open.
