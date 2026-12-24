# AP68080

A 68080-compatible CPU core for FPGAs (Artix-7 first, kept vendor-neutral), in the planning stage.

- For the owner, what is possible and what is not: `doc/FEASIBILITY.md`
- Reference (never moves): `doc/`
- Tasks, one file each, the folder is the status: `plan/` (rules in `plan/README.md`)
- Trial designs and measurements behind the plan: `study/`

Rule: AMMX code written for this core must run unmodified on a real 68080. Differences are fixed here.

## Build and test

Debian or Ubuntu, 64 bit. Commands run from the root of this repository.

```
sudo apt install git make g++ python3 verilator     # Verilator 5.032 is used here; at least 5.0
verilator --version
```

The 68k programs need the assembler `vasm` (Motorola syntax) and, for the C benchmarks only, the compiler `vbcc`.
vasm from source (http://sun.hasenbraten.de/vasm/):

```
mkdir -p ~/src ~/bin && cd ~/src
wget http://sun.hasenbraten.de/vasm/release/vasm.tar.gz && tar xf vasm.tar.gz
make -C vasm CPU=m68k SYNTAX=mot && cp vasm/vasmm68k_mot ~/bin/
```

The scripts imported from the AP68040 look in `/opt/amiga-cc/vbcc`; point them at your own copies:

```
export VASM=$HOME/bin/vasmm68k_mot      # tb/build_asm.sh
export VBCC=/opt/vbcc                   # tb/build_c.sh, the root of a vbcc installation (bin/vbccm68k, bin/vlink)
```

Checks:

```
tb/run_unit.sh selftest                 # one unit bench: tb/unit/tb_selftest.sv, prints PASS selftest
tb/run_unit.sh selfcpp N=3 +expect=30   # the same with a C++ main, a parameter and a plusarg
tb/run_unit.sh fetch +seeds=20 PIPES=2  # the fetch unit against golden streams, prints PASS fetch
tb/run_unit.sh backend +seeds=20 PIPES=2  # the back end against tb/unit/backend_model.py (Python 3)
tb/run_unit.sh useq X080=0              # decoder and sequencer against the AP68040's, prints PASS useq
tb/lint.sh                              # verilator -Wall on the tops in syn/tops.txt, prints LINT PASS
syn/test/check_log_test.sh              # the synthesis log scan
syn/test/check_util_test.py             # the check of a utilisation report against syn/budget.json
tb/run_unit.sh mem_port_model           # the memory behind the core's port, every mode
tb/build_decode.sh                      # imported decoder, every operation word: DECODE PASS
tb/build_fpu_pipe.sh                    # imported FPU, pipelined against sequential: PASS
```

The core (needs `rtl/ap68080.sv`, task T012; `tb/ap68080.sv` stands in for it so that the bench builds):

```
tb/run_tests.sh                         # every program of tb/asm/ but tb/dropped.txt, four modes of the memory port: ALL PASSED
tb/run_tests.sh t_cache 't_ammx*' +noburst
DEFS="+define+X080=0 +define+FINT_HW=0" tb/run_cputest.py <corpus> --full --sample 300:24    # WinUAE cputest, 68040 data
tb/run_bench.sh                         # Dhrystone, Whetstone
```

The same benches on the AP68040, which must be checked out beside this repository with the superproject; this is how the
benches and the two lists were checked:

```
SIM=$(tb/ref040/build.sh) tb/run_tests.sh
CPUTEST_SIM=$(DEFS="+define+X080=0" tb/ref040/build.sh tb_cputest) tb/run_cputest.py <corpus>
```

Compile jobs: `VJ=<n>`, simulations: `JOBS=<n>` or `--jobs <n>` (default 2).

Fits need Vivado 2023.2 and run on the rented VM only:

```
syn/ooc.sh <name> <top> <period ns> [NAME=value ...]     # results in build/syn/<name>/
syn/check_log.sh build/syn/<name>/vivado.log             # exit 1 on the messages of doc/TRAPS.md V1 to V4
```

## Licence

The whole core, including the files written here, is under the GNU General Public License, version 2 (`LICENSE`); new
source files carry `SPDX-License-Identifier: GPL-2.0-only`.
`rtl/ap68040_*`, `rtl/fpu`, `rtl/gen`, `tools`, `tb/asm` and the scripts around them come from the AP68040 (branch
`queue12`, commit b5e678b), whose `README.md` gives "GPL v2 or later"; their files carry no licence line of their own.
