# T079 NaN and infinity in the FPU's pipeline

## Goal

FMOVE, FABS, FNEG, FADD, FSUB, FCMP, FTST and FMUL (with their S and D forms) with a quiet NaN or an infinity as operand go through the pipeline like ordinary numbers: one a clock, a dependent one 5 clocks later. Today each takes the state machine, 10 to 12 clocks, one at a time.

## Needs

T068

## Reads

- `plan/ideas/I229-nan-infinity-pipeline.md` (the measurements), `plan/ideas/I210-fast-fdiv-fsqrt.md` (last point: two class bits for each register)
- `doc/ARCHITECTURE.md` section 9: "Speed", "Beside other instructions" (`fp_odd`, `jam`, replay), "Stores beside the pipeline" (`okv`, `st_ok`)
- `plan/done/T068-fpu-moves.md`, `plan/done/T046-image-timing.md` (why the operand test is where it is), `study/README.md` E15 (AIBB FMath)

## Files to create or change

- the FPU and its interface (`tools/rtl_files.sh` names them), `rtl/ap68080_issue.sv` or `rtl/ap68080_agen.sv` only for `fp_odd`
- T080 runs beside this task and has: control registers, integer stores, FMOVEM. Leave those alone.

## Tests to write first

- `tb/run_unit.sh fpu53`: quiet NaN (both signs, payloads), infinity and zero in every pair of operands, mixed with ordinary operations right behind and in front, every precision and rounding mode
- the cases that must keep the old way or must trap as before: signalling NaN, infinity minus infinity, zero times infinity (OPERR), an exception enabled, denormal and unnormal operands; FPSR (condition codes, exception and accrued byte) after each
- two NaN operands: which one the 68040 keeps, as the corpus and the reference model have it
- clocks: a row for NaN and one for infinity in `t_overlap` or `bench_fpu`

## Acceptance

```
tb/tools/sysinfo.py run <hex> <sim>          # MFLOPS loop at most 85 clocks a pass (277 before)
tb/run_unit.sh fpu53 +seeds=20 +n=100000     # PASS, 0 mismatches
tb/run_tests.sh ; tb/run_rand.sh 1 300       # ALL PASSED, RAND PASS, with two pipes and with one
```
FPU corpus 300:24 (FBASIC FILLG FINT FPACK FBASIC2) as before: 0 mismatches. Whetstone, Savage, FMatrix, Dhrystone, xSysInfo: not one clock slower; FMath and the infinity loop of I229: report them.
Size: at most 120 LUTs more for the core. Gate on the VM by the main session: WNS at least +0.2 ns with two pipes.

## If the gate fails

FMOVE, FADD, FSUB, FCMP only; FMUL keeps the old way.

## Plan

1. **No class bits in the registers.** An operation reaches the pipeline only with ordinary operands (exponent $3FC3 to $403B, or zero) or, from now on, with an infinity or a quiet NaN (exponent $7FFF). So in P1 "the two upper
   exponent bits are both set" says that an operand is special, and mantissa bit 51 that it is a NaN: one LUT each, also for a forwarded operand. A signalling NaN does not get in. A zero with an odd exponent
   (FMOVEM can make one) must not get in from a register either.
2. **Who gets in:** `okv` (registers: `pend_nice`, `p4_fok`, `p6_nice_n`; after a reset all registers, they are the default NaN) and `nice_mem` (memory operands). `fp_odd`, `jam` and the replay stay as they are; they see fewer cases.
3. **The way through:** P1 chooses the operand that is the result (both special: the destination, unless only the source is a NaN) and sends it down the adder's far path as a move: other operand 0, no rounding place, not the
   multiplier. Sign: the NaN's own; else as the operation says. FCMP of infinities compares as now, with "both infinite" as equal; a NaN goes through as the result, for the condition codes. P6 makes I and NAN out of the result's bits.
4. **OPERR** (infinity minus infinity, zero times infinity) cannot be told from the flags at issue. It goes through too: with no exception enabled (else nothing is in the pipeline) it cannot trap, only the status and the result
   count: default NaN, OPERR and AIOP, the same as the state machine gives. Exponent bit 15 carries it (no value in the pipeline has it).
5. **Stores:** `st_ok` is `okv`, so a store of NaN or infinity takes the short way of T068 as well; `rf_st` must not round a NaN to single.

Tests: `tb_fpu53` gets a part of the stream where half of the operands are special and FPSR is compared after nearly every operation; `t_fpnan` runs every operation on every pair of a table's values in the core twice, without an
exception enabled and with BSUN enabled (then the state machine does it as before), and compares registers and FPSR; `t_overlap` gets the clocks. Planted faults for each.

## Progress

