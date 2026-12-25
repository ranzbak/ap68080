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

1. Boot part, committed first. Transfers that depend on the FPU: `rt_t` gets RT_FMV (slot of a dynamic FMOVEM), RT_FLONG and RT_FBUSY
   (words of an FSAVE/FRESTORE frame); a cancelled FMOVEM slot adds 0 to the address. The FPU can take a store back (`nost`).
2. The model sees FP registers: the writes of the core's FPU as an ordered stream, compared with the model's, because an operation
   may finish after its instruction committed.
3. New program `t_irq_fpu`: task switches (FSAVE, FMOVEM, FRESTORE NULL and back) at random clocks.
4. FMOVE.P k = 4 (`frame_cmd1`): test in `t_fpu_frame_cmd` first.
5. Expectations of the FPU programs for 53 bits, sets `fpu.txt` and `fpu_insn.txt`, the corpus rule 2a, Whetstone.
6. `syn/gate_t018.sh`; what overlapping the FPU needs (`doc/`), for the time after T028.

## Progress

2026-12-25: 1 to 3 work in lock step. The round bit of WBTEMP differs between unit and model for a quotient below 1: the
unit has 55 quotient bits, so only one true bit below the 53. Now both show guard and sticky only (ARCHITECTURE.md 9).

2026-12-25, boot part: FSAVE, FRESTORE (all frames), FMOVEM (static, dynamic, control registers), pending and precise exceptions.
In lock step, `+wait=0` and `+wait=rand`: `t_fpmove`, `t_fpexc`, `t_fpiar_cc`, `t_fmovecr_ea`, `t_fscale_int0`, `t_fpu_frames`, `_class`, `_cmd`, `_snan`,
`t_fpu_resume`, `audit_fpu_ea`, `t_exceptions` (HAVE_FSAVE = 1), `t_irq_fuzz`, `t_irq_fpu`, and that with `+irq=rand` for 24 seeds (about 110,000 instructions
each). `tb/run_tests.sh $(cat tb/sets/fpu.txt)`: ALL PASSED; the sets `sup` and `int_direct`: ALL PASSED. Lint: PASS.
Planted faults, all found: wrong FMOVEM slot (`t_fpmove`), long frame words always written (`t_fpu_frames`), the store of a trapped FMOVE made (`t_fpexc`),
FSAVE leaves the exception pending and the frame a word short, a cancelled slot moves the address, wrong WBTEMP (`t_irq_fpu`), k-factor 4 as before
(`t_fpu_frame_cmd`), `+corrupt=fp`.

2026-12-25: `t_fpu` in lock step (`X080=0`, `FINT_HW=0`). What it showed, each settled by WinUAE's `fpp.cpp`: E1 and DTAG of a packed operand, WBTE15 = UNFL, a denormal
single or double under $3F80 or $3C00, not normalised in an UNIMP frame (the unit's `S_UN` is gone), all ones for FSGLMUL toward zero. Model and unit now agree in
`ref_fpu53` without a list of differences.

2026-12-25: the corpus. `ref_cputest +expect=` writes the rounds that need more than 53 bits anew. One word more than the rule had: what FMOVE FPn,Dd stores comes
from the model too in such a round (FMOVE.B, .W, .S of a value with 64 bits: the register holds another one). The FPIAR of FMOVEM.X/0002 and /0010 was the replay
decoder: a byte result changes the $FFFFFFFF that the round before left, as in cputest's `main.c`.

2026-12-25: trace. FMOVE(M) of control registers to Dn or An is no T0 trace point on the 68040, to memory it is; decoder, and AP68040's sequencer, had both (corpus, FMOVEM.X,
six slices). New `t_fpu_t0`, red before (row 2).

2026-12-25, from the main session: **the clock rows of `t_fpmove` (1087 to 1094) checked nothing here.** CINVL DC has no effect before T020, the clock register came from the data
cache twice, the difference was 0. The "PASS" of `t_fpmove` above is about values only. The rows are now `t_fpmove_clk`, limits unchanged, and a clock that stands still is a
failure (1187 on this branch). Expected failure, listed in `tb/sets/int_wait.txt`: with T020's boot part (3e2ab95) it fails in row 1087. The reason is the blocking FPU, so
the limits stay until the FPU overlaps, after T028. Clocks measured without the clock register and the cheap part of the cure: ARCHITECTURE.md 9.

2026-12-25: main merged with T028 in it. New `t_fpu_late`: a late result as operand, index and register list of an FPU instruction, on the register it writes, in front of its traps.
Planted: RR's wait for operand a and for operand b removed, both found; for the destination not found: an FMOVE to Dn always ends after the late result. The clocks per FPU instruction
are the same as before T028. The run before the merge had the T0 fix and passed the corpus as below.

## Result

