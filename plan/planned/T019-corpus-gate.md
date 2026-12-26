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
- 16:26 `t_skel` and `t_berr_sweep` used a 68080 instruction each (PADDB, MOVE2): they leave it out when `X080` is 0. `t_dedis` read a counter in memory behind a CLR that still waited in the store buffer: a NOP in front. `t_fpmove_clk` waits for T068 and no longer hides the rest
- 16:48 corpus, first part: 2,616 of 7,745 slices, all PASS but 5 listed ones; 16:50 the second part started with 10 processes
- 16:52 merged main (T040, T046: plan files only)
- 17:42 the sampled corpus is through: CORPUS PASS. The tail had idle cores, for the pieces were unequal: `run_cputest.py --shard` now sorts by length, `vm_corpus.sh` has 1,000 pieces, the longest first
- 17:43 the VM stopped itself (idle at the end of a paid hour). The main session started another and runs the whole corpus there from a copy of this tree; here, locally, the slices that the fix can touch
- 2026-12-26 22:47 the sampled corpus is complete for the core on the board (b9eaefc, `PIPES=2 X080=0 FINT_HW=0`): CORPUS PASS, 7,745 of 7,745 slices, 1,878,049 rounds, 7,722 PASS, 23 XFAIL (all listed, as many as on the model), 0 FP mismatches

## Result

2026-12-25. `X0` is `DEFS="+define+X080=0 +define+FINT_HW=0"`.