- 28 December 2026, before the change (22d4327, two pipes): MFLOPS loop 277.1 clocks; `xf.hex` (I229's loops, 200 passes of 8): infinity 21,558 with a divide, 16,079 without, ordinary 8,099.
- `fpu53` with a third of its stream on infinities, NaNs and zeros: PASS on the old RTL (the bench is right about them), PASS on the new one at the first try. The old 80-bit unit, a reference of the bench, checks `din_nice` against its
  own classes, so it gets the old rule (`o_nice`).
- **A fault since T068, found by the new row of `t_fpstore`:** FMOVEM can load a zero with an exponent ($3012 0000, mantissa 0). It counted as ordinary, and FMOVE.S or .D of it wrote the exponent's bits: not 0. The same store with an
  exception enabled gave 0. A register that is zero is ready for the pipeline only with exponent 0 now; this one takes the state machine.
- Default NaN of OPERR: as a term in P6's result it cost about 36 LUTs in yosys; now by the registers' set input. The clear for a zero went (a zero's mantissa is 0 by then; a simulation check says so).
- Planted faults, each in a copy, all caught: rounding place kept for a NaN (`fpu53`, `t_fpnan`, `t_fpstore`); source's NaN first (`fpu53`, `t_fpnan`); its sign from the source (`fpu53`); no OPERR; the mark of OPERR forwarded
  (both); FCMP says infinite (both); an infinity without integer bit taken for zero (`fpu53`); a signalling NaN let in from a register (`fpu53`), from .X, .D or .S in memory (`t_fpnan`); a zero with an exponent let in (`t_fpnan`,
  `t_fpstore`); a stored NaN rounded to single (`t_fpstore`).

## Result

28 December 2026, branch `t079`: RTL 0479cc7, 7015100 and d7052bc. Everything below is on the RTL of d7052bc unless it says otherwise.

| Acceptance | Result |
|---|---|
| SysInfo's MFLOPS loop on NaN, at most 85 clocks a pass | **73.2** with two pipes (277.1 before), 74.2 with one (278.1): 77.5 and 76.4 MFLOPS at 113.44 MHz. Reached |
| `tb/run_unit.sh fpu53 +seeds=20 +n=100000` | PASS, 0 mismatches, 2,000,021 commands |
| `tb/run_tests.sh`, two pipes (VM) | ALL PASSED |
| `tb/run_tests.sh`, one pipe | **not run as a whole**: only its 31 FPU programs, in the four memory modes, 124 of 124 pass |
| `tb/run_rand.sh 1 300`, two pipes (VM) | 300 in step, 0 failed |
| `tb/run_rand.sh 1 300`, one pipe | **only seeds 1 to 60** (on the PC, `D=build/rand1p`): RAND PASS, 60 in step, 0 failed, 278,617 instructions |
| FPU corpus 300:24, X080=0, FINT_HW=0, two pipes (VM) | CORPUS PASS, 953 of 953 slices, 0 mismatches. Not run with one pipe |
| Whetstone, Savage, FMatrix, Dhrystone, xSysInfo: not one clock slower | the same to the clock, table below |
| At most 120 LUTs more for the core | **missed**: +166 with two pipes (28,948), +179 with one (24,699); the FPU with fpif 6,703 / 6,705, over the 6,600 of `budget.json` |
| WNS at least +0.2 ns with two pipes (VM, `syn/gate_t079.sh`) | +0.333 ns; +0.435 ns with one pipe; both logs clean |

The main session accepted the size on 28 December 2026. For that reason the limits in `syn/gate_t079.sh` are 200 LUTs and 6,750 for the FPU now; the gate was not run again with them. `budget.json` is not changed: the main session raises it once for
T079, T080 and T081.

| Clocks, two pipes / one | before | now |
|---|---:|---:|
| AIBB FMath | 989.0 / 990.0 | **514.0 / 515.0** (a 68060 at 50 MHz: 566) |
| `xf.hex`, 200 passes of 8 on infinity: FADD; FSUB; FMUL | 16,082; 16,079; 16,079 | 8,099 each |
| the same, mixed with one FDIV | 16,079 | 9,499 |
| the same, FDIV only | 16,079 | 16,079: the state machine's, as before |
| AIBB CplxTest | 9,957.0 / 11,038 | 9,953.5 / 11,034 |
| FMatrix; Savage; TranTest; FTrace, two pipes | 395,568; 1,406.9; 9,615.0; 33,028 | the same |
| the same, one pipe | 427,916; 1,415.9; 9,693.0; 33,148 | the same |
| Whetstone, a loop | 374,146 / 381,295 | the same |
| Dhrystone 2.1, 2,000 passes | 1,409,152 / 1,811,093 | the same |
| xSysInfo, a pass | 540.4 / 616.3 | the same |

| Other checks | Result |
|---|---|
| `fpu53`'s commands on the reference model (`ref_fpu53`, 6 seeds) | 432,043 instructions, 0 mismatches |
| Lock step, two pipes: `t_fpnan`, `t_fpstore`, `t_fpu_dep`, `t_overlap`, `t_fpexc` | LOCK PASS, all |
| `tb/run_dualrand.sh 1 60` (VM) | ALL SAME, 9.2 % fewer clocks |
| `tb/run_unit.sh backend`; `tb/lint.sh` | PASS; LINT PASS |
| The whole image with this core (VM, a measurement, not for the board) | timing met: WNS +0.045 ns, clk_114 +0.140 ns; 47,625 LUTs, 14,773 slices |

**Paths longer:** in P1 the choice of the larger operand (`aswap`, behind the compare) and what hangs on it, the exponents' forwarding (bit 15), P2's inputs `p2_sm`, `p2_e`, `p2_s`, `p2_near`; the ready flags `p6_nice_n`, `p4_fok`,
`pend_nice` to `okv` and on to `f_aok`, `f_bok`; `nice_mem` to `f_dnice`; the rounding of a stored single. The worst of the gate's list with two pipes: `fpsr` bit 13 to the clock enables of `eaa` and `f_din`, 12 levels, 0.447 ns of
slack; T079 made bit 13 settable from the pipeline, the logic behind it is as it was.

**Not checked:** the board; a netlist run; with one pipe the whole program set and the corpus.
