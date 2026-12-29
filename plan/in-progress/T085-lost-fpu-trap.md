# T085 A lost FPU trap: arithmetic with an integer behind what makes its other operand denormal

Was idea I234, found by T082 (random seed 336 with `--bank 2`); main has it too (3425314, no BANK prefix).

## Goal
An FPU operation whose operand the operation in front has just made denormal takes vector 55, whatever the FPU did before. Not only FSADD and FMUL.B: the whole class.

## Needs
-

## Reads
`doc/ARCHITECTURE.md` section 9 ("Beside other instructions", "Arithmetic with an integer"); `doc/TRAPS.md`.

## Files to create or change
`rtl/ap68080_agen.sv`, `rtl/ap68080_fpu.sv`; `tb/asm/t_fpu_lateden.s`, `tb/asm/t_overlap.s`; `tools/mutants/`; `syn/gate_t085.sh`; `doc/ARCHITECTURE.md`, `doc/VERIFICATION.md`.

## Tests to write first
`t_fpu_lateden`: every maker of a denormal, every reader, 0 to 3 instructions and more between them, 11 states of the FPU before; red on 0df1dfd.

## Acceptance
- The directed set with `FPU_BANK` 0 and 2, two pipes and one; random seeds 301 to 500 with 0 and 301 to 400 with 2; lint; decode; the FPU slices of the corpus that finish in 45 minutes with `X080=1 FINT_HW=1`.
- bench_fpu, t_overlap, Dhrystone, Whetstone, AIBB clock for clock as before, or the difference named.
- `syn/gate_t085.sh`: at most 100 LUTs more than without. The main session runs it.

## If the gate fails
Hold back every integer operation behind an FP write for 2 clocks, without the compare of the register; measure what that costs.

## Plan
Trace the reproducer, find out which signal should have said no; sweep on the unfixed core to see the class; fix; planted faults; acceptance.

## Progress
- 2026-12-29: **the cause**, from a trace. It is neither the queue nor `push`. An operation is in EX in clock 0, in the request register (`hv`) in clock 2, and `jam` stands in clock 3 if the pipeline
  has not taken it. RR keeps an operation 5 clocks behind what writes its operand, so EX sees `jam`, or `ns` of the finished result. The exception is arithmetic with an integer (`fp.ni`, T068): it reads its
  other operand in the second pass, 5 clocks later, so RR let it go at once (`d_v` = 0). In EX in clock 1 or 2 it finds neither `jam` nor `ns`, leaves EX, and commits.
  An FPU that is busy with the state machine hid it: `jam` was there already, from the operation before.
- **A second hole of the same kind**, found by the sweep: an integer operation (A) that waits for its first pass does not count as `jam` (`nmw`), also when its other operand is at rest and not ordinary, as long as *anything* is in the
  pipeline. But then A goes to the state machine, and that can make a denormal (FSMUL.L #3 of 2^-140). `jam` came 9 clocks after A, and the next integer operation follows after 6.
- What happens then: vector 55 is not taken, `unsupp` ends the state machine without `done`, `frun` stays set, and the next instruction that waits for the FPU waits for ever. **On the FPGA the CPU stops**; seen in simulation with
  the core's check taken out.
- The sweep on the unfixed core (0df1dfd, its check taken out, all combinations without a BANK prefix): 2,133 lose the trap. **Readers: only the seven with an integer and a second operand** (FMUL.B, FADD.L,
  FSUB.W, FMUL.L, FSADD.W, FCMP.L, FCMP.W; Dn, memory and immediate). None of those that wait in RR: FP5 as the source, FMOVE out in every format, FTST, FCMP.X, FINT, FINTRZ, FSQRT, FSIN, nor FDIV.L and FSGLDIV.W.
  Makers: all but FDIV (RR waits for the state machine) and FMOVEM; FSMUL.L and FSADD.W only by the second hole, then up to 3 instructions away. States before: all; busy only hides it by chance.
- The fix: (1) `rtl/ap68080_agen.sv`: RR holds an integer operation back while its other operand was written by one of the last two uops (`fw`); (2) `rtl/ap68080_fpu.sv`: `nmw` only if that operand is ordinary or itself in the
  pipeline (`d_fly`), not if anything is.
- A first version held back behind every FP write: `t_overlap` 35 (FADD.L in a row, 6 clocks) became 8 clocks, FMath 514 became 524. Now what `fn` enters late does not count (`jam` is there by then), nor does a move from an integer or a
  single (`fp.u`, one bit more in the uop), whose result is never denormal: FMOVE.L Dn,FP0 and FADD.L #n,FP0 is how compilers convert an unsigned number.
- What is left: FADD.X FP0,FP3 and FADD.L D1,FP3 right behind take 13 clocks, not 11 (`t_overlap` 59, 60). To lose nothing EX would need to know in clock 1 whether the pipeline will take the operation in front: the same look-up as for
  `f_aok`, a second time (some 50 LUTs), and from there 2 or 3 levels into `rej_d`. Not done.
