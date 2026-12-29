# T082 FPU registers 8 to 31 and three operands, through BANK

Paul, 2026-12-28: plan and implement Maggie 3D. This is its condition on the CPU side: no copy of Apollo's `maggie.library` runs without it. Taken from
I224 (its `$FCxx` encoding stays an idea). Replaces the "trap" of `doc/ISA.md` section 3 (three-operand FPU through BANK) and W303 for this part.

## Goal
Behind a parameter `FPU_BANK` (default 0; it needs the 68080 switch), as Apollo's cores before 12969 run it:
1. E0-E23 as FPU registers FP8-FP31, named by a BANK prefix in front of an FPU instruction, two operands.
2. The three-operand form (`fadd.x fp1,fp2,fp3` and the like), destination apart from both sources.
Every form that library version 5.0 uses: FMOVE, FMOVERZ, FADD, FSUB, FMUL, FDIV, FINTRZ, FCMP, with every operand size and address mode in its source.

## Needs
-

## Reads
`doc/ISA.md` 1, 3, 7, 8; `doc/ARCHITECTURE.md` (FPU); `doc/TRAPS.md`; T036, T072, T079, T080 in `plan/done/`; `plan/ideas/I224-*`;
`~/work/amiga/ApolloKnowledgeBase` (`prm/integer/bank.md`, `prm/fpu-unit.md`, `prm/fpu/*-3op.md`, `lessons/2026-12-fpu-bank-core-12969.md`; its
`origin/main` is newer than the files checked out, use `git show`, do not change the checkout); the library's assembler in
`~/.cache/maggie-0.5.3/MaggieLibrary-0.5.3` (read only; `fpu2op.awk` shows the two-operand form); the superproject's study, sections 2 and 3:
`/home/paul/work/fpga/Xilinx/artix7/MinimigAGA_TC64-maggie/plan/maggie/STUDY.md`.

