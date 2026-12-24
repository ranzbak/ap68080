# T002 Import the AP68040's units, bench and tests

## Goal

Everything reused from the AP68040 is in this repository, builds here, and the lists of dropped tests are fixed by reading, not by guessing. The bench talks to the core through the memory port of `doc/INTERFACES.md`, not the 68040 pin bus.

## Needs

T001

## Reads

- `doc/VERIFICATION.md` sections 1 and 2
- `doc/ARCHITECTURE.md` section 7
- `doc/INTERFACES.md` section 1
- `doc/MEMORY.md` section 5
- AP68040 tree `/home/paul/work/fpga/Xilinx/artix7/AP68040-queue12` (branch queue12, read only): `README.md`, `doc/STATUS.md` ("Known corpus failures"), `tb/`, `tools/`, `rtl/`
- Superproject `rtl/soc/ap68040_minimig.sv` header (the port's handshake), read only

## Files to create or change

- `rtl/ap68040_alu.sv`, `ap68040_alu_slow.sv`, `ap68040_muldiv.sv`, `ap68040_ammx.sv`, `ap68040_decode.sv`, `ap68040_predec.sv`, `ap68040_useq.sv`, `ap68040_fpif.sv`, `ap68040_biu.sv`, `ap68040_snoop.sv`, `ap68040_backend.sv`, `ap68040_pkg.sv`, `ap68040_ram.sv`, `rtl/fpu/`, `rtl/gen/`: copied unchanged, one commit, the source commit hash in the message. They keep their names until a task changes them.
- `tools/isa.py`, `tools/ucode.py`, `tools/check_isa.py`, `tools/cputest/`, `tools/oracle/`, `tools/dualrand/`
- `tb/asm/`, `tb/c/`, `tb/build_asm.sh`, `tb/build_c.sh`, `tb/build_decode.sh`, `tb/tb_decode.sv`, `tb/run_cputest.py`, `tb/tb_cputest.sv`, `tb/run_bench.sh`, `tb/run_tests.sh`, `tb/tb_fpu_pipe.sv`, `tb/build_fpu_pipe.sh`
- `tb/mem_port_model.sv` (new): memory behind the port of `doc/INTERFACES.md` section 1. Modes by plusarg: `+wait=0`, `+wait=rand`, `+noburst` (answers a line request beat by beat), `+berr=<addr>`, `+snoop=<period>` (random `snoop_stb`), `+slowack=<n>`. It keeps the program loader, the result register and the `PASS`/`FAIL` protocol of `tb/m68040_bus_slave.sv`.
- `tb/tb_ap68080.sv` (new): `tb_ap68040.sv` with the bus slave replaced by the port model; the DUT instance stays a placeholder until T012
- `tb/dropped.txt`: every program of `tb/asm/` that is not run here, one line each with the reason read from its header (MMU, 68040 pins, other-master snoop)
- `tb/corpus_exceptions.txt`: the cputest slices that may fail: the 23 of the AP68040's `doc/STATUS.md` by name, and every slice that touches TC, URP, SRP, MMUSR, PFLUSH or PTEST (found by grepping the corpus index)

## Tests to write first

- `tb/unit/tb_mem_port_model.sv`: a small master that reads and writes through the model in every mode and checks data, burst order and the bus error; it must FAIL when the model's burst address increment is broken on purpose (do this once by hand and note it in Result)
- `tb/build_decode.sh` must still print `DECODE PASS` on the imported decoder (unchanged files, so a cheap proof that the import is complete)

## Acceptance

```
tb/run_unit.sh mem_port_model      # PASS
tb/build_decode.sh                 # DECODE PASS
tb/build_fpu_pipe.sh               # PASS (the FPU bench of the AP68040, unchanged)
wc -l tb/dropped.txt tb/corpus_exceptions.txt   # both non-empty; every line has a reason
tb/lint.sh
```
Result lists the number of directed programs kept and dropped.

## If the gate fails

If a program's header does not say why it needs the MMU or the pins, keep it in the run set and let T019 decide.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