Every 68040 FPU instruction, its exceptions, all state frames, FSAVE, FRESTORE and FMOVEM run on the core. Timing is not measured: `syn/gate_t018.sh` waits for the VM.
On commit 0376916 (T028 merged). After that main's change of level 7 came in (4d95347): there the lock step, the seeds, `fpu`, `sup`, `int_direct` and `backend PIPES=1` ran again and
pass; `int_all` and the FPU corpus did not run again. `whet_2` in lock step and `ref_fpu53` ran before T028 was merged only.
Simulator Verilator, one pipe; FPU corpus and `t_fpu` with `X080=0`, `FINT_HW=0`.

| Command | Result |
|---|---|
| `tb/run_tests.sh $(cat tb/sets/fpu.txt)` | ALL PASSED (values; the clocks are `t_fpmove_clk`, which fails, see Progress) |
| The same programs in lock step, `+wait=0`, `+wait=rand`, `+cap=3`; `t_exceptions` | LOCK PASS, 32 runs |
| `t_irq_fpu`, `t_irq_fuzz`, `+irq=rand +wait=rand` | LOCK PASS, 24 seeds each |
| `t_late`, `t_overlap` (T028) in lock step | LOCK PASS |
| `tb/run_tests.sh` with `sup`, `int_direct`, `int_all` | ALL PASSED |
| `tb/run_cputest.py <FBASIC, FILLG, FINT, FPACK> --full --sample 300:24` | PASSED 905 / 905 slices; FP rounds: 223,620 decided by the corpus, 81,892 by the model, 0 mismatches between the two |
| the same, FBASIC2 | PASSED 48 / 48; 22,185 by the corpus, 3,901 by the model |
| the same, FBASIC2 with `X080=1`, for information | PASSED 48 / 48 |
| `tb/run_bench.sh` | Whetstone equals the host in double precision: 13.55 MWIPS, 836,991 clocks a loop; Dhrystone 58.27 DMIPS (before T028 13.42 and 57.19); `whet_2` LOCK PASS, 208,647 instructions |
| `tb/run_unit.sh` `useq`, `backend` (PIPES 1 and 2), `fpu53 +seeds=5`; `ref_fpu53` | PASS, 0 mismatches, no list of known differences any more |
| `ref/run_ref.sh all`; `tb/lint.sh`; `ref/check_decode.py` | 110 passed, 7 empty, 5 known stops, **1 failed: `t_overlap`** (T028: it checks clocks, the model has none; the same file and model as on main); LINT PASS; DECODE PASS |

**Not met: `--group BasicFPU` of a whole `data040.zip`.** No such corpus is here: the generator was stopped twice in that group and only FMOVE, FSMOVE and FDMOVE exist (18 containers).
FADD to FSQRT are covered by T026's references (`fpu53`), `t_fpu` and Whetstone, not by BasicFPU. For the same reason the four BasicFPU lines of `tb/corpus_exceptions.txt` keep "? ?":
the model has no data to count on.

**Planted faults,** each in a copy, all found but one (RR's wait for the destination in `t_fpu_late`, see Progress): the seven of the boot part and k-factor 4 (Progress), `+corrupt=fp`, and ties rounded up in the FPU: FSMOVE.D/0002 fails, so rule 2a does not hide a rounding fault.

**Defects in earlier work:**
- T013, T026 (and `ap040_fpu.v`): `frame_cmd1` for every opclass; ETEMP of S and D denormals, normalised UNIMP operand, E1, DTAG, WBTE15, FSGLMUL overflow. Fixed.
- T014 (and the AP68040): T0 trace after FMOVE(M) of control registers to Dn or An. Fixed here; **the AP68040 still has it** (`ap68040_useq.sv`, `t0cof`).
- `tools/cputest/replay_gen.py`: FPIAR after a byte result. Fixed.
- T003's import: the clock rows of `t_fpmove` need a CINVL that works. Split off.

**Paths made longer:** `fp_slots[slotk]` (8:1) and `fp_frame` through `none` to `ag_udisp` and `ag.rd/wr` in `agen`; `uw.dyn`, `dynk` to `u.rt` in `issue`; `ux.nost` to `st` in `commit`;
two more OR inputs to WBTEMP's sticky bit in the FPU; two operation-word bits to `t0` in `decode`.

**Not covered:** timing; two pipes (no units there); FINT, FINTRZ and FMOVE.D Dn in hardware (T036); FPU bus errors (T023); with a slow port (`+noburst +slowack=6`) most `t_irq_fpu` seeds reach the time
limit, in step until then; the corpus step of the model runs with `X080=0` whatever the core has.

### Gate on the VM (main session, 2026-12-25)

`syn/gate_t018.sh`: skel_137 WNS +0.051 at 7.315 ns, full_128 +0.136 at 7.815 ns with 13 filler blocks: **+1.14 ns at 8.815 ns in a full device** (T028 +1.33). Core 21,018 LUTs, 45 BRAM, 21 DSP.
The worst paths are not T018's: `issue/uw_raw` to its own address and to `issue/m`. Three new log messages, waived by name. Left for T019: `ref/run_ref.sh all` fails for `t_overlap`
(it checks clocks, the model has none), and BasicFPU beyond FMOVE needs a longer run of the generator.
