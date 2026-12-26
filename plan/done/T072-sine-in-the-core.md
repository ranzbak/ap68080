# T072 FSIN, FCOS, FSINCOS and FTAN in the core: a microprogram and tables in block RAM

## Goal

These instructions run in the core, on the FPU's own adder and multiplier, with a program and a table in block RAM: right to about a unit of a double, without 68040.library and without a trap. Decision by Paul, 2026-12-25: "blockram + luts for sine and cosine, not 68040 patching please".

## Needs

T026, T027 (causes, bench), T071 (methods for 53 bits), T035 (merge it in when it is in main)

## Reads

- `plan/done/T027*`, `plan/done/T071*`, `plan/ideas/I201*`, `doc/ISA.md` C1, C3, section 5, `doc/ARCHITECTURE.md` (microcode, section 9), `doc/BUDGET.md`, `doc/TRAPS.md`

## Files to create or change

- `rtl/`: the FPU and its interface or the existing microcode sequencer (decide with numbers), a ROM file made by a script in `tools/`
- the reference model, so that lock step and the random programs stay exact
- `sw/fpacc`: a run without the library
- parameter `FTRANS_HW`: 0 = trap as a 68040 (vector 11, today's behaviour, bit for bit), 1 = in the core; the default is 1 in the image once the gate passes

## Tests to write first

- a directed test (values, quadrants, zero signs, denormals, infinity, NaN, FPSR bytes, FPCR rounding and precision, every addressing mode's operand path, interrupt and trace during the calculation)
- `sw/fpacc` for these functions with `FTRANS_HW=1`: fails before

## Acceptance

- FSIN, FCOS, both results of FSINCOS: at most 1.5 units of a double against the true value for |x| < 2^20 where the result is not next to zero; next to multiples of pi/2 no worse than a real 68040 (T027's figures at 64 bits). FTAN at most 3. Larger arguments: a result between -1 and 1, no hang, no worse than a 68040.
- `FTRANS_HW=0`: whole test set and lock step as before. `FTRANS_HW=1`: the same, less the tests that expect the trap (listed).
- An interrupt waits no longer than the longest instruction today, or the calculation is dropped and starts again.
- Cost out of context: at most 1,000 LUTs and 4 block RAMs more; at most 9 LUT levels on every new path.
- Clocks of one FSIN, FCOS, FSINCOS, FTAN measured, against 2,489 through the library.

## If the gate fails

Over the LUTs or the clock: the numbers go to Paul, `FTRANS_HW=0` ships.

## Second step, only when the first one is done

What T027 found wrong beside the trigonometry is wrong again without T071: FTENTOX from x = 256, FLOGN, FLOG10, FLOG2 a little below 1 (9 to 18 units), packed output (last digit). If program and tables fit into the same block RAMs, say what the exponentials and logarithms cost, in LUTs, block RAM and clocks; for packed output say what is possible. A proposal, nothing built.

## Plan

1. **Method**, tried in Python with 53-bit steps, then in the reference model: `tools/ftrans.py` (its head describes it). x times 1/(2 pi) by Payne and Hanek for
   every size of argument (exact products of 24-bit parts; a row of constants for every 16 exponents), 128 table angles a quadrant with 24 + 53 bits each,
   two terms of the series, the result as an unevaluated sum of two registers that the last operation adds in the user's rounding. No branch in the programs.
2. **Where the program runs: a sequencer inside the FPU unit**, not the core's microcode.

   | | in `ap68080_fpu.sv` | `useq` |
   |---|---|---|
   | Exactness | the state machine keeps the instruction as it does FDIV: committed or released, nothing visible until the end; interrupt, trace, bus error need nothing | working registers that are saved nowhere: every uop could be interrupted; restart, and proof that it ends |
   | Instructions behind | integer code goes on (T029), as behind FDIV | the pipeline is full for 100 clocks |
   | Interrupts | as with FDIV: integer code at once, the handler's FSAVE waits for the end (at most 230 clocks: FTAN) | wait or drop |
   | Speed | one operation a clock, scheduled by the script | an FPU uop needs the issue rules, no working registers in FP0 to FP7 |
   | LUTs | counter, address of two ROMs, wider register addresses; constants enter through the write port, which has the multiplexer already | about the same, and constants must pass the operand path |
   | Critical paths | none of the named ones | `uw_raw`, the worst of the core |
3. The registers are the FPU's LUT RAM (32 deep in the same LUTs, 8 used today). Scheduling, forwarding and register allocation are done by the script, no interlock.
4. Special operands, tiny ones (below 2^-63), rounding, range, FPSR and frames in the state machine that is there. What the library leaves was read from it in the model
   (`build/proto`, not kept): INEX2 always for a finite argument that is not 0, written registers with INEX2 enabled, unchanged ones with OPERR or SNAN enabled.
5. Tests: `t_ftrans` (directed), `t_ftrans_dep` in lock step, T035's random programs, `sw/fpacc` on the RTL, planted faults, then the sets with `FTRANS_HW` = 0 and 1.

## Progress

- 2026-12-26: method and model. `tools/fpacc_ref.py run --hw --n 4000` (model): FSIN, FCOS, FSINCOS at most 0.54 units, FTAN 1.7, for all doubles to 2^1023;
  next to multiples of pi/2 6e4 units (a 68040: 6e14).

- 2026-12-26: RTL (`ap68080_ftrans.sv`, states `S_T0` and `S_TU`), right at the first run of `sw/fpacc`. Then found by the tests, each fixed: an unnormal operand looped for ever (`t_ftrans`); the model took
  the sine's underflow for FCOS of a tiny operand (`t_ftrans_dep`); an unnormal operand was rounded to 24 bits first when the FPCR said single precision (T035's random programs, 4 of 267 seeds).
- 2026-12-26: main merged (T043). `$F2E8` bits 5 and 6 are its PCR mode, so bit 7 says FTRANS_HW.
- 2026-12-26: random seed 377: a denormal from memory that is all below the 53 bits kept was 0 for the model and not for the core. Now tiny in both, with INEX2 and UNFL; `t_ftrans` has raw operands
  from memory in every mode and precision, and found the largest numbers, which rounding makes 2^16384 (infinity in the model).

## Result

The core has them: `FTRANS_HW=1`, off by default until `syn/gate_t072.sh` has run. All figures below are from simulation and yosys; **no Vivado run yet**.

| Acceptance | Command | Result |
|---|---|---|
| Accuracy | `sw/fpacc/run.sh` with `SIM=` (29,024 calls on the core; 200 for each group again on the final code), `tools/fpacc_ref.py run --hw --n 4000` (model) | PASS, core = model bit for bit. FSIN, FCOS, FSINCOS 0.54 units (limit 1.5), FTAN 1.7 (3), also for arguments up to 2^1023; next to k pi/2 6.3e4 (a 68040: 6e14) |
| Directed test | `t_ftrans` (1,120 rows, formats, modes, enabled exceptions, interrupt at every point), `t_ftrans_dep`, in lock step; 9 planted faults | LOCK PASS; 9 of 9 found by `t_ftrans` |
| `FTRANS_HW=0` as before | `tb/run_tests.sh`, four port modes, against main's core | clock for clock the same in all four modes (at efe5aff); final code with `+wait=rand` against main at b905a77: the same, ALL PASSED |
| `FTRANS_HW=1`, whole set | `tb/run_tests.sh` `+wait=rand` (final code: the FPU set) | ALL PASSED, no test left out: six used FSIN as the instruction that traps and have FATAN now (`t_fpu`, `t_fpu_frames`, `t_fpu_late`, `t_fpu_null`, `t_fmove_dn`, `t_fbsun`) |
| Lock step, all programs | as `tb/run_lock.sh` | `FTRANS_HW=1`: 159 of 163 in step; 0: 159 of 163. Not in step, as on main: the four with MOVE16 (AMMX) `$0ED8` (VERIFICATION.md) |
| Random programs with the four | `tb/run_rand.sh`, `FTRANS_HW=1`, X=11, seeds 1 to 400; X=00 (no 68080 part, no FINT), 60 seeds | RAND PASS on the final code, both (found two defects before that, see Progress) |
| Interrupt | `t_ftrans_dep +irq=rand`, worst wait | 2 seeds: 660 clocks to the handler's first operation (`t_fpu_dep`, without them: 674). The program itself holds up FPU instructions and FSAVE only: 234 for FTAN; the longest today is CPUSHA/CINVA, 549 |
| LUTs, block RAM | yosys, FPU alone, against main | `FTRANS_HW=1`: +281 LUTs (6,092 to 6,373; other netlists of the same code gave up to +381), +152 FF, 3 RAMB36, no DSP. 0: the same flip-flops, LUTs +27 (yosys's noise; the logic is gated) |
| LUT levels | yosys | new paths at most 5; `din` to `p1_ae` 8 or 9 with the netlist (main: 8), the limit is 9 |
| ROMs | yosys, `syn/quartus` map | RAMB36E1 x 3; M10K, 35 ALUTs, 132 registers |
| Clocks | `sw/fpacc` | FSIN, FCOS 157 (above 2^17: 197), FSINCOS 184 (224), FTAN 234 (274), special and tiny operands 45 to 55; the library 2,489 |

**Paths that got longer** (each by a term or a multiplexer input): the FP register file's read addresses (program or instruction) and with them P1; `din` to `p1_ae`; operand select of `p1_a*`, `p1_b*`; the register file's write
data and address (`pend_wd`, `pend_wa`: the constants); the rounding mode (`rm_q` instead of FPCR); next state (`fst`), `p1_sgl`, FPSR; the constant ROM's address from `p1_ae`. None of the core's named critical paths.

**For the gate and after it.** `FTRANS_HW=1` as default: the parameter in `rtl/ap68080_pkg.sv`, the FPU's ceiling and 3 more RAMB36 in `syn/budget.json` with `doc/BUDGET.md`. `tools/rand/gen.py` has the four since main was
merged in; `DEFS="+define+FTRANS_HW=1" tb/run_rand.sh` runs them in the core, without it they trap.

**Not checked**: timing and area in Vivado, the board, PIPES=2 (nothing assumes one pipe: the unit sees one FPU instruction at a time), programs that use the library's own trap for these on a real system (packed operands still take it).
A denormal or unnormal operand is rounded to 53 bits where it stands, as every operand from memory, not after normalising: the bits it loses are more than a number's that is normalised.

**Second step, a proposal (nothing built; all numbers E, from the word counts of the four programs here).** The present ROMs are full: 4 x 256 words of program (103 to 163 used of each, no room for whole programs), all 1,024 words of
constants. A second pair of the same size is 3 more block RAMs (6 in all, two over this task's limit; T047's 128 KB D-cache would then not fit).

| Group | Method | LUTs | Block RAM | Clocks |
|---|---|---:|---:|---:|
| FETOX, FTWOTOX, FTENTOX (FETOXM1 with a second path near 0) | x log2(b) = k + n/128 + f from exact 24-bit products, 2^(n/128) as 24 + 53 bits from a table, three to four terms, then k added to the exponent | 120 to 200: an integer from the pipeline added to the result's exponent, overflow and underflow before the start, FPSR | with the next row 3 | 120 to 150 |
| FLOGN, FLOG10, FLOG2 (FLOGNP1: 1 + x as two registers) | x = 2^k m, 1/c and log c from a table of 128, r = m/c - 1 exact in two products, k log 2 + log c + series as hi + lo; next to 1 the two parts cancel, so c = 1 there | 120 to 200: the exponent as a number, the table's index from the operand, DZ and OPERR | | 140 to 180 |
| Packed output | 17 digits need 10^n as a sum of two registers up to n = 4,932, a product of 106 bits, an integer of 57 bits and its digits, and the k factor | 400 to 700 and a microcode sequence | 1 to 2 | 300 to 500 |

The first two are worth it only if a program is found that needs their speed: FixFPSP (T071) brings FTENTOX and the logarithms to 3.5 units without a gate. Packed output: leave it to the library, for nothing that must be
fast prints with it. The arcus functions and hyperbolic ones were good on 53 bits (T027) and stay there too.

**Gate on the VM** (26 December, `syn/gate_t072.sh`, de6ad5f): GATE T072 PASS, LOG CLEAN. +200 LUTs (24,606 to 24,806), +3.0 block RAMs. Alone at 7.315 ns WNS +0.317 without
and +0.190 with it; in the full device (13 filler blocks, 57,063 LUTs) +0.040 at 7.815 ns, 1.04 ns left at 8.815. `din` -> `p1_ae` is not among the worst paths.
`DEFS="+define+FTRANS_HW=1" tb/run_tests.sh` in all four modes on de6ad5f: 661 PASS, ALL PASSED (`t_fpmove_clk` waits for T068).
**`FTRANS_HW` is 1 by default now**, in the package, the benches and the pair of `syn/sim`; `tb_cputest` keeps 0 (the corpus is a 68040's). After that: LINT PASS; smoke, `t_fbsun`,
`t_fpu`, `t_ftrans`, `t_pcr` PASS; `X=11 tb/run_rand.sh 1 60` RAND PASS. Open: two pipes, the board, the netlist.