| Command | Tree | Result |
|---|---|---|
| `X0 tb/run_tests.sh` | ef24a8b | ALL PASSED: 624 runs; 4 more, all of `t_fpmove_clk`, WAIT for T068. Clocks as on ff9b0bc in every run but `t_dedis`, which got its NOP |
| `tb/run_tests.sh` | ef24a8b | ALL PASSED: 624 runs, the same 4 WAIT |
| `X0`, sampled corpus, `tb/vm_corpus.sh` | 982eaf2 (the RTL of ff9b0bc) | CORPUS PASS: 7,745 of 7,745 slices (6,792 integer, 953 FPU), 1,878,049 rounds; 23 fail, all on `tb/corpus_exceptions.txt` with the listed number of mismatches (its four other slices, BasicFPU arithmetic, are in no corpus on this machine); FP rounds: 0 mismatches between corpus and model where both decide |
| the same, locally, only the 114 slices of the instructions that store with a routine or in several parts (MOVES, MOVEM, CAS, CAS2, TAS, MOVE16, LINK, BFINS, BSR, PACK, UNPK, ADDX and the like, RTE, MOVEC2) | ef24a8b (this task's RTL) | CORPUS PASS: 112 PASS, the two listed MOVEC2 slices; 60,161 rounds. This shows that nothing else changed; the new fault itself is tested by `t_ttmode` only |
| `X0`, whole corpus on the reference model | ef24a8b | 6,769 of 6,792 integer slices, the other 23 the listed ones, 27,014,475 rounds; 953 of 953 FPU slices, 2,800,360 rounds, 1,549,832 of them decided by the corpus. So the lists hold for every round, not only for the sample |
| `tb/run_unit.sh useq X080=0`, `useq`, `fetch`, `backend`, `backend PIPES=2`, `snoop`; `tb/lint.sh`; `make -C ref test` | eb7b830 | PASS, all; 1,534 tests of the model |
| `ref/run_ref.sh all` | eb7b830 | 158 passed, 30 empty, 8 stop at a known difference, 0 failed: REF PASS |
| `tb/run_lock.sh <p> +wait=rand`: `t_reset t_ttmode t_skel t_dedis t_berr_sweep t_region t_overlap t_cache2 t_cmodes t_cas t_move16` | eb7b830 | LOCK PASS, all |
| `syn/gate_t019.sh` | | not run: the main session |

**Planted faults** (X0, in copies):

| Fault | Directed set (8 programs, 4 modes) | Corpus (22 slices of six instructions) |
|---|---|---|
| a store that commits on a flushed path | `t_mix` red in 4 modes, `t_smc_near` in 3; `smoke t_btb t_ea t_early t_integer t_s1fwd` pass | **does not see it** |
| all flags one clock late | all eight red in 4 modes | 22 of 22 red |
| only V one clock late | `t_integer` and `t_mix` red in 4 modes; the other six pass | **does not see it** |

The corpus runs one instruction between two exceptions: it does not replace the directed set and the lock step where the pipeline is concerned.

**Fixed in the core:** a store or CAS whose second part lies in a region that DTT0 or DTT1 protects went through. It faults now, with SSW.MA and the address of the first byte, like the 68040 (manual 8.4.6.2) and the AP68040. A region is 16 MB, so only accesses over such an edge change.
Paths made longer: `dcache/m3.flt` (one more flop, `hwp`, and `part_ok`), `x_ssw` and `t_val` bit 11 of the frame. No new path between stages.

**Defects of earlier tasks, all outside the core:** the model did not write the data cache back in RESET (T013) and cached the code of a device (T024's bench); `tb_useq` did not know T023's mark on MOVE16; `fetch` had too few seeds for its own threshold; three programs were wrong with `X080=0`, see Progress.
**T023's 39 slices** with `X080=1`: all in `tb/x080_slices.txt` with their rows (T031).
**`tb/corpus_exceptions.txt`:** unchanged.

**Open:** MOVE16 (AMMX) at `$0ED8` is a question to the user. **The whole corpus on the core is open: the main session runs it** with `SAMPLE=full` on this RTL, which covers the sample too. It has 29.8 million rounds, 16 times the sample, which took about 750 processor minutes: about 200 processor hours, or 13 to 14 hours with 15 processes. That is more than one VM of 8 hours; `tb/vm_corpus.sh` goes on where it stopped.

From T023 (2026-12-25):
- With `X080=1` (the default) 39 of the 234 `buserr_insn` slices fail: AE Bcc.B 14, DBcc.W 10, MOVES 10, MOVE16 5; all pass with `X080=0`. They are put down to the 68080's forms, which T031 lists; check that each stands there.
- A DTT register's write protection looks at the first line of an access only (T020). Not changed: decide whether it matters.
- `tb/run_unit.sh fetch` fails with its default of 10 seeds for its coverage threshold (299 device blocks of 1,000); `+seeds=60` passes. Lower the threshold or raise the default.

## Gate and image on the VM (main session)

2026-12-25: `syn/gate_t019.sh` on 8713041: **PASS**. `skel_137` WNS +0.249 at 7.315 ns (24,522 LUTs, 46.5 BRAM, 21 DSP); `full_128` +0.238 at 7.815 ns, so 1.24 ns left at 8.815 (T046: 1.46, T036: 1.10). Log clean.
Whole image `b3` (superproject 8898e1bb, core 5cb18fd): 42,792 LUTs, 14,440 slices (91.1 %), 115 BRAM, 66 DSP, WNS **+0.077**, WHS +0.036, every clock met. Worst: the DDR3 scheduler; the core's worst +0.287, `biu/mem_addr` to the SDRAM read buffer of the superproject.

**Open: the whole corpus on the core** (about 200 processor hours), running on the VM from `build/t019d`, in stretches; results in `build/t019d/build/corpus`.

- 26 December 2026, 01:08: the unsampled corpus (`SAMPLE=full`, X080=0, FINT_HW=0, frozen copy `build/t019d`) from 21:30 to its time limit: **246 of 7,745 slices, 1.71 of
  29.8 million rounds, no failure**; CORPUS INCOMPLETE 7499. "FAIL: the corpus decided no FP round" in its log is said of a single piece in which only the model decided;
  0 mismatches between corpus and model. The VM was shared (load 38 on 16 cores): about 22 processor hours for 6 % of the rounds, so nearer 400 processor hours for all than
  the 200 above (rough). Another core starts from the beginning (the results hang on the hash of the sources), so the rest waits for the core that ships.