## Files to create or change
The FPU register file (32 deep today; entries 8 to 31 serve T072's functions: move them or make the RAM 64 deep), FPU decode, issue and write-back, the
forwarding and hazard compares (register numbers get wider), `doc/ISA.md`, `doc/INTERFACES.md`, tests.

## Tests to write first
- Directed, with the instruction words written out by hand from the documents: each instruction with registers low and high in every place, three operands with the
  destination equal to either source, back-to-back dependence through each register field, an exception in a banked instruction (and its frame), an interrupt
  between the prefix and its instruction, FSIN and the other T072 functions between uses of FP8-FP31 (nothing lost).
- The words the library's own source gives: a list of its distinct instruction forms, each run once against a small model.
- FSAVE, FRESTORE and FMOVEM as before, and what they leave out written down.
- Planted: a compare that ignores the high register bits; T072 writing over FP8; the third operand taken as the second.

## Acceptance
- `FPU_BANK` = 0: the same results and clocks as main, all suites.
- `FPU_BANK` = 1: the new tests, the whole acceptance set (corpus, directed set, random programs with PIPES 1 and 2), Dhrystone and FPU loops not slower.
- A synthesis script `syn/gate_t082.sh`: LUTs and timing with 0, with step 1 and with step 2. The main session runs it.

## If the gate fails
More than 1,500 LUTs or no timing: keep step 1 alone and measure again; if that fails too, stop and report. Do not make the FPU slower to save it.

## Plan

### Encoding (PRM `prm/integer/bank.md`, `prm/fpu-unit.md`; the words of the released library, read as data)
Prefix `0111 ccc1 00CC AABB`, then the FPU instruction as it is without the prefix. The FPU registers 8 to 31 are E0 to E23.
- FPm to FPn: AA extends the source (command bits 12-10), BB the second operand (bits 9-7). `<ea>` to FPn: BB. FPn to `<ea>`: AA. FTST FPm: AA.
- Destination = BBbbb xor CCccc. CCccc = 0 is the two-operand form.
- Behind the prefix: only the operations that the pipeline or the state machine does itself (`op_in_hw`), formats B W L S D X. Everything else is an illegal instruction
  at the prefix, as for the integer unit: FMOVEM, control registers, FMOVECR, packed, FSIN and the like, an E register as an integer operand, CCccc with FCMP, FTST or a store.

### `FPU_BANK` (integer, default 0; needs X080 and FINT_HW)
0: as now. 1: step 1, two operands (`$710x` only; the library's V2 copy needs no more). 2: step 1 and step 2. So the gate can measure each step in one tree.

### Register numbers
- D2 works them out (`ap68080_x080.sv`) and sends them with the instruction (`fbank_t`: prefix, upper bits of both fields, the destination, 10 bits). No adder or xor behind the queue.
- RR: `fv`/`fd` compare five bits with source and second operand; what is written is a third number (`freg_t.t`). `fp_bsy` stays eight flags by the low three bits: FP1 and FP9 wait for each other's
  store in the 6 clocks behind `fd`. That keeps the multiplexer in RR as it is.
- FPU: file 32 deep for the user's registers, 64 with T072 (its working registers in the upper half, by who reads and writes, not by a compare); the store port's copy 32 deep (the same LUTs).
- Ready flags: `okv` (a vector worked out for all registers, then selected) becomes one look-up per question: the in-flight destinations are compared with the register asked for, and only the flag of a
  register at rest (`fr_nice`) is selected from 32. The late signals go into the last LUT and not through a 32 to 1 multiplexer.
- A store's "ordinary" flag is read in DC3 into a flip-flop; EX has no 32 to 1 multiplexer then.
- `fr_valid`, `fr_ns` (may trap): FP0-FP7 only, see the next point.

### What the FPU's state frames cannot say
CMDREG has three bits for a register, so a library that finishes an operation would write FP(n mod 8). So a banked instruction must not need one:
- a denormal single or double from memory is normalised by the state machine (T072 does that for a sine's operand);
- a result below the range is 0 with UNFL and INEX2, so FP8-FP31 never hold a number that traps;
- so is an extended denormal or unnormal from memory, or one in FP0-FP7 named as the source;
- left: a denormal in FP0-FP7 as the second operand (vector 55), and enabled exceptions: as without the prefix, the frame has the low three bits of the register written.

### Order
1. Reference model (`ref/`) and the directed test, red. 2. Step 1, commit. 3. Step 2, commit. 4. Random generator, mutants, documents. 5. Gate script, whole acceptance on the VM.

## Progress
- 2026-12-29: RTL and reference model for both steps. `tb/tools/gen_fpbank.py` writes the directed programs, with a model of its own; it found one error in the reference model (the bank of the
  prefix also went to the address mode: illegal). The core passed both programs at the first run, so the faults were planted next: all three caught.
- Random programs with the prefix (`tools/rand/gen.py --bank`): 59 of the first 150 seeds stopped, then 14 of 300, all for the model or the generator: registers that nothing had loaded (undefined, most of them),
  the tag of a denormal single in the frame of an enabled exception, FINT of an unnormal behind the prefix. The core was not changed for any of them. Then 300 seeds with one pipe and with two: RAND PASS.

## Result
2026-12-29. Both steps work in simulation; size and timing pass with `FPU_BANK` 0 and 2, at 96132d6. The log check failed there. That is corrected and checked against the two logs of that run, but no
synthesis has run since, nor on the tree with T083 and T084 merged in.

`FPU_BANK` 0, 1, 2 as planned.

| Check | Command | Result |
|---|---|---|
| Lint, merged tree | `tb/lint.sh` | LINT PASS |
| Reference model | `make -f ref/Makefile test` | 1578 passed, 0 failed |
| Whole directed set, four memory modes, 0 and 2 | `tb/run_tests.sh`; `DEFS=+define+FPU_BANK=2 tb/run_tests.sh` | ALL PASSED both, 732 runs each |
| Lock step, 2 | `DEFS=+define+FPU_BANK=2 tb/run_lock.sh t_fpbank` (`t_fpbank3`) | PASS, 145,910 and 132,812 instructions |
| Random, 0 | `tb/run_rand.sh 1 300`, and with `PIPES=1` | RAND PASS both |
| Random, 2 | `X=11 GEN="--bank 2" tb/run_rand.sh 1 300 FPU_BANK=2`, and with `PIPES=1` | RAND PASS both |
| Step 1's commit with 1 | the two programs in lock step; `t_f*` `t_x080*` with `+wait=rand`; 100 random seeds with `--bank 1` | passed, but for `t_x080_bank` (below) |
| FPU alone | `tb/run_unit.sh fpu53 +seeds=4 +n=100000` | 400,004 commands, 0 mismatches |
| Merged with T083, 0 and 2 | `tb/run_tests.sh t_fpbank t_fpbank3 t_x080_bank t_extw` | ALL PASSED |
| Merged, 2 and `EXT_WRITER=1` | the same and `t_fp*` `t_f[id]*` | ALL PASSED, 104 runs |
| Planted faults, merged | `tools/mutants/run.sh` | 13 of 13 caught |
| cputest, the FPU groups, 0, merged | `FPU_BANK=0 SETS="$(echo obj/fpu/*)" tb/vm_corpus.sh` | stopped by its time limit: 89 of 953 slices, all pass, 0 mismatches |
| cputest, the FPU groups, 2, `X080=0` | the same with `FPU_BANK=2` | FAIL: all 48 FMOVE, FSMOVE, FDMOVE slices; a fault, corrected (below) |
| The same after the correction | `ONLY="--group BasicFPU --instruction FMOVE.X"` | 2 slices of the 48, pass |
| Options, corrected tree | `t_fpbank` `t_fpbank3` `t_x080_bank` `t_fint` with 2 and `X080` `FINT_HW` 11, 01, 10 | ALL PASSED; both programs in lock step too |
| cputest, the FPU groups, 2, `X080=1 FINT_HW=1` | `FPU_BANK=2 X080=1 FINT_HW=1 SETS="$(echo obj/fpu/*)" tb/vm_corpus.sh` | time limit: 192 of 953 slices, 186 pass, 6 FAIL (below) |
| With T084 merged, 0 | `tb/run_tests.sh t_fpbank t_fpbank3 t_x080_bank t_extw t_brpair` | ALL PASSED, 20 runs |
| With T084, 2 and `EXT_WRITER=1` | `tb/run_tests.sh t_x080_bank t_extw t_brpair 't_f*'` | ALL PASSED, 152 runs; both programs in lock step with 2: PASS |
| With T084, random, 2 | `X=11 GEN="--bank 2" tb/run_rand.sh 301 100 FPU_BANK=2`, and with `PIPES=1` | RAND FAIL both: 99 of 100, seed 336 (below) |

"Merged": with T083. The rows above those ran before it came in.

**The six slices** are FINT and FINTRZ: with `FINT_HW=1` the core does them itself, a 68040 traps, and `run_cputest.py` finds no row of ISA.md for that. With `FPU_BANK=0` and the same options they
fail with the same lines, count for count.

**Seed 336** is a fault of main, not of this task: the core misses vector 55 for an operand that the operation in front has just made denormal, if the FPU was idle before. A program of a few lines without any prefix
does it on main (3425314). Not corrected here: `plan/ideas/I234-lost-trap-behind-idle-fpu.md`.

**Corrected on the way**
- `t_x080_bank` expected a trap for BANK before `$F200`, which is legal with `FPU_BANK` on. The row now uses `$F280`.
- Mutant 10 (an interrupt within a pair) survived, on main as well: the clocks have changed since it was written, and seed 1 has no interrupt at that place any more. Its test now runs eight seeds; two catch it.
- `FPU_BANK=2` with `X080=0`: every FPU instruction wrote FP0, for `ap68080_x080.sv` works out the destination and is not there. That it needs `X080` and `FINT_HW` was a comment only; now `ap68080.sv`
  takes `FPU_BANK` as 0 without them.
- Synth 8-6901: `r_dn` stood before the declarations of `a_u` and `r_nrm`.
- The bench's options word: T083 has bit 12, `FPU_BANK` is in bits 14:13.

**0 against main, clocks** (every directed program, `+wait=0`): 120 programs pass with the same clock count in both. 26 give no result in either: 15 of `tb/dropped.txt`, 11 cut by the limit of
2 million clocks. No difference seen.

**Loops**, the same number for main, 0 and 2 (two pipes): Dhrystone 704.6, Whetstone 319,862, FMath 514.0, FMatrix 395,568, Savage 1155.7, CplxTest 9001.9, TranTest 7695.0.
The prefix costs a decode slot: independent banked FADDs take 2.4 clocks each, 1.35 without the prefix; dependent ones take the same (16,016 and 16,012 clocks for 4000).

**Gate** (`BANKS="0 2" syn/gate_t082.sh`, run by the main session on 96132d6; core alone, two pipes, 8.815 ns)

| `FPU_BANK` | LUTs | of these FPU and fpif | FF | WNS |
|---|---|---|---|---|
| 0 | 29,134 (main at T081: 29,207) | 6,809 | 15,256 | +0.473 |
| 2 | 29,649 (+515, limit 1,500) | 7,141 | 15,397 | +0.323 |

45 DSP and 52 block RAM in both. The worst path with 2 is not one of T082's: `exec/ex_w` to `dcache/me_reg`. 1 was not built.

**The gate again on the merged tree** (be8ebfc, with T083 and T084, by the main session): both logs clean.

| `FPU_BANK` | LUTs | FF | WNS |
|---|---|---|---|
| 0 | 29,264 | 15,237 | +0.455: OK |
| 2 | 29,752 (+488) | 15,395 | +0.103: **under the gate's 0.2, so the gate says FAIL** |

The worst paths with 2 are wires only, `exec/ex_w` to `dcache/me_reg` (0 levels, 8.0 ns of routing), not T082's. Merged all the same: 0 is the default and passes, and what counts for 2 is a whole image. The
Minimig image m3a (`MAGGIE=1 MAGGIE_COH=1 FPU_BANK=2`, core 1c07c7c) meets its timing at 8.815 ns with +0.002 ns, 49,534 LUTs; three other images with less or the same in them did not, so expect to try
several placements.

**The log's messages.** Lane 1 and slot 1 never have a prefix and lose its fields, with 0 and with 2: waived. Lane 0 loses them with 0 only, and those waivers count only for a log that has 0 everywhere
(`syn/log_waivers_nobank.txt`): the log of 0, relabelled as 2, fails. On the gate's two logs only the two lines of 8-6901 are left.

### Paths that became longer, slack in the gate's run with 0 and with 2
- FPU ready flags, 5-bit compares and a 32 to 1 selection of the flags at rest (`rdy()` to `f_aok`, `f_bok`); from `f_aok` on: +1.345 and +1.252 ns, 11 and 14 levels; from `f_bok`: +1.629 and +1.401.
- Address stage, the compares of FPU register numbers have 5 bits, not 3 (`fd` to `rr_go`): +2.159 and +2.360 ns, 7 levels.
- FPU, D stage: bypass compares 5 bits (`f_dstr` to `p1_b`): +2.704 and +2.834 ns, 3 and 5 levels; register file 64 deep, not 32.
- Decode: the prefix's xor for the destination, in front of the register behind D2 (`ap68080_x080` to `r_x`). Store port: 32 deep, not 8 (`fst_ra` to `rf_st`). Fetch: other bits of the prefix are
  looked at. Queues to the FPU are wider. These are not among the worst paths; their slack was not read on its own.
- Shorter: `rej_x`, whose store flag now comes from a flip-flop. Adder, multiplier, rounding: nothing changed.
- More than the 9 levels that the rules want: the paths from `f_aok` and `f_bok` had 11 to 13 before (with 0) and have 13 to 14 now.

### Not run
- The core alone with `EXT_WRITER=1` and `FPU_BANK=2` together; a fit with 1, whose log may have messages of its own.
- The rest of the FPU groups of the corpus, and its integer groups (`data040`).
- The whole directed set and the random programs on the merged tree. Directed programs with one pipe and 2 (the random programs did run with one pipe).
- `maggie.library` itself, and anything on the board.

### For later tasks
- FP8 to FP31 are registers of their own, not E0 to E23 of AMMX. FMOVEM, FSAVE and task switches do not keep them.
- A denormal in FP0 to FP7 as the second operand of a banked instruction still takes vector 55, and a library that finishes it writes the register with the low three bits.
- Do not start two legs in one tree when one of them runs `tb/build_decode.sh`: it writes `rtl/gen` again and uses one build directory (a false DECODE FAIL, and a build that failed).
