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

Step 1: the unchanged import (T010, T011 and T026 wait for it), proven by the decoder and FPU benches. Step 2: port model
with its unit test, `tb_ap68080.sv`, the scripts that build it, `dropped.txt`, `corpus_exceptions.txt`.

## Progress

- 2026-12-24, step 1: imported with `git archive b5e678b`, blob hashes compared with the source tree: all equal (only two
  tracked `__pycache__` files were left out). Beyond the list above, because the listed files call them: `tb/bin2hex.py`,
  `tb/build_sim.sh`, `tb/build_cputest.sh`, `tb/run_dualrand.sh`, `tb/where.sh`, `tb/tools/` (generators of the AMMX and
  MOVE16 programs), `sw/ammxtest/` (included by `t_ammxi.s`) and `LICENSE` (GPL 2).
- Fixes after the import, in a commit of their own: `tools/ucode.py` and `tb/build_fpu_pipe.sh` failed in a fresh clone
  (missing `tb/build/`, `obj/`); `tb/build_fpu_pipe.sh` only built the bench and never ran it, now it prints PASS or fails;
  `tb/tb_fpu_pipe.sv` died with "Illegal instruction" under Verilator 5.032 (`doc/TRAPS.md` B10, found with the address
  sanitizer), one clock wait added; 2 compile jobs by default instead of 8 and 16.
- All 117 programs of `tb/asm/` assemble (`VASM=~/bin/vasmm68k_mot`, vasm 1.8i), Dhrystone compiles (`VBCC=/opt/vbcc`).
- Not running yet: `build_sim.sh`, `build_cputest.sh`, `run_tests.sh`, `run_bench.sh`, `run_dualrand.sh`; they need the
  AP68040's top or its bus slave.
- 2026-12-24, step 2: `tb/mem_port_model.sv` with `tb/unit/tb_mem_port_model.sv`. Planted faults: the burst counts
  downwards (`beat + 2'd3`): `FAIL mem_port_model: 9759 errors`; no wrap inside the line: `FAIL mem_port_model: 6532
  errors`. The handshake rules went into `doc/MEMORY.md` section 5 first, trap B11 into `doc/TRAPS.md`.
- `tb/tb_ap68080.sv` reads only the core's ports, so what looked into the AP68040 is gone: profiling, event counters
  ($F2B8, $F2E4 and others read 0: `t_ijump`, `t_gshare`, `t_loops`, `t_s1fwd` check less than before), the interrupt
  invariants, instruction counts in STAMP lines. T013's lock-step bench is the place for them (commit port).
- `tb/ap68080.sv` is the placeholder for the DUT; T012 deletes it.
- `tb/ref040/` puts the AP68040 (through the superproject's bridge, MMU registers forced to the EC040 behaviour) behind
  the same ports. `doc/VERIFICATION.md` section 2 asks for that run; it also showed that the bench works and which
  programs fail for want of an MMU. With `MMU=1` those pass again.
- First run on it: 27 programs failed. Dropped with a reason: 31 (`tb/dropped.txt`), among them 9 that would pass without
  testing anything. Six programs were cut or got a new expected value instead, because most of their tests do not need
  what is missing; each says so in its first line. `t_cache` 3, `t_btic` 7 and `t_xinv` 8 expected a stale instruction
  line after a store, which `doc/ISA.md` C18 rules out.
- `build_cputest.sh` is gone: `build_sim.sh tb_cputest` does it, and `run_cputest.py`, `run_tests.sh`, `run_bench.sh`
  build by themselves. `run_cputest.py` reads `corpus_exceptions.txt`: XFAIL for a listed failure, XPASS for a listed
  slice that passes; exit 1 only on other failures.

## Result

Step 1:

```
tb/build_decode.sh       DECODE PASS: 65536 operation words
tb/build_fpu_pipe.sh     PASS: the pipelined FPU matches the sequential one
tb/lint.sh               LINT PASS
```

Step 2 (programs of `tb/asm/`: 117, kept 86, dropped 31):

```
tb/run_unit.sh mem_port_model                    PASS mem_port_model: 21805 beats, 439 snoops
tb/build_decode.sh                               DECODE PASS: 65536 operation words
tb/build_fpu_pipe.sh                             PASS: the pipelined FPU matches the sequential one
tb/lint.sh                                       LINT PASS
wc -l tb/dropped.txt tb/corpus_exceptions.txt    33 and 36 (31 programs, 27 slices, the rest comments)
SIM=$(tb/ref040/build.sh) tb/run_tests.sh        ALL PASSED (86 programs, 4 port modes, 344 runs)
```

The corpus on `tb/ref040/` (`X080=0`, `--sample 300:24`): ODD_EXC and ODD_IRQ: 41 slices, 21 fail, all with "missing
trace" and the frame offset $10 for $24, the generator defect described in the AP68040's
`doc/CPUTEST_UPSTREAM_REPORT.md`. MOVEC2 and MMUOP030: 10 slices, 2 fail, all on the value read back from TC (the same two with
`--sample 300:5`). The five
smoke slices pass. The four BasicFPU names are from that report: the corpus on this PC has no FADD, FNEG or FSNEG slices,
and `data040.zip` is not on this PC (the extracted `data040/` was generated here from the same data version).
