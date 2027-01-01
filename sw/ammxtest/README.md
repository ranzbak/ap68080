# ammxtest

Tests every AMMX instruction of the core, the 68080's MACL, `DBcc.L`, `ADDIW.L`, `CMPIW.L`, `EXTUB.L`, `EXTUW.L`,
`MOVE16` and user mode SR access, one at a time. It works like WinUAE's cputest: one data file per instruction, a run stops at the
instruction's first failure and prints what was expected and what came out. The same files run in the Verilator bench
(`tb/asm/t_ammxi.s`) and on an Amiga (`ammxtest`).

The expected values come from a Python model of the Apollo 68080 Programmer's Reference Manual (`gen.py`), not from the RTL.
An emulator cannot be the reference: UAE has no AMMX. There the program says `no AMMX unit`.

Two lists:

- `all`: only what the manual defines. A real 68080 must pass it too (not tried yet; MACL and the 68080's own MOVE16 need a
  core from 12898 on and are not on a V2). LOADI, STOREI and MINTERM are in the manual but marked as discontinued: a later 68080 may lack them. The AP68040
  has a subset: there BFLYB, PMULA, LSLQ, LSRQ, MINTERM, LOADI, STOREI and `BBASE` (a B register as base, in every addressing mode) end with `unexpected exception`.
- `subset`: holds for this core only. Instructions a 68080 has and this core must refuse with an exception, and results the
  manual leaves open (`UNDEF`). A 68080 fails these.
  `TRAP64` holds only without the 128-bit AMMX (AMMX128 = 0), which uses these codes.

## Build

Needs vasm (m68k, mot syntax, any version: AMMX is written as `dc.w`), Python 3, make; Verilator 5 for the bench.

```sh
# vasm, once
curl -LO http://sun.hasenbraten.de/vasm/release/vasm.tar.gz
tar xzf vasm.tar.gz && make -C vasm CPU=m68k SYNTAX=mot
export VASM=$PWD/vasm/vasmm68k_mot

cd sw/ammxtest
make            # ammxtest, the Amiga command
make data       # only after a change of gen.py: writes data/ again (it is committed)
```

Assemble with `-no-opt` (the Makefile does): vasm's 68080 optimisations change instructions.

## In the bench

```sh
cd tb
./build_asm.sh t_ammxi && ./build_sim.sh
../obj/obj_prog/tb_ap68040 +prog=build/t_ammxi.hex +timeout=8000000
```

`run_tests.sh t_ammxi t_ammxirq t_m16u` runs it in all five bus settings, with interrupts and bus errors inside the instructions
(`t_ammxirq`) and random MOVE16 runs (`t_m16u`, written by `tb/tools/gen_m16u.py`). For a failure number:

```sh
# the failure number, then the five words the bench logged behind it (log 00001594 = 5524)
python3 sw/ammxtest/gen.py explain 5524 00020000 61626364 65666768 dbf59712 46077034
```

## On an Amiga

Copy `ammxtest` and `data/` into one drawer. AmigaOS 2.0 or later; no other AMMX program may run at the same time.

```
ammxtest all
ammxtest subset
ammxtest PADDB C2P
```

`list data/#?.dat` shows the names. Return code 10 after a failure.

`make ammxtest1` builds one file with the data inside (355 KB), used the same way, to send over a serial line:
ZMODEM into NComm at 38400 baud, or `SerRx BAUD=38400 COUNT=<size> TIMEOUT=60 SAVE=RAM:ammxtest1` on the Amiga.

Or as a hard disk file that boots, runs both lists and logs each instruction to itself:

```sh
python3 -m venv ~/amitools && ~/amitools/bin/pip install amitools
~/amitools/bin/python build_hdf.py ammxtest.hdf [more programs to run at the end]
# afterwards, from the used file
~/amitools/bin/python -m amitools.tools.xdftool ammxtest.hdf read ammxtest.log ammxtest.log
```

After a crash, reboot: it goes on behind the instruction that crashed, which has a `===` line without `=== end`. To start over,
delete `AMMXTEST:st/#?` and `AMMXTEST:ammxtest.log`. A file `AMMXTEST:nosubset` skips the `subset` list.

## Data format

Big endian. A 32-byte header: `AMXT`, version 1 (word), number of the instruction, number of cases, 72 (words), name (18 bytes), 1 if for
user mode only (word). Then the cases, 72 bytes each, then zeros to a multiple of 16:

| Offset | Size | |
|---|---|---|
| 0 | 24 | code, ends with `jmp (a6)` |
| 24, 32, 40 | 8 each | `<vea>`, b, d before |
| 48 | 8 | result |
| 56 - 59 | 1 each | registers of `<vea>`, b, d and the result (0-7 D0-D7, 8-31 E0-E23, -1 memory or none, -2 none) |
| 60 | 1 | address register that changes |
| 61 | 1 | flags: 1 absolute operand, 2 bench only, 4 the CCR may change, 8 / 16 / 64 line F / illegal / privilege exception expected, 32 b is what follows the result in memory |
| 62, 63 | 1 each | operand's offset from its page, CCR before |
| 64 | 4 | An before, relative to the operand |
| 68, 69 | 1 each | An after, relative to before; offset of the pointer for indirect modes |
| 70 | 1 | where in the code an absolute address goes (+1: a short one, +64: another one 6 bytes on) |
| 71 | 1 | CCR after |

After each case the runner compares all 32 registers, the operand's memory with 8 bytes on either side, the address registers and the CCR.
