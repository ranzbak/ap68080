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

## Result

(test command, result, commit hash)
