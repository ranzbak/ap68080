# T018 FPU attached to the pipeline

## Goal

The FPU of T026 executes every 68040 FPU instruction through `ap68040_fpif`, and its exceptions and frames are those of the 68040.

## Needs

T017, T026

## Reads

- `doc/ARCHITECTURE.md` section 9
- `doc/INTERFACES.md` section 4
- `doc/ISA.md` section 6 (C1 to C4)
- `doc/VERIFICATION.md` section 2a
- AP68040 `rtl/ap68040_fpif.sv`, `tb/tb_fpu_pipe.sv`

## Files to create or change

- `rtl/ap68080.sv`, `rtl/ap68080_commit.sv` (FPU exceptions), `rtl/ap68040_fpif.sv` (the frame operands stay 64 bits wide)
- `tb/run_cputest.py`: the rule of `doc/VERIFICATION.md` section 2a
- `tb/asm/t_fp*.s`: expectations with more than 53 mantissa bits; each changed line keeps the old value in a comment

## Tests to write first

- `tb/run_lock.sh` on `t_fp*` fails first
- The rule of section 2a in the corpus script: a planted fault in the FPU's rounding must still fail the FPU groups
- An unimplemented instruction with an extended memory operand of 64 mantissa bits: the FSAVE frame holds all 64
- FSAVE/FRESTORE of every frame type around an interrupt; FMOVEM.X out and in around a task switch keeps every register

## Acceptance

```
tb/run_tests.sh $(cat tb/sets/fpu.txt)
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 --group BasicFPU      # exceptions: the four BasicFPU slices of tb/corpus_exceptions.txt
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 $(sed 's/^/--instruction /' tb/sets/fpu_insn.txt)
tb/run_bench.sh                                                   # Whetstone result equals the host reference in double precision
```
Result gives the number of FPU cases decided by the corpus and by the model.
On the VM: `syn/ooc.sh core_fpu ap68080 <period>`: slack >= +1.0 ns, no path of the FPU among the ten worst.

## If the gate fails

Timing: add a register at the hand-over between the pipeline and the FPU (one more clock per instruction).

## Notes from other tasks

From T028:
- The FPU still holds EX: `t_overlap` loop 8, FADD and three ADD.L with DBRA, takes 13 clocks a round (4 without the wait); correct that number there with the overlap. The model: Whetstone 1.48 now, 2.02 with
  the FPU as planned.
- What overlap needs from T028's tracking (`ARCHITECTURE.md` section 3, "Late results"). FMOVE to Dn: `late` with a fixed `n`; nothing new but the case in `u.late`. FP registers: a busy bit per FP0-FP7 (and one for FPSR, FPCR, FPIAR)
  like `bx` in `ap68080_agen.sv`, set when the uop leaves RR and cleared a fixed number of clocks before the result can be forwarded; the FP register numbers in `uop_t` as `wa`, `wb`, `wd` are for AMMX (`U_AM` only: they can be shared).
  Operations without a fixed length (FDIV, FSQRT) clear their bit from `fp_done`, and must not take the result bus.
- Exceptions: a late uop may never trap. An FPU operation that can (an enabled exception, unimplemented) either stays in EX as now, or its exception waits for the next FPU instruction as on a 68040 (`ISA.md` section 3); FPIAR must go with the operation.
- The commit port waits for late values in `ap68080_cmtq.sv`: `fpw_*` gets a tag there as `wl`/`lw` have one.

From T017:
- An exception of a unit goes to write back through `uexc_t` (`ux`: vector, address or format, "PC of the next instruction", "keep the register update"); the FPU's part of it is `fp_x` in `ap68080_units.sv`. Not tried with any FPU exception yet.
- Set `HAVE_FSAVE` to 1 in `tb/asm/t_exceptions.s`; the interrupt before an FPU instruction is in `t_irq_fuzz` only for integer code.

From T016:
- A transfer that depends on a unit has a place now: `rt` in `uop_t`, settled between RR and AG in `ap68080_agen.sv` from registers of the units (`none`, size, displacement). `u.dyn`
  1 to 3 fit there, or as further values of `rt_t` (it has 2 bits, all used). `unit_t` has no free code.

From T014:
- `u.dyn`/`u.dynk` are there: 1 to 3 are the transfers that depend on a register list in Dn or on the frame (FMOVEM dynamic, FSAVE, FRESTORE). They are held back by `miss` in `ap68080_issue.sv` until the back end cancels the unwanted ones. The static lists are cancelled in D3 (`dyn` 4 never leaves it).
- FSAVE and FRESTORE have one word: the upper half of `u.target` (the command word) is what follows them in memory.

From T013:
- The commit port needs the FP register write; then the model compares FP registers on the core (planted fault `+corrupt=fp`).
- Defect in `ap68080_fpu.sv` (and `ap040_fpu.v`): `frame_cmd1` turns command 4 into 5 for every opclass, not only FSQRT, so FMOVE.P with static k-factor 4 hands k = 5 to the FPSP. Test first, then fix.
- Frame differences between unit and manual to settle: ETEMP exponent of a denormal S/D operand, normalised sources of unimplemented instructions, DTAG of a packed operand; FSGLMUL/FSGLDIV overflow value (24 or 53 one-bits, the manuals do not say).
- cputest FINT: FMOVEM.X/0002 and /0010 differ from the model in FPIAR only (00000026 against FFFFFF26); the replay decoder is suspected.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
