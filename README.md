# AP68080

A 68080-compatible CPU core for FPGAs, written in SystemVerilog and free under the GPL.

[Introduction](#introduction) ·
[Relation to the Apollo team](#relation-to-the-apollo-team) ·
[Tested hardware](#tested-hardware) ·
[Running conditions](#running-conditions) ·
[Known issues](#known-issues) ·
[Features](#features) ·
[Benchmarks](#benchmarks) ·
[Resource use](#resource-use) ·
[Integration](#integration) ·
[Pitfalls](#pitfalls) ·
[Build and test](#build-and-test) ·
[Licence](#licence) ·
[No warranty](#no-warranty)

## Introduction

The AP68080 runs 68040 programs, the 68080's extra integer instructions and its 64-bit AMMX instructions; Apollo's new
128-bit AMMX is an option. It is made
for Amiga FPGA systems and runs today as the CPU of a Minimig AGA core, at 113.44 MHz on a low-cost Artix-7 board. There it
starts Kickstart 3.1 and Workbench and runs AMMX demos.

- One or two instructions per clock, in order, selected with a parameter.
- FPU, AMMX unit, 32 KB instruction cache and 64 KB data cache.
- **No MMU.**
- One simple 32-bit memory port with 16-byte bursts.

Two rules guide the design:

1. A program sees a 68040 without its MMU. The FPU also differs: it computes with 64-bit precision, not 80-bit.
2. AMMX code written for this core must run unmodified on a real 68080. No instruction is invented here, and where the two
   differ, this core is changed.

The core is **experimental**. It boots and runs real software, but read [Known issues](#known-issues) first.

## Relation to the Apollo team

This project has **no relation to the Apollo team**, and is not endorsed or supported by them. Please do not take questions
about this core to them. "Apollo", "Vampire" and "AMMX" are used here only to say what the core is compatible with; the names belong
to their owners.

The 68080 is the Apollo team's design, and we appreciate their excellent work: the processor itself, and the documentation that
they publish for it. Without that documentation this core could not exist. If you want a real 68080, look at their hardware.

The AP68080 is a clean-room style reimplementation. What we mean by that:

- It was made from published documents only: the 68080 manual, the team's public
  [ApolloKnowledgeBase](https://github.com/ApolloTeam-dev/ApolloKnowledgeBase), and Motorola's 68040 manuals.
- No Apollo source code, netlist or bitstream was used or examined.
- No real 68080 was available. Its behaviour comes from the documents and its speed from published results.
- There was no formal clean-room procedure with separate teams for specification and design.
- It was not written from nothing. The pipeline, fetch unit and caches are new. The arithmetic units, the base of the FPU and AMMX
  units, the decoder tables, the microcode and many of the tests come from Adam Polkosnik's GPL-licensed AP68040.

[doc/ORIGIN.md](doc/ORIGIN.md) has the details.

## Tested hardware

| | |
|---|---|
| Board | OpenAARS v5 with a QMTech XC7A100T module (Artix-7, speed grade 2) |
| System | [Twilight](https://github.com/OpenAARS/twilight), the Minimig AGA chipset |
| Fast RAM | SDRAM and DDR3 |
| Clock | 113.44 MHz, the same clock as the memory controllers |
| Tools | Vivado 2023.2 |

This is the only board on which the core has run. Seen working there, with one or two pipes:

- Kickstart 3.1, Workbench, hard disk images, a serial ZModem download at 115,200 baud
- SysInfo 4.4, AIBB 6.5, xSysInfo
- RTG and AMMX demos, and WHDLoad demos (with the `NoMMU` setting, see below)

**Intel FPGAs:** the core with two pipes goes through a Quartus Prime Lite 20.1 fit for a Cyclone V (5CEFA5F23C8, the slowest grade) with
21,916 ALMs, 197 M10K, 41 DSP blocks and 72 MHz (28 December 2026). An earlier version with one pipe had 18,642 ALMs and 81 to 84 MHz.
It has never run on Intel hardware. Quartus also gives no timing path from a write to a read in the small memories (MLAB), so those need care.

## Running conditions

- **Cooling.** Use a fan on the FPGA. Without one it reached about 68 °C and software became unstable. With a fan it
  stayed at 43 to 46 °C and was stable. The exact limit is not known.
- **Clock.** 113.44 MHz was reached with almost no margin (+0.013 ns in the last image that was run). Every build must be checked for timing.
- **68040.library** is required, as on a real 68040: AmigaOS sees a 68040, and the library supplies the FPU functions that are not in hardware.
  Tested with version 46.3 (MMULib).
- **WHDLoad** needs the line `NoMMU` in `S:WHDLoad.prefs`, or `NoMMU` in the icon's tool types. WHDLoad then switches the caches off, unless you turn them
  on again, for example with the tool type `DCache`.
- **68080 detection.** Programs that look for a 68080 find it only after `Set68080` has run (after `SetPatch`). This tool is in `amiga_sw/Set68080` of the Minimig repository. It sets the
  68080 bit of AmigaOS and makes the 68080's identification register (PCR) readable.
- **One AMMX program at a time** of each form. A normal AmigaOS does not save registers E0 to E23, the upper halves of D0 to D7
  or V0 to V31 when it switches tasks.
- **Do not mix the 64-bit and the 128-bit AMMX in one program.** It gains nothing, for both use the same circuits, and such a program runs on no Apollo core:
  each of those has one form or the other. Two programs, one in each form, can run side by side.

## Known issues

**Software that will not work**

- Everything that needs an MMU: Enforcer, MuForce, MuGuardianAngel, CyberGuard, virtual memory tools, Linux and NetBSD.
- WHDLoad without `NoMMU` stops with "Illegal Instruction". The exact cause has not been proven.
- Programs that use the 68080 features listed under [Not built](#not-built).

**Correctness and stability**

- One two-pipe version passed every test and simulation, met timing, and did not boot. Later versions do boot. **The cause was never found.**
- The longest stability run so far is 30 minutes of a looping RTG demo, without a fault. Nothing longer has been tried.
- The 68040 test corpus was run as a large sample, not in full.
- The manual leaves some 68080 details open. The choices made here are in [doc/ISA.md](doc/ISA.md), section 8.
- The FPU has 53-bit mantissas. Programs that depend on 80-bit results see small differences, for example in the last digits of packed decimal output.

**Speed**

- Data in chip RAM is never cached, and chip RAM is as slow as the chipset behind it.
- Exponentials, logarithms and the inverse trigonometric functions trap to 68040.library, which is slow.
- FMOVE to and from the FPU's control registers, FMOVE.L from the FPU to a data register, MOVEM and the bit-field instructions are slower than they could be.

## Features

### Instruction set

| Group | What is there |
|---|---|
| 68040 | All instructions and addressing modes, exception frames, trace, cache instructions. MMU instructions exist only as far as a 68040 without MMU needs them |
| 68060 | FINT and FINTRZ in hardware |
| 68080 integer | Bcc.S+/BRA.S+/BSR.S+, DBcc.L, ADDIW.L, CMPIW.L, MOVIW.L, EXTUB.L, EXTUW.L, MOVE16 at any address, the MAC family with two accumulators, MOVEX, PERM, MOVE2, MOVEH, CLR8, CLR16, TOUCH (does nothing), MOVE from SR and MOVEC reads in user mode |
| 68080 registers | E0 to E23, B0 to B7, D0 to D7 with 64 bits for AMMX, the BANK prefix |
| AMMX, 64-bit | LOAD(i), STORE(i), STOREM, STOREM3, STOREC, STOREILM, TRANSHI/LO, PACKUSWB, PACK3216, UNPACK1632, PAND, PANDN, POR, PEOR, PAVGB, PADD and PSUB (B, W, USB, USW), PMUL88, PMULA, PMULH, PMULL, BFLYB, BFLYW, PCMPcc, PMIN, PMAX, C2P, BSEL, MINTERM, LSLQ, LSRQ, VPERM (registers) |
| AMMX, 128-bit | Only with `AMMX128=1`, default off. V0 to V31, 16 bytes in one step to and from the data cache: VLOADM, VSTOREM, STOREMask, VADD, VSUB, VAVG, VMUL, VMULA, the logic, MERGE, PACK, UNPACK, SPLAT, BSEL, C2P, P2C, shifts by one bit, the lists of data and address registers, VMOVE8, VMOVE16 and its masked and counted forms, plain TEX and REX. Made from Apollo's documents of the alpha core 13012, so codes may still change ([doc/ISA.md](doc/ISA.md), section 3.2a) |
| FPU | The 68040's hardware instructions; also FSIN, FCOS, FSINCOS and FTAN in hardware; the 68080's FMOVERZ, FMOVEURZ, FDBcc.L, and FMOVE.D with a data register |

### Not built

- MMU
- The new FPU encoding of Apollo's alpha cores. FP8 to FP31 and three operands in the older encoding are there with `FPU_BANK`
- TEX with compressed textures, the 64-bit SPLAT, PABS, CLR32, MOVS, MOVZ, MOVZ2, MOVE32 and Line A instructions
- SAGA: this is a CPU, not a chipset

The full list, with encodings and reasons, is in [doc/ISA.md](doc/ISA.md).

### Inside

- In-order pipeline of 17 stages with one or two pipes. A compare and the branch behind it can go together.
- Branch prediction: 1,024-entry, 4-way target cache, 4,096 direction counters, 16-entry return stack. A wrong prediction costs about 15 clocks.
- Instruction cache: 32 KB, 4-way, 64-byte lines. Self-modifying code and chipset writes into cached code are detected.
- Data cache: 64 KB, 4-way, 64-byte lines, write-through or copyback, with a 4-entry store buffer. 16 to 128 KB can be chosen.
- Pipelined FPU: one FADD or FMUL can start every clock and takes 5 to 6 clocks. FDIV takes 21 clocks, FSQRT 24, FSIN about 157.
- DIV.L takes 17 to 18 clocks.

### Main parameters

| Parameter | Default | Meaning |
|---|---|---|
| `PIPES` | 2 | 1 or 2 instructions per clock. The benchmarks below use 2 |
| `X080` | 1 | 0: behave as a 68040 where a 68040 and a 68080 disagree |
| `DC_KB` | 64 | Data cache size: 16, 32, 64 or 128 |
| `FINT_HW`, `FTRANS_HW` | 1 | FINT/FINTRZ and the sine group in hardware; 0: trap, as a 68040 |
| `FPU_BANK` | 0 | 1: FP8 to FP31 behind a BANK prefix; 2: three operands too, for `maggie.library` 5.0; 0: illegal instruction |
| `AMMX128` | 0 | 1: the 128-bit AMMX too. Needs `LSW=16` and `X080=1`; with 0 the core is the one without it, clock for clock |
| `LSW` | 4 | Bytes in one step between the data cache and AMMX or FPU: 4 or 16. 16 also makes 64-bit AMMX faster |
| `PAIR_V` | 0 | 1: an integer instruction can go beside an AMMX step. Needs `PIPES=2` and `LSW=16` |
| `PCR_MODE` | 1 | 68080 identification register: 0 never there, 1 after it is unlocked, 2 always |

All parameters are in [doc/INTERFACES.md](doc/INTERFACES.md). `FPU_DIV` and `XC7` exist, but only their defaults work.

## Benchmarks

This core ran with two pipes at 113.44 MHz. "Board" is a result shown on the screen of the real system on 26 December 2026.
**All Vampire V4 results are published by others.** They were not measured by this project, and the V4's core version is not known.
Integer results are close to a V4's; floating point is clearly behind.

### SysInfo 4.4

| | AP68080, board, 26 December | AP68080, board, 27 December | Vampire V4, 99.26 MHz |
|---|---:|---:|---:|
| Dhrystones | 183,045 | not noted | 181,468 |
| MIPS | 191.06 | 218.74 | 189.42 |
| MFLOPS | 14.08 | 20.41 | 94.49 |
| Chip RAM speed, against an A600 | 3.62 | not noted | 172.94 |

SysInfo's MFLOPS test never loads the FPU registers, so it calculates with NaN, the value they have after a reset. This core handles
NaN and infinity one at a time, in 10 to 12 clocks. With ordinary numbers in the registers, the same loop would give about 77 MFLOPS in simulation.

### AIBB 6.5

Index against an Amiga 600; higher is better. All with 68020 code.

| Test | AP68080, board | Vampire V4 | V4 clock | A4000/040, from AIBB |
|---|---:|---:|---:|---:|
| IMath | 560.57 | 480.66 | 99.26 MHz | 41.28 |
| FMath | 404.69 | 979.24 | 85 MHz | 214.39 |
| FMatrix | 145.26 | 216.98 | 85 MHz | 19.13 |
| Savage | 1,230.75 | 2,005.98 | 85 MHz | 246.41 |

The three floating-point rows do not compare exactly the same code: this core ran AIBB's "40 Math", the V4 ran "CP Math" in AIBB 6.8.

The other tests were run in simulation only, without wait states, interrupts or AmigaOS. The table gives **clocks per round, lower is better**,
so the difference in clock speed plays no role. The V4's clocks are calculated from its published 85 MHz results.

| Test | AP68080, simulated | Vampire V4 | AP68080 / V4 |
|---|---:|---:|---:|
| Dhrystone | 461 | 527 | 0.88 |
| EmuTest | 3,848 | 3,550 | 1.08 |
| InstTest | 4,509 | 3,653 | 1.23 |
| Sort | 7,654,211 | 9,719,269 | 0.79 |
| Matrix | 253,015 | 272,980 | 0.93 |
| Sieve | 329,284 | 253,849 | 1.30 |
| CplxTest | 9,459 | 6,594 | 1.43 |

Sources, methods and more results: [study/README.md](study/README.md), section E15.

## Resource use

On the XC7A100T with two pipes, the FPU, AMMX and 32 + 64 KB of cache at 113.44 MHz, in the last image run on the board:

| | CPU | Whole Minimig image | Device | Image fills |
|---|---:|---:|---:|---:|
| LUTs | 27,986 | 47,291 | 63,400 | 74.6 % |
| Flip-flops | 15,252 | 36,931 | 126,800 | 29.1 % |
| Slices | - | 14,724 | 15,850 | 92.9 % |
| Block RAM (36 Kbit) | 52 | 118 | 135 | 87.4 % |
| DSP blocks | 45 | 90 | 240 | 37.5 % |

Where the CPU's LUTs go:

| Part | LUTs |
|---|---:|
| FPU | 6,391 |
| Fetch, instruction cache, branch prediction | 4,202 |
| Issue and microcode | 3,355 |
| AMMX | 2,324 |
| Decode | 2,157 |
| Execute | 1,980 |
| Address stage | 1,816 |
| Data cache | 1,487 |
| Bit fields, multiply, divide and other units | 2,624 |
| Registers, write back, bus and the rest | 1,650 |

Built on its own, the core of 28 December needs 28,782 LUTs with two pipes and 24,520 with one. A 128 KB data cache costs 16 more block RAMs.

**The 128-bit AMMX** (`LSW=16`, `AMMX128=1`) adds 3,250 LUTs, 1,216 flip-flops, 2 block RAMs and 4 DSP blocks: the same core on its own in Vivado, 29,477 LUTs without and 32,727 with it, timing margin the same.
About 1,800 of them are the 16-byte path to the cache. `PAIR_V` adds 169 more. In image i19t (2 January 2027, all switches on, runs on the board) the CPU has 32,024 LUTs, the whole image 51,292 LUTs and 96.4 % of the slices.

## Integration

The top module is `ap68080` ([rtl/ap68080.sv](rtl/ap68080.sv)). The ports are described in [doc/INTERFACES.md](doc/INTERFACES.md)
and the rules for memory and caches in [doc/MEMORY.md](doc/MEMORY.md). `rtl/soc/ap68080_minimig.sv` in the Minimig repository is a working example of a wrapper.

Suggested order of work:

1. **Get the file list** from `tools/rtl_files.sh`. Include directories: `rtl` and `rtl/fpu`.
2. **Set `PIPES=1` at first** (the default is 2). It is smaller and has more timing margin. Go to 2 when the system is stable.
3. **Use one clock** for the core and the memory controller if you can. The core has a single clock and its port has no clock crossing.
4. **Connect the memory port:**
   - `mem_req` stays high until the last `mem_ack`, then goes low for at least one clock.
   - Every access is aligned; data is right-aligned.
   - With `mem_line` the core asks for 16 bytes: four long words, the addressed one first, then wrapping round.
   - A memory without bursts may answer with a single `mem_ack` and `mem_burst` low.
5. **Adapt the address map.** The function `region()` in `rtl/ap68080.sv` decides what is memory, what may be cached and what is a device. It is written
   for the Amiga. Other systems must change it.
6. **Report outside writes.** Pulse `snoop_stb` with the address in `snoop_addr` for each write to chip RAM by the chipset, so cached code stays correct.
7. **Connect the reset handshake.** Raise `rst_req`, wait for `rst_ack` with a time limit, then pull `rst_n` low for at least 16 clocks. Changed data in the
   cache is written out first, in at most 0.59 ms.
8. **Synchronise `ipl_n`** outside the core. Interrupts are autovectored; the one exception is `ipl_v20`, a level 4 by vector 20 (`doc/INTERFACES.md`). Tie it low if nothing uses it.
9. **Test in this order:** the core's own tests, a simulation of your system that boots the ROM, the netlist after synthesis
   (`syn/netlist_regress.sh`), and only then the board. Boot from a copy of your disk.

## Pitfalls

**Hardware**

- `mem_req` can rise at any clock edge. If you decode the address in a register, use the result only together with the request it belongs to.
  This mistake crashed Kickstart here.
- Never cache device registers, or data in memory that other hardware writes. Snooping covers the instruction cache only.
- Without `rst_req` a reset loses data that is still in the copyback cache. That can damage a RAM disk or a file being written.
- TAS, CAS and CAS2 do not lock the bus. Other bus masters can come in between.
- There is no 68040 pin bus (TS, TA and so on). The core does not fit a CPU socket without a bridge.

**FPGA tools**

- Passing simulation does not mean that the FPGA works: Vivado built some legal SystemVerilog wrongly. Run `syn/check_log.sh` on every
  synthesis log, and see [doc/TRAPS.md](doc/TRAPS.md), V1 to V11.
- Slices run out long before LUTs do. Watch both numbers.
- Do not synthesise the whole design for area. It broke timing here. Do it per block, outside the CPU's critical paths.
- Do not run synthesis and tests in the same checkout at the same time. The tests write `rtl/gen/` again.

**Software**

- Keep the PCR register hidden at boot (`PCR_MODE=1`). 68040.library 46.3 takes a CPU with a readable PCR for a 68060 and refuses to install.
- Some 68080 instructions that are not built do not trap. MOVS, MOVZ, MOVZ2 and CLR32 run as the 68040's MOVES in supervisor mode, and a program goes wrong without a message.
- With `-m68080`, vasm rewrites ordinary instructions into 68080-only ones. Use `-no-opt` where the exact instruction matters. vasm 2.0f encodes PCMPGE wrongly.
- Check programs converted with `elf2hunk`. It turned a branch over more than 32 KB into a jump to a wild address, which looks like a CPU crash:
  `m68k-amiga-elf-objdump -r program.elf | grep R_68K_PC32` must print nothing.

## Build and test

For Debian or Ubuntu, 64 bit.

```
sudo apt install git make g++ python3 verilator wget     # Verilator 5.032 is used here; at least 5.0
verilator --version
```

The test programs need the assembler [vasm](http://sun.hasenbraten.de/vasm/) (the `vasmm68k_mot` version). Its author offers a Linux binary; the source
code is sent by email on request, see the website.

```
mkdir -p ~/bin /tmp/vasm && cd /tmp/vasm
wget http://sun.hasenbraten.de/vasm/bin/rel/vasmm68k_mot_linux.tar.gz
tar xf vasmm68k_mot_linux.tar.gz && cp vasmm68k_mot ~/bin/
export VASM=$HOME/bin/vasmm68k_mot
```

From the root of this repository:

```
tb/run_unit.sh selftest                  # is the bench working?          PASS selftest
tb/lint.sh                               # Verilator lint                 LINT PASS
tb/build_decode.sh                       # every operation word           DECODE PASS
tb/run_unit.sh fetch +seeds=20 PIPES=2   # fetch unit                     PASS fetch
tb/run_unit.sh backend +seeds=20 PIPES=2 # back end                       PASS backend
tb/run_tests.sh                          # all test programs, in four memory modes: ALL PASSED
tb/run_tests.sh t_cache 't_ammx*'        # only some of them
```

`tb/run_tests.sh` tests two pipes by default; for one, put `DEFS="+define+PIPES=1"` in front of it. `JOBS=<n>` sets how many simulations
run at once (default 2), `VJ=<n>` how many compile jobs.
The programs for the 128-bit AMMX (`t_v128_*`) skip themselves without it; with it: `DEFS="+define+LSW=16 +define+AMMX128=1" tb/run_tests.sh`.

Optional:

```
export VBCC=/opt/vbcc                    # a vbcc installation, for the C benchmarks
tb/run_bench.sh                          # Dhrystone and Whetstone
DEFS="+define+X080=0 +define+FINT_HW=0" tb/run_cputest.py <corpus> --full --sample 300:24    # WinUAE's cputest, 68040 data
syn/ooc.sh <name> ap68080 8.815 PIPES=2  # fit of the core alone with Vivado 2023.2, results in build/syn/<name>/
syn/check_log.sh build/syn/<name>/vivado.log
```

On the sampled cputest corpus 7,722 of 7,745 parts pass. The other 23 are listed with their reason in
[tb/corpus_exceptions.txt](tb/corpus_exceptions.txt): the test generator expects something there that a real 68040 does not do.

| Document | Contents |
|---|---|
| [doc/ISA.md](doc/ISA.md) | Instruction set, differences between 68040 and 68080 |
| [doc/ARCHITECTURE.md](doc/ARCHITECTURE.md) | The pipeline |
| [doc/INTERFACES.md](doc/INTERFACES.md), [doc/MEMORY.md](doc/MEMORY.md) | Ports, caches, coherency, reset |
| [doc/VERIFICATION.md](doc/VERIFICATION.md) | How the core is tested |
| [doc/TRAPS.md](doc/TRAPS.md) | Mistakes already made |
| [doc/FEASIBILITY.md](doc/FEASIBILITY.md), [doc/BUDGET.md](doc/BUDGET.md) | What fits, what does not, and why |
| [plan/README.md](plan/README.md) | Open and finished tasks |

## Licence

The whole core is free software under the **GNU General Public License, version 2 or, at your option, any later version**; see [LICENSE](LICENSE). If you distribute a bitstream that contains this
core, the GPL applies to it: you must offer the matching source code as well.

- New files are marked `SPDX-License-Identifier: GPL-2.0-or-later`.
- `rtl/ap68040_*`, `rtl/fpu`, `rtl/gen`, `tools`, `tb/asm` and the scripts around them started as parts of the AP68040, Copyright (C) 2026 Adam Polkosnik, "GPL v2 or later".
  They came from its [pipelined version](https://github.com/ranzbak/AP68040-pipelined).

Thanks to Adam Polkosnik for the AP68040, to Toni Wilen for WinUAE and its CPU tester, and to the Apollo team for documenting the 68080 in public.

## No warranty

This project is still under development. It comes **without any warranty**, not even that it is fit for any particular purpose; see sections 11 and 12 of
the [LICENSE](LICENSE).

**You use it at your own risk.** A fault in a CPU core can damage the data on your disks, and an FPGA that gets too hot can fail.
Make backups, try new images with a copy of your disk, and watch the temperature. Do not use this core where a failure could hurt someone or cause serious damage.
