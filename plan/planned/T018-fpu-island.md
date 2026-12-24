# T018 FPU attached at half the clock

## Goal

The imported FPU executes every 68040 FPU instruction through `ap68040_fpif`, with a clock enable every `FPU_DIV` core clocks, and its exceptions and frames are those of the 68040.

## Needs

T017

## Reads

- `doc/ARCHITECTURE.md` section 9
- `doc/INTERFACES.md` section 4
- `doc/ISA.md` section 6 (C1 to C4)
- `study/README.md` E8
- AP68040 `rtl/ap68040_fpif.sv`, `tb/tb_fpu_pipe.sv`

## Files to create or change

- `rtl/ap68080.sv` (hand-over registers), `rtl/ap68080_commit.sv` (FPU exceptions), `syn/ap68080.xdc`

## Tests to write first

- `tb/run_lock.sh` on `t_fp*` fails first
- A bench assertion (not a test program): no FPU register changes on a core clock where the enable is low. Planted fault: the enable stuck high must trip it.
- FSAVE/FRESTORE of every frame type around an interrupt

## Acceptance

```
tb/run_tests.sh $(cat tb/sets/fpu.txt)
tb/build_fpu_pipe.sh
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 --group BasicFPU      # exceptions: the four BasicFPU slices of tb/corpus_exceptions.txt
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 $(sed 's/^/--instruction /' tb/sets/fpu_insn.txt)
tb/run_bench.sh                                                   # Whetstone result equals the host reference
```
On the VM: `syn/ooc.sh core_fpu ap68080 <period>`: the worst path inside `u_fpu` has slack >= +1.0 ns under the two-clock constraint, and no path from a core register into `u_fpu` is timed with one clock except the hand-over registers (report `report_timing -through u_fpu` in Result).

## If the gate fails

If the island's paths cannot be separated cleanly by the constraint (a path enters the FPU without a hand-over register), add the register; do not widen the constraint.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
