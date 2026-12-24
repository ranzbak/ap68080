# T013 Reference model and lock-step bench

## Goal

An instruction-level model of the 68040 part of `doc/ISA.md` that the bench steps at every commit and compares. From here on no pipeline change is trusted without it.

## Needs

T002

## Reads

- `doc/VERIFICATION.md` section 3
- `doc/INTERFACES.md` section 3 (commit port)
- `tools/oracle/dump68k.cpp` (the seed)
- `doc/ISA.md` sections 1, 4
- `doc/TRAPS.md` B1-B9

## Files to create or change

- `ref/ap68080_ref.cpp`, `ref/ap68080_ref.h`: `step()` executes one instruction; state: registers, SR, FP registers, memory writes of the step; `inject_irq(level)`, `inject_berr(addr)`
- `tb/lockstep.cpp` (Verilator harness): at each `commit_valid` step the model and compare PC, written register and value, SR, stores; stop at the first difference and print both
- `tb/run_lock.sh <program> [plusargs]`

## Tests to write first

- The model alone on the imported directed programs: `ref/run_ref.sh <program>` must reach each program's PASS (the programs check themselves). Programs in `tb/dropped.txt` are skipped.
- A self-check of the comparison: `tb/run_lock.sh t_skel +corrupt=reg` (the harness flips one bit of a compared value) must stop with a difference

## Acceptance

```
ref/run_ref.sh all                  # every kept directed program: PASS (integer and FPU)
tb/run_lock.sh t_skel               # LOCK PASS on the skeleton of T012 (if T012 is not done: on the model against itself, and say so)
tb/run_lock.sh t_skel +corrupt=reg  # LOCK FAIL at a named commit
```

## If the gate fails

The model's FPU has a precision parameter: 64 mantissa bits for these programs, 53 for the core (`doc/VERIFICATION.md` section 2a). With 64: FPU programs that differ in the last bit between the model and the directed program's expectation: the program is right (it passed on the AP68040); fix the model, never the expectation.

## Plan

1. `ref/ap68080_ref.h/.cpp` (integer unit, caches, transparent translation, exceptions) and `ref/ref_fpu.cpp` (68040 FPU with FSAVE frames, precision parameter), written from the manuals and the directed programs, not from the RTL. `tools/oracle/dump68k.cpp` turned out to be a 20-line dumper of WinUAE's decode table, no model: only its product, the decoder table in `tools/isa.py`, is usable (cross-check of the legal operation words).
2. `ref/ref_bench.h`: the memory and the test registers of `tb/tb_ap68080.sv` in C++; `ref/ref_main.cpp`, `ref/run_ref.sh`. First `smoke` and the integer programs, then exceptions and caches, then FPU at 64 bits. Every program that cannot test the 68040 part (68080 extensions behind the option bit) is named, not counted as evidence.
3. What the manuals leave undefined (flags of CHK, DIV overflow, BCD) from the cputest corpus on this machine.
4. `tb/lockstep.cpp`: one comparator fed by commits; sources: the commit port of the core (small tap module) or a second model (`t_skel` until T012 is merged). `+corrupt=` flips one bit per class (register, SR, store data, store address, PC, FP register); each must be caught at a named commit.
5. `doc/VERIFICATION.md` section 3, `doc/INTERFACES.md` section 3 (what the commit port lacks), Result.

## Progress

- 2026-12-24: sources read, plan written, integer part of the model written.
- 2026-12-24: the model passes the directed programs and the sampled corpus (4de7034, 6e2a57c); main with T003 merged (a875b04).
- 2026-12-24: lock step (fb5cae8); 53-bit mode checked against the references of T026 (ref/ref_fpu53.cpp); documentation (9b7444a).

## Result

T012 is not merged yet: on this branch alone `rtl/ap68080.sv` and `t_skel.s` do not exist and `tb/run_lock.sh` runs the model
against itself (and says so). The lock step on the core was run on the merge of t013 (9b7444a) and t012 (ddd923d), made with
`git merge-tree` in a scratch directory (no conflict, nothing committed).

| Command | Result | Commit |
|---|---|---|
| `ref/run_ref.sh all` | REF PASS: 81 passed, 0 failed, 6 test nothing without the 68080 extensions (t_ammx, t_ammx2, t_ammxi, t_ammxirq, t_m16u, t_x080); 3 s | 9b7444a |
| `tb/run_lock.sh t_skel` (merge) | LOCK PASS 1900 instructions, 1986 commits; also with `+wait=rand +snoop=40` | 9b7444a + ddd923d |
| `tb/run_lock.sh t_skel +corrupt=reg` (merge) | LOCK FAIL at commit 100 (instruction 97), pc 00000524, operation word 2030 | same |
| `+corrupt=sr`, `pc`, `stdata`, `staddr` (merge) | LOCK FAIL at commit 100, 100, 109, 109 | same |
| ADD without X (`ap68040_alu.sv` line 181) in the merge | LOCK FAIL at commit 11, pc 00000454, `sr` 1 against 11; the program itself notices nothing | same |
| `tb/run_lock.sh <every kept program> +self` | 87 of 87 LOCK PASS | 9b7444a |
| `tb/run_lock.sh t_fpu +self +corrupt=reg`, `sr`, `pc`, `stdata`, `staddr`, `fp` | LOCK FAIL at commit 100, 100, 100, 116, 116, 104 | 9b7444a |
| `python3 ref/check_decode.py` | DECODE PASS, 65,536 words | 9b7444a |
| cputest corpus on the model, `--full --sample 300:24` | integer 6769 of 6792 slices, the other 23 are those of `tb/corpus_exceptions.txt`; FPU: FBASIC 48/48, FBASIC2 48/48, FPACK 28/28, FILLG 773/773, FINT 54/56 | 6e2a57c; again at 9b7444a: the FPU slices but FINT, and the groups AE, IRQ, ODD_* (`--sample 40:8`: 181 pass, 21 as listed) |
| `tb/run_unit.sh fpu53 +seed=100 +seeds=40 +dump=...`, `build/ref/ref_fpu53` | PASS, 596,568 instructions with 53 bits, 0 mismatches; 380 in known differences (`doc/VERIFICATION.md` 3a). Round to nearest broken in the model: 453 mismatches | 9b7444a |

The two FINT slices (FMOVEM.X/0002, 0010) expect FPIAR 00000026 where the model has FFFFFF26: probably the replay decoder
(`tools/cputest`), not checked on the RTL.

First finding on the core (t012 at ddd923d, for its owner): MOVE #<data>,SR does not leave its CCR. After
`move.l #$80008000,d0`, `move.w #$2700,sr`, `lea $9800,a0` a BMI is taken; the lock step stops at the LEA, `sr` 8 against 0
(the same in `bench_insn`). Likely `ap68080_commit.sv` line 77: a redirecting instruction in WB does not update `ccr_arch`.

Not checked: interrupts, traces and bus errors in lock step on the core (the skeleton has none; the injection is tested
with the model as the source), FP registers on the core (no field on the port), `FUSE=1`, `PIPES=2`.
