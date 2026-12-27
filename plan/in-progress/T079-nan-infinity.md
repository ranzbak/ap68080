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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
