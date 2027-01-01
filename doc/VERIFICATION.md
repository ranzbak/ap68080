# Verification

## 1. What carries over from the AP68040

Source tree: `/home/paul/work/fpga/Xilinx/artix7/AP68040-queue12` (branch queue12). Copy with history notes into
this repository under the same paths (task T002).

| Asset | Path there | Use here | Change needed |
|---|---|---|---|
| Directed programs, 117 files, 525 runs with the bus configurations | `tb/asm/*.s`, `tb/run_tests.sh` | The base regression. | The bench's bus slave is replaced by the core's new memory port (ARCHITECTURE "Memory port"). Programs that test the MMU, the 68040 bus pins or snooping by another master are dropped; the list is `tb/dropped.txt` (section 2). |
| Exhaustive decoder check (every operation word against the pattern decoder) | `tb/build_decode.sh`, `tb/tb_decode.sv`, `tools/isa.py`, `tools/check_isa.py` | Unchanged for the 68040 table, and the same for the tables inside `ap68080_decode` with `X080` 1 and 0; extended with the 68080 forms of ISA.md. | new rows |
| Decoder and sequencer against the AP68040's (T014) | `tb/unit/tb_useq.sv`: `tb/run_unit.sh useq [X080=0] [+seed=<n>]` | Both cores decode the same 600,000 instructions, every operation word at least three times; what their micro-operations do must be equal. Not compared: the 68080 forms the AP68040 does not have (`differs`), of which only the vector is checked. Before that a list of 259 instructions that must run or trap (`ISA.md` sections 3 and 4). A new 68080 row of `ISA.md` gets its line in that list. Both sides read the same microcode ROM and entry table: a wrong word in them is not found here but by the directed programs. | new |
| cputest corpus replay (WinUAE cputest data for the 68040) | `tb/run_cputest.py`, `tb/tb_cputest.sv`, `tools/cputest/` | **The yardstick for "100 % 68040".** | bench port only |
| Oracle (Musashi-style dump for comparison) | `tools/oracle/dump68k.cpp` | Seed of the reference model, section 3. | |
| Random dual-issue programs | `tb/run_dualrand.sh`, `tools/dualrand/gen.py` | Becomes the pipe-count differential: the same random program with `PIPES=1` and `PIPES=2`, every checkpoint equal. | generator gets memory operands and fusable pairs; `UNITS=1` (T028): lock step instead; `UNITS=0`: these programs in lock step |
| AMMX tests | `tb/asm/t_ammx*.s`, `tb/tools/gen_ammx.py`, `sw/ammxtest` | Unchanged; new rows for the instructions ISA.md marks "build". | |
| 68080 integer additions (T030) | `tb/asm/t_x080_<row>.s`, `t_x080_off.s` (`X080=0`) by `tb/tools/gen_x080_rows.py`; `t_x080_rnd.s` by `gen_x080_rnd.py [seed] [instructions]` | One program per row of ISA.md 3.1, made of the unit tests of the model (`ref/test_x080.cpp`, values from the manual): D, A, B, E registers, accumulators, flags, memory, vector and PC compared. The random program checks nothing itself: lock step, `+irq=rand`. | new |
| Decoder of the 128-bit AMMX, `AMMX128` (T087) | `tb/unit/tb_v128dec.cpp`: `tb/run_unit.sh v128dec [+all] [AMMX128=1'b0]` | Every second word behind `$FE00` to `$FFFF`, one register of every mode (`+all`: all eight), against the reference model (line F or not, in both forms) and the table (routine, steps, size). With `AMMX128=0` nothing of the 128-bit form may decode. Then the words behind `$04C0`, `$0AC0`, `$0CC0`, `$0EC0`: a VMOVE16 or its like, a CAS, CMP2 or CHK2, or vector 4, and how long. TEX and REX: also the third word, every value behind ten of them, and which registers of the wide file are loaded first. 80 s. | new |
| Masked 16-byte stores into a write-protected region (T087) | `tb/asm/t_v128_wp.s` | STOREMask, VMOVE16.bm, .wm, VMOVE16C and VMOVE16 from memory to memory, from 15 bytes in front of the border to 16 behind it, seven masks, also an empty one: fault address, SSW, address register, memory. Also with `LOCK=1`. | new |
| A store of D0-D7 close behind the AMMX step that makes the register (T087) | `tb/asm/t_v128_late.s` | 0 to 7 fillers between them, integer instructions or AMMX steps: the lower half comes from the unit (r, a clock later r4) until the integer file has it. Also with `LOCK=1`. | new |
| TEX, REX (T087) | `tb/asm/t_v128_tex.s`, `tb/asm/t_v128_texflt.s` | Every register as Dm and as Dn, both modes, X = Y, and what follows a TEX; then a bus error at the byte, a trace and an interrupt at every clock: a handler sees the registers in front of the instruction or behind it. Also with `LOCK=1`. | new |
| Address registers of the 128-bit lists and moves in a handler (T087) | `tb/asm/t_v128_lflt.s`, `tb/asm/t_v128_mvflt.s` (without `LOCK=1`) | Lists: a bus error in every long word, with base, index and A7 on the list; the result is that without an error. Moves: a bus error in every long word around source and destination, a trace, an interrupt at every clock; 20 forms, also with one register for both addresses. | new |
| Register lists of the 128-bit AMMX (T087) | `tb/unit/tb_vlistt.cpp`: `tb/run_unit.sh vlistt [+passes=<n>]` | Every StartReg and Count of the six lists in every mode, the walker's uops run on registers and a memory, against the reference model; every list also stops at a random transfer and starts again. | new |
| FINT, FMOVERZ (T036) | `t_fint.s`, `t_fmoverz.s` by `tb/tools/gen_fint.py [rz]` | Results by exact fractions on the host: every place of the binary point, ties and their neighbours, special values, in the four modes; FPSR, `INEX2` enabled, denormal operands. `$F2E8` bit 4 tells a program that the core has FINT. | new |
| FSIN, FCOS, FSINCOS, FTAN (T072) | `t_ftrans.s` by `tb/tools/gen_ftrans.py` (from `t_ftrans.in`); `t_ftrans_dep.s`; `sw/fpacc/run.sh` with `SIM=`; `DEFS="+define+FTRANS_HW=1"` | 1,120 operands, bits from the model, each held against the exact value and the FPSR rule before it goes into the table; raw operands from memory, formats, enabled exceptions, an interrupt at every point. The dependency program is for lock step. `$F2E8` bit 7 tells a program that the core has them; without, both pass. | new |
| FP8 to FP31, three operands (T082) | `t_fpbank.s`, `t_fpbank3.s` by `tb/tools/gen_fpbank.py` (from `t_fpbank.in`); `DEFS="+define+FPU_BANK=2"` | Instructions as words, results by a model of its own in the generator (fractions, rounded to 53 or 24 bits): every operation with low and high numbers in every place, every format and address mode, what `maggie.library` 5.0 has, chains that depend on each other with numbers whose low bits are the same; all 32 registers compared after each block. By hand: enabled exceptions and the frame, an interrupt and a trace at the prefix, the functions of T072 between, FMOVEM, FRESTORE, what must trap. `$F2E8` bits 14:13 tell a program what the core has; without, vector 4 at the prefix. | new |
| FPU programs and the FPU pipe bench | `tb/asm/t_fp*.s`, `tb/tb_fpu_pipe.sv` | The import keeps them unchanged for the imported FPU, which stays as a reference. For the 53-bit FPU: section 2a. | expectations with more than 53 mantissa bits |
| Benchmarks | `tb/run_bench.sh`, `tb/c/` | Dhrystone and Whetstone; the acceptance numbers of the performance tasks. | |
| Out-of-context scripts | `syn/vivado_ooc.tcl`, `syn/paths_by_module.py` | Base of `syn/` here; `study/vm/ooc.tcl` is the small-module form. | |
| SoC benches in the superproject | `sim/ap040_bridge`, `sim/ddr3_cpu` | Reused for the wrapper (T022, T040). | |

## 2. The 68040 yardstick

Run with `X080=0` (ISA.md section 6), `FINT_HW=0`, `FTRANS_HW=0`.

| Suite | Must pass | Named exceptions |
|---|---|---|
| cputest 68040 corpus, sampled (`tb/run_cputest.py data040.zip --full --sample 300:24`) | every slice | (a) The 23 slices the AP68040 fails and a real 68040 fails too: BasicFPU FADD.L/0001, FNEG.B/0002, FSNEG.S/0002, FSNEG.X/0007; ODD_EXC CHK/DIV*/TRAPV and ODD_IRQ EXT/SWAP (AP68040 `doc/STATUS.md`, "Known corpus failures"). (b) Slices whose expected result involves the MMU registers: Basic MOVEC2/0001 and Default MOVEC2/0001 (one test reads TC back), found by running the MOVEC and F-line slices on the AP68040 with its MMU registers forced to the EC040 behaviour of ISA.md section 4 (`tb/ref040/`); the corpus has no PFLUSH or PTEST. All names with their reasons: `tb/corpus_exceptions.txt`. It also has the number of mismatches the model finds in each: any other number fails the run. No other exception is accepted. |
| cputest, full (hours, on the VM) | same | same; at milestones M2 and M5 |
| Directed programs | all that remain after T002 | 31 of 117 dropped, 86 kept (5 of them measurements, `bench_*`): `tb/dropped.txt` has the names and reasons (MMU faults and remapping; 68040 bus pins; another bus master). Six kept programs lost single tests, named in their first line: `t_exceptions`, `t_cache`, `t_cache2`, `t_cbsplit`, `t_btic`, `t_xinv`. The kept set passes on the AP68040 behind this port. `t_ec040` (T003) is new: on the AP68040 it passes with `X080=0`; with `X080=1` its 15 rows with user-mode MOVEC reads fail there, because the AP68040 allows those only for ACC0/1. |
| Decoder check | DECODE PASS | none |

Each integer task has its own part of these: the programs in `tb/sets/<name>.txt`, the corpus instructions in
`tb/sets/<name>_insn.txt`. `int_direct` (T015): the rows of `tools/isa.py` with `ucode` = 0.
`tb/asm/t_ea.s` (from `tb/tools/gen_t_ea.py`) has them with every addressing mode and size, and all forms of the full extension
word; `tb/asm/t_ea_line.s` has operands, pointers, stack and long instructions over line and 4 KB boundaries. The final
checksum of both comes from the AP68040.

`t_pcr` (T043) has the same rows for a hidden and a visible PCR and reads from `$F2E8` which it is: run it with `DEFS="+define+PCR_MODE=<0, 1, 2>"`.
`sup` (T017): the supervisor model. `t_irq_fuzz` raises interrupts at random clocks (`+irq=rand`; the bench counts them and fails when
one is answered twice), `t_exc_places` has every kind of exception behind every kind of busy pipeline, in user and
supervisor mode, with T1, T0 and without trace.
`t_vec20` (A02 of the superproject): a level 4 by vector 20 beside another by autovector 28, one coming while the other is recognised, going away before it is taken, with pins that change a clock apart, under every mask that matters and in STOP.
`t_irq_fuzz +irq=rand +v20` has it as an eighth source; the bench knows which source waits, so a wrong vector is an interrupt taken twice.
**Nothing changed with a switch off**: `tb/run_same.sh <other checkout> [programs]` runs that checkout's core beside this one and compares every output at every clock, as the netlist run does (section 6).
**Region maps.** `tb_ap68080.sv` has two (`$F180`, `+amiga`): all fast RAM, and an Amiga's: chip RAM at 0, fast RAM at `$01000000`, a device
at `$00DFF000`. `t_region` (T020) uses the second and compares a log of the device's accesses. With bit 1 chip RAM goes up to `$7FFFFF`, bit 2 mirrors the memory there (`t_chip8m`). Any program can run with `+amiga`: then all its data
is noncachable.
**Cache modes** (T020). The bench's memory is there again at `$01000000`, `$02000000` and `$03000000`, the whole megabyte. `t_ttmode` gives each copy its own mode and so sees
what memory holds and what the cache does. It must not ask which line was evicted: the reference model has 16-byte lines. `+cb`: everything but the bench's
page is copyback; `t_sbcnt` (looks at memory through an alias) fails with it. `tb_backend` draws the mode of every access
at random, and DE, and ends every seed with a push of all lines and a compare of memory.
**Bus errors** (T023). `$F2E0` = an address: every access to that long word ends in a bus error until the register is 0. `t_berr` has the frames; `t_berr_sweep` runs 30 small programs
once for each long word of their data and code with an error there, in three cache modes, and compares registers, flags, FPU and memory with the run without an error; its table says which
long words must give an error. The cputest corpus has no bus errors (its AE groups are address errors): `tb/sets/buserr_insn.txt` runs the instructions whose routines or restart T023 changed.
**Line fills** (T024). `tb_fill` is the whole core with random programs of loads, stores, CPUSH and CINV on a few lines, most of one set, with chipset writes to the line that is on the bus and
with bus errors that come once: an access error may name only an operand that holds the bad long word. `bench_miss` and `bench_nocache` are measurements that check their sums: clocks of loops that miss, and without the caches.
**Interrupts in CPUSH** (T074). `t_cpushirq`: an interrupt at the clocks of CPUSHA and CPUSHP, DC and BC, with eight handlers (stores, CPUSHA and CPUSHP of their own, DE off, write-through, a jump behind the
CPUSH), interrupts without end, trace, level 7, a bus error on a push, STOP and RESET behind it; memory is read through a noncachable alias. `$F2B8` (read) is the clock in which `$F148` or `$F16E` raised the
level: more than 567 clocks (5 us) to the handler is an error. So it runs with `+slowack=15` where other programs run with `+noburst`. It is not for the lock step, for it looks at stale copies on purpose;
`t_cpushcode` and the random programs with `+irq=rand` are (point `flush again`). `bench_cpusha +cb` measures.
**A unit behind the data cache** (T083). `tb/run_unit.sh extw +seeds=20 +first=1`: the whole core with `EXT_WRITER=1`, random programs that draw with a unit in small, up to 100 jobs waiting, interrupts, a store
posted behind the port, against a model; `+nofence` is the fault of a wrapper that starts a job too early, `+close` that of one whose `ext_stb` comes in two clocks running; both must fail. `+drops` aims jobs at a line of a set that a
CPUSHP or CPUSHA looks at just then (mutants 75 and 76); `+unsafe` (MAP=1)
lets the unit drop changed lines, which only happens if a program breaks the unit's rules: they are lost, and a push writes nothing else for them (mutant 77). It counts what has happened and fails if that is too little. `t_extw` (directed: the push, that it
keeps the lines, its latency, the way back to copyback) has nothing to test without `DEFS="+define+EXT_WRITER=1"` and passes. `bench_extw` measures.
**A screen unit behind it** (S04). `tb/run_unit.sh extw SCREEN=1` adds a screen to those programs: its registers written by the program and by a Copper, "the screen" reads memory behind the cache while the picture is held,
no dirty line may exist while the cache says that memory is up to date, and in every fifth seed nothing names a picture, so there may be no push at all. `t_screen` (directed; `DEFS="+define+EXT_WRITER=1 +define+EXT_SCREEN=1"`):
every store that names none, every kind that does, hold and end, the last clock of write-through, interrupts in the push and beside a harmless store. In the whole machine: `sim/kick`, `ROM=eaga`, of MinimigAGA_TC64.
**The map of blocks** (T086). `tb/run_unit.sh extw MAP=1 [SCREEN=1] [SOUND=1]`: fast RAM in four blocks and the card in one, two of them 4 MB apart, jobs whose names are far in front of what they use, written in any order, in halves, or not
again; a screen unit with a length that is junk for a while; a sound unit that asks for lines, also in long pushes and beside reads that take up to 3,000 clocks (an answer may take 1,000 clocks here, 2,000 where the memory is slow and has no bursts, the waiting behind stores into other lines included; of the fills only one may go in front of a question; mutants 45 to 70). `+gap=<n>` asks again n clocks after every answer, `+cinv` puts CINVP in, `+rstq=1` a reset at any clock, `+big` long pushes (MAP=1), `+lim=<clocks>` lets a program run longer (`+gap=0` needs 60,000,000). `+sndq=<n>` on `tb_ap68080` (`DEFS="+define+EXT_SOUND=1"`) asks beside any program for lines that it has just stored into. Wrong data is a line "the sound reads". These programs count bus beats or clocks, which the questions change, and are expected to fail with it: `t_cache2`, `t_cbsplit`, `t_cmodes`, `t_fpmove_clk`, `t_overlap`, and at very short gaps (`+sndq=10`) `t_dedis`; `t_ammxi` then only runs out of time.
In `t_cmodes` test 8 may also read the stored value: the sound had the line written before the CINVL, which is allowed. Looked at from inside: no dirty line in a marked block, no dirty line dropped. `t_map` (`DEFS="+define+EXT_WRITER=1 +define+EXT_SCREEN=1
+define+EXT_MAP=1"`): which of 15 blocks a job, a chain or a picture marks and pushes, by a table; interrupts at every clock around names and starts. `t_extw` has nothing to test with `EXT_MAP=1`, `t_screen` runs its lists of modes and addresses only. Both need `EXT_IDLE=12`: with another
value in `DEFS` `run_tests.sh` builds a simulator of their own, without it they stop at number 50. With `LSW=16` they expect "everything" of a 64-bit store into the units' registers. `bench_map` measures: loops of the CPU beside a running job, and ten pictures with three
targets in turn; without `EXT_MAP` it gives the figures of write-through for everything.
**The map's adversary** (T086, the bench of its critic). `tb/run_h01crit.sh [PART=dir|rnd]` (`tb/unit/tb_h01crit.sv`): an address 0 to 1,600 instructions behind a new mode, with the interface as it is and as it once was described
(`+gate`: `scr_all` low while `ext_busy` is low); a new mode of the Copper in front of the CPU's address; a copyback store over two lines beside the core's own push, then a job that writes into the second line; pushes with 25 to 100 % dirty lines that are interrupted every 700 to 8,000 clocks; random
programs of all of it. After every change of the push or of `g_map`, with several hundred seeds.
`PART=real|realrnd|8` to `13` (`tb/unit/tb_h01real.sv`): the same with the real screen unit, `eaga_prog.v`, `eaga_regs.v` and `eaga_raster.v` of MinimigAGA_TC64 (`EAGA=<its rtl/eaga>`; by default `../../rtl/eaga`, where this core is its `lib/AP68080`; without them the
script fails, it does not skip). Cases 9 and 10: the Copper writes the modulo while the CPU's address waits for its push, or behind the last look at it, with an interrupt at every clock around that. 11 and 12: a picture is named in the clock in which the marks end, and around it; the fills are searched over a range, and
the run fails if none meets the clock. Mutants 40 to 44 are caught by these cases only. Case 10 also stops the CPU between the last
look at the address and its store: with one question of the sound's (`+snda`, `SOUND=1`) or with the fetch of a changed line behind the flip (`+pre +fd +fg`), while the Copper writes a longer mode or modulo; with a new length every `+cper` clocks the
store must still go out. The last line of a run says how long such a store has waited, and how old the oldest permission was (5 clocks: nothing stopped it); `+ixp`, `+cxp`: an interrupt and a new length so many clocks behind it. Mutants 71 to 73.
**An option that is off** `syn/same_core.sh`: this core and an older one side by side on the programs, every output compared at every clock; `FAULT=` plants one, which must be found.
**Units beside the pipeline** (T028). `tb/unit/tb_backend.sv`: seed 0 has every kind of late result in front of every kind of reader or
writer, 0 to 9 clocks apart, the other seeds mixes of unit and ALU uops with wrong predictions and replays. `t_late` has every such unit 0 to 4 instructions in front of
every trap, also traced and with `+irq=rand`. `t_overlap` checks the clocks of 59 loops: a wait too many fails as well as one too few. `t_brpair` (T084) checks
the clocks of a branch that is resolved a clock behind another one and has been taught the wrong direction.
**Vector 55 for an operand that is not there yet** (T085). `t_fpu_lateden`: 14 ways to make FP5 denormal, 29 operations that read it, 11 states of the FPU before and 8 things between the two, put together in memory; each must do what it
does with a read of FPSR between all parts (an FNOP does not wait for the FPU's state machine). It takes one of 17 combinations; `STEP` = 1 takes all 35,000 (some 10 minutes in lock step). Run it after any change of `jam`, `ns`, `nmw`, or of what RR holds back.
**The media unit with both forms** (T087). `tb/run_unit.sh ammx128 [+n=<instructions>] [+verilator+seed+<n>]`: whole instructions of 64 and 128 bits in every
order, as the uops of the microcode, as close together as issue may send them or with gaps of junk, stores held in WB now and then, against a model of
its own: Apollo's example of each instruction, corner values with all equal registers, then 200,000 at random, in which each of the 91 kinds must have followed each
other and every register must have been every operand. `tb/ammxv_faults.sh`: 36 planted faults, each found (those of the moves: `tb/v128_faults.sh`). `tb/run_unit.sh ammx V=1`: its 64-bit form against the AP68040's unit.
**An integer instruction beside an AMMX step** (`PAIR_V`, T087). `tb/asm/t_pairv.s` (written by `tb/tools/gen_pairv.py`): 60 random blocks, each once so that it runs in pairs and once with a NOP behind every
instruction; registers, flags and memory must be the same. `tb/pairv_faults.sh`: 8 planted faults, each found in lock step by it or by `tb/run_v128.sh`.
**FPU stores over a line's end** (T087). `t_fpx` (written by `tb/tools/gen_fpx.py`, from the critic of the merged cache): 450 FMOVEs of all sizes that wait in EX for their conversion, with either line here, pushed out or asked for just before, read back through the cache and from memory. It finds `xse` moving on although EX waits, which `tb_dcw` and `t_fpstore` do not (`tb/lsw_faults.sh`).

**Lock step with `LSW=16`** (T087). An access of up to 16 bytes that fails: `lock_tap.sv` takes the address of the error from the bus, not from the core, and the model writes a store of 8 or 16 bytes whole or not at all.
`tb/lock_faults.sh`: one planted fault for each, both found.

**Divide** (T065). `tools/divrom.py check`: the table's error over every divisor, and from it the proof that one correction is enough. `tb/run_unit.sh div`: the unit against the simulator's division,
all dividends of 14 bits by all divisors of 8, signed and unsigned, then random ones with corner values at full width. The limits on the clocks of every form are loops 25 to 31 of `t_overlap`.
**Lane 1 of the decoder** (T060). `tb/build_decode.sh`: every operation word that the predecoder lets into lane 1, with six sets of words behind it, gives the same record as in lane 0;
`tb_ap68080` counts the pairs that commit at $F2F8, and `t_s1fwd` asks for them. `t_pair`: what comes between the two of a pair in a program (access errors of either, trace, interrupts
at every distance), passes with one pipe too.
`t_pairst` (T069): the same for a store, a MOVEA.L Rn,An, the end of a MOVE from memory to memory or a PEA, NEG and NOT in slot 0: also the store's code right behind it, another exception behind
the store, the addresses and loads that follow; and that the pairs are there (the options are in $F2E8). `+pairlog` and `tb/tools/pairs.py`: which rule kept two instructions apart, how
often, and the most that it costs.

**Pairs** (T060b). `tb_backend PIPES=2 +events=-1`: random pairs, units between them, and something that comes between or behind the two uops: a store into code, a forbidden
access, an interrupt, a trace of every instruction, a jump to an odd address. The bench plays the front end and offers only slot 1's uop after a cut. It checks the PC, flags and address of
every frame, that each uop commits once, that no device byte is read twice, and that the fetch unit hears of each branch once. `PIPES=1 +flat` runs the same programs with one pipe.
**EXG** (T066). `t_exg` (`tb/tools/gen_t_exg.py`): a line of 900 instructions, more than half of them EXG, all 192 operation words, each beside instructions that use its registers at once. A table has a sum over
registers and flags for each address in the line; every handler compares it with what it finds. Traced, interrupted at all distances, a bus error on every load; in user mode, with ISP and with MSP. `tb_backend` has the distances
one by one with their clocks (seed 0) and EXG among its random uops, `t_overlap` 40 to 43 the clocks.
**FPU stores without a unit** (T068). `t_fpstore` makes every store twice, with no exception enabled (the short way) and with BSUN enabled (the old one): memory, FPSR and FPIAR must agree, for
13 by 13 operands, FMOVE.S, .D, .X and FMOVEM, the four rounding modes and every offset in a cache line.  First: FMOVEM to an address it may not write takes the F-line exception. `t_berr_sweep` has a bus error on each long word of them. `t_fnop`: FNOP with and without
something pending, also when the branch cache has a "taken" for its address. `t_fpmove_clk`: limits on the clocks of each.
It also stores a denormal number with FMOVE.X at every place of a line and checks the address in the frame of vector 55. Random seed 560 found that one: the check of a store has an address and no access,
and when it was rejected `ap68080_dcache.sv` took a long word at the end of a line for an access in two halves, so that the replayed check got the address plus 4.

**FPCR and FPSR beside the pipeline** (T080). `t_fpcr`: 20 operations in a row, each behind a write of FPCR with another mode and precision, once with no exception enabled and once with BSUN enabled (which makes every
instruction wait for the one before): registers, memory and FPSR must agree; FPSR read 0 to 15 instructions behind an operation; three additions with known results. An exception switched on and off between two operations,
taken by every kind of instruction that can come next; NULL frames; every address mode. 15 planted faults, each found. `fpu53` has the write as a request between any two commands.

**Stores of an integer in the pipeline** (T080). `t_fpint` has a table of 356 rows from `tb/tools/gen_fpint.py`, which works with exact fractions: every format and mode, the limits, one beside them, halves, ties, infinity, NaN
(FMOVERZ and FMOVEURZ: `t_fmoverz`). Each goes to Dn (upper bits), to memory at every place of a long word and across a line, behind the operation that makes it, and between two writes of FPCR as a compiler has it; once with no exception enabled and once
with BSUN enabled, which is the old way. FPSR is compared each time. A denormal takes vector 55. `t_berr_two` (306 to 308) stores to a protected region: the handler finds FPSR
and FPIAR as they were (random seed 294 found that; two planted faults, both found); 309 to 314 (T081) do the same for FMOVE.S, .D and .X, and check the status of the next stores. `fpu53` mixes them with other commands and gives each its END.

`t_fpstway` (C04; random seed 51024 found the case): an integer's store whose access is issued again while a store of another format behind it has already chosen the old way, so that the unit does the integer once more. 15 numbers, every
format and mode, the integer in a line that is not in the cache or across two; memory, FPSR and FPIAR as with BSUN enabled. `tb/way_faults.sh`: the check in `ap68080_units.sv`, that the uops of a store go the way of its CHK, finds three planted faults.

**FBcc as a branch** (T081). `t_fbcc`: behind each of 31 kinds of instructions in front, an FBcc and behind the same ones an FScc, which still waits for FPSR; both must decide alike and leave the same FPSR. All 32 conditions behind FCMP
and FTST from every kind of operand, with 34 pairs of operands (less, equal, greater, zeros, infinities, NaNs, too large for the pipeline), a denormal; eight conditions behind everything else that sets the condition codes, behind a compare that is
thrown away and with 0 to 12 clocks in front of the compare; BSUN enabled; trace; interrupt handlers that use the FPU. `t_overlap` 24 and 54 to 58 check the clocks. 15 planted faults, each found by one of the two. The random
generator has a compare with its FBcc in 22 of 100 FPU places.

**FPU operations beside the pipeline** (T029). `t_fpu_dep` writes its code at run time: 14 producers of an FP register, FPSR, FPCR or FPIAR in front of 17 readers, 0 to 8
instructions apart, then chains of 24 drawn ones; random operands (a third no ordinary number), random FPCR, traps, trace, and with `+irq=rand +timeout=30000000` a task switch in
between. In lock step only: the program itself just compares two runs of the same code.
`t_fpu_opnd` (T046): one operand (zero, denormal, unnormal, ordinary, each group of bits that the test in EX takes together) from memory or Dn, forwarded or not, and right behind it an integer
instruction, a branch, a store, a late result or another FPU operation; it checks itself that the trap comes once and that everything around is done once.
`UNITS=1 tb/run_dualrand.sh 1 200`: random programs with a third of unit instructions, in lock step. With two pipes (the default), and `UNITS=0` too, they are
the best test of slot 1's forwarding: nearly every one has all its sources, of the programs of `tools/rand` one in 30.
**FDIV and FSQRT** (T067). `tools/fdiv.py` makes their table and proves the bound; `tools/fdiv.py model <n>` runs the unit's integers against exact arithmetic. `tb/run_fdiv_old.sh [+n=<operations>] [+seed=<n>]`
compares the FPU with the one before T067 (from git), one operation at a time: every precision and mode, exceptions enabled or not, operands from registers, memory and BUSY frames, quotients and roots
that are exact, a tie or one unit beside; outcome, vector, all 64 result bits, FPSR and the state frame must be equal. It prints the clocks of both. A table entry that is a little off can escape random
operands; the proof covers it, and the script checks the file against it first.
`int_all` (T016) adds the instructions with routines of their own. Their programs, `t_movem`, `t_bf`, `t_bcd`, `t_muldiv_mul`, `t_muldiv_div`, `t_cas`,
`t_chk2`, `t_move16`, `t_frame` (LINK, UNLK, RTD, RTR, TAS, MOVEP) and `t_mix` (sequences of them), come from
`tb/tools/gen_t_ucode.py`: every case loads all registers, runs one instruction and adds registers, CCR and 256 bytes round a
4 KB boundary to a checksum that comes from the AP68040. `t_move16u` (unaligned MOVE16) has two of them, for its result depends on
`X080`: run it with both values.
`ammx` (T032): `t_x080_ammx`, `2`, `3` and `t_x080_ammx_trap` are the model's unit tests (values from the manual) as programs, from `tb/tools/gen_x080_rows.py`;
`t_ammx_ops` has 1,000 operands for each instruction, `t_ammx_rand` random AMMX between integer code, both from `tb/tools/gen_ammx.py`, whose
`rand <seed>` gives more of them. `t_ammxi` tests every instruction case by case, also on a real machine (`sw/ammxtest`).
`tb/sets/int_wait.txt` lists programs that wait for a later task, with its number. They run and may fail (`WAITS`) without failing the set; one that passes
does fail it, until it is off the list.
**The corpus as a long run** (T019): `tb/vm_corpus.sh`, sampled or whole, in 1,000 pieces of about the same length. It stops after `MIN` minutes, and the next run, also on another VM, goes on
where it stopped; its head has the commands. A change to the core, the bench or the model starts it from the beginning.


With `X080=1` the same suites run again; the only slices that may differ are those of ISA.md rows C7, C8, C9,
C10, C15, C21, listed by name, with their mismatches and rows, in `tb/x080_slices.txt`. There the corpus is no yardstick any more, so `tb/run_cputest.py` runs the
reference model on the same job (`+x080`) and compares **round by round**: every mismatch of the core must be one of the model with the same values. A
round that differs from the corpus gets its row from its instruction (`conflict_row`); one without a row fails the slice, whatever is listed. The model carries the E, B and accumulator
registers from round to round, as the core does: the monitor program does not know them.
`--shard K/N` splits a run, `--skip-log` goes on where one stopped.

The rows themselves: `t_conf_c7`, `c8`, `c9`, `c10`, `c15`, `c21` (frame: `tb/asm/conf.i`). Each has a 68040's and a 68080's expectation for every check: run them with `X080=0` and `X080=1`.

## 2a. The FPU (53 mantissa bits, decision D6)

The corpus and some directed programs expect results with 64 mantissa bits. They stay in use, by this rule, applied
per test case by a script, never by hand:

- Frames, other integer results, FPIAR, branches, vectors: compared as on the 68040, always.
- FP registers, FPSR and what an FMOVE from a register stores (also into Dn): compared with the corpus when every FP
  input and the expected result of the case fit in 53 mantissa bits. Otherwise the reference model decides
  (`tb/run_cputest.py` through `ref_cputest +expect=`): an FP register cannot even hold the operand of such a case. A case in which both apply and disagree is printed: it is a
  double-rounding case or a defect, and Result explains each kind.
- The number of cases decided each way is printed. A run in which the corpus decides none is a failed run.

References for the arithmetic itself (T026), in order of rank; all must agree:

1. The imported 80-bit FPU with FDADD, FDSUB, FDMUL, FDDIV, FDSQRT on operands of 53 bits: same bits for every result
   in a double's normal range.
2. The host's x87 unit with precision control set to 53 bits: it has the same 15-bit exponent.
3. SoftFloat's `floatx80` with a rounding precision of 64 (a double's mantissa, extended exponent). Known 68040
   differences (tininess, NaN payload) are listed in the test, not ignored.

## 3. Reference model and random programs

**A directed program about distances must run its code from the instruction cache**: in a loop, or with the line loaded before (`warm` in `tb/tools/gen_v128.py`). Code that runs once is fetched
while it runs, and the wait hides most short distances: two planted faults of T087 went unseen that way. `tb/tools/path_met.py` counts which distances came.

**One fresh operand at a time is not enough**: a wait that one operand lifts can be missing for the other one (T087: STOREMask wrote with an old mask when its data register *and* its mask had just been made,
by different units). `tb/tools/gen_v128two.py` makes every operand of every step by every kind of maker, 1 to 4 places in front, always two operands at once: `t_v128_two*` and `t_path_two*` (the 64-bit form, also
without `AMMX128`) are a choice; `GEN=two tb/run_v128.sh 0 120` and `GEN=two64 tb/run_v128.sh 0 40` are all of them, due after every change to the cache path or to a wait in RR.
`GEN=twotex tb/run_v128.sh 0 16` is the same for TEX and REX.
`GEN=vflt tb/run_v128.sh <seed> <number>` (`tb/tools/gen_vflt.py`, the critic's) runs random code with lists, masked stores and moves undisturbed, and again with a bus error in one of its long words, an interrupt or trace: registers and memory
must end the same. It has no bus error in a masked store, and none in a long word that two stores write (doc/ISA.md, "Bus errors"). Seeds 100 to 139 after a change to lists, moves or faults.

**Stores to the graphics card** go out in blocks of 16 bytes (`BLOCK_ST`) and have integer instructions beside them (`PAIR_V`). `tb/tools/gen_v128card.py` has rows of them, blocks with holes, loads and interrupts behind;
`+define+COUNT=1` counts at the end of a program how many blocks left and how many stores were paired, `+define+CARD=1` makes $10000000 the card's board.

The pipeline is new, so directed tests are not enough.

- **Reference model** `ref/` (C++, T013): an instruction-level model of ISA.md, written from the manuals and the directed
  programs and not from the RTL; keep it that way. It has the 68040 part; the 68080 additions come in T033, written from
  the PRM by someone who has **not** read the RTL of that instruction. Subsection 3a.
- **Lock-step compare** (`tb/run_lock.sh`): at every commit the bench steps the model and compares PC, the
  registers written, flags and stores. The first difference stops the run with both values. Interrupts and bus
  errors are injected into the model at the commit where the RTL took them. Subsection 3b.
- **Random programs** `tools/rand/gen.py`, run by `tb/run_rand.sh`: subsection 3c. 10,000 seeds per gate on the VM, 200 locally.
- **Differentials**: `PIPES=1` against `PIPES=2`; fusing on against off; caches on against off. Each side is compared with the
  model, so two sides that both pass have the same commit stream. Subsection 3c.

### 3a. The model

| Command | What it shows | Run time |
|---|---|---|
| `ref/run_ref.sh all` | The directed programs on the model alone, 64 mantissa bits. Those that use 68080 extensions run with them too (`name+x080`); without them most are named "tests nothing" and not counted. `TRACE=1 ref/run_ref.sh <program>` prints every instruction. | 3 s |
| `make -C ref test` | `ref/test_x080.cpp`: the 68080 instructions one by one, the manual's examples first; all registers and the memory compared, so a side effect fails too | 1 s |
| `python3 ref/check_decode.py` | Which of the 65,536 operation words are legal, against `tools/isa.py` | 1 s |
| `CPUTEST_SIM=$PWD/build/ref/ref_cputest tb/run_cputest.py <data040> --fp64 --full --sample 300:24 --work build/ref/cputest` | The cputest corpus on the model instead of the simulator | 40 min on 2 cores |
| `tb/run_unit.sh fpu53 +seeds=40 +notiming +dump=$PWD/build/ref/fpu53.txt; build/ref/ref_fpu53 build/ref/fpu53.txt` | The model with 53 mantissa bits against the references of T026: result, FPSR, vector, stored data, state frame of every instruction | 1 min |
| `sw/fpacc/run.sh [calls per group]` | The functions that 68040.library emulates, run through its FPSP with 64 and 53 bits against exact values (mpmath). Needs the library (`$LIB68040`), else SKIPPED. First `sw/fixfpsp/FixFPSP`'s own cases (repair, second run, CHECK, 64 bits, no library, one bit changed). Then 64 bits: PASS; 53 bits: must FAIL; 53 bits after FixFPSP: PASS; the last line is `FPACC RUN PASS`. `tools/fpacc_ref.py run --sim`: on the RTL | 25 s |

`ref/ap68080_ref.h` is the interface: `Bus` is the memory, `step()` executes one instruction with the exception it causes
(or one pending trace, or one interrupt) and returns PC, operation word, vector, stores and FP register writes.
`inject_irq(level, vector)` and `inject_berr(address)` count for the next step only. A store's bus error is raised at the next boundary, as in the core; in lock
step `set_access_error(frame)` gives the core's time and frame instead. A store marked `undefined` has a value
the manual does not define; `optional`: the 68040 may leave it out (CAS). A step that ends in a double bus fault has
vector 2 and `halted`. `Config::x080` switches the 68080 part on, `Config::ammx128` the 128-bit AMMX with V0-V31 (`vr`); `w` has its registers, `q(n)` numbers them as AMMX does.

**The 68080 part and the AP68040's programs.** They agree in every value, and all run to the end since the model has MOVE16 (AMMX) `$0ED8` as the core does (T087).

Six programs stop on the model, at the step `ref/run_ref.sh` knows, because they measure what the model does not have (T019): `t_icway` counts the beats of code, `t_cache2` and `t_cmodes` count the beats of 64-byte lines, `t_dcway` those of a 64 KB data cache, `t_region` 72 the
beats of a device's 16-byte code blocks, `t_overlap` clocks. All before that place is checked, and in lock step all six pass to the end.

`t_ammxi`, `t_ammx` and `t_ammxirq` have the whole list of `ISA.md` 3.2 since T032 and expect traps only where that table has them. Of the 68040 programs only `t_fpu` notices
the switches (a double in Dn, FINT): it leaves those traps out where the bench word `$F2E8` says the hardware does it.

**Not modelled:** time (cycles, `$F108` stamps, the order of bus cycles, prefetch: a fetch error is
seen when the word is executed); MMU translation (ISA.md section 4); the replacement choice of the caches (a round robin
of our own) and 64-byte lines: the model has the 68040's 4 x 64 x 16 bytes. A program that shows stale cached data
depends on that and is no lock-step material.

**Decided by evidence, not by the manual:** flags the PRM leaves undefined (CHK, DIV overflow, BCD) follow the corpus.
CAS2 that finds a difference stores its second operand back and loads Dc1, then Dc2 (the second wins if they are one register):
MC68040UM 7.4.4 and the AP68040.
Interrupt and trace at one boundary: interrupt first (`t_exceptions` 142, 143), against MC68040UM 8.2.6. An odd vector's
address error frame has the vector offset without VBR (corpus, generated with VBR = 0).

**FPU state frames** (T018): where MC68040UM 9.8 is silent or a field is called undefined, model and RTL both follow WinUAE
(`fpp.cpp`): GRS 1 or 7 and WBTE15 of an E1 frame, WBTE15 of a BUSY frame = UNFL, E1 = 1 for a packed operand and no DTAG, a denormal
single or double under exponent $3F80 or $3C00 in a data type frame, not normalised in an UNIMP frame. Two things are ours: the low bits
of WBTEMP (ARCHITECTURE.md section 9), and an IDLE frame, not UNIMP, when an unimplemented instruction names an impossible operand
(FSIN.X A1); FPSR stays as it was too (`t_fbsun` 9).

### 3b. Lock step

```
tb/run_lock.sh <program> [+plusarg ...]     # last line: LOCK PASS ... or LOCK FAIL at commit <n> ...
tb/run_lock.sh <program> +self              # the model against itself, without a simulator: tests the comparison
tb/run_lock.sh <program> +corrupt=reg|wide|sr|pc|stdata|staddr|fp [+corrupt_at=<commit>]     # must fail
CORE=<directory> tb/run_lock.sh ...         # the rtl/ and tb/asm/ of another checkout
```

`tb/lockstep.cpp` has the comparison, `tb/lock_tap.sv` (bound into `tb_ap68080.sv`) the hookup to `dut.cmt`. An instruction
is compared when it is over: the whole register file as the commits have written it (temporaries left out), PC and
operation word, the SR bits of `SR_MASK`, the vector, and the stores as a set of bytes, so the core may split and order
them inside the instruction. The commits of the reset routine have PC 0 and only their register writes count. The bench's
registers `$F100` to `$F3FF` read in the model as the core's bus last showed them.

What a task that extends the commit port must do is in INTERFACES.md section 3. Until `last` exists the harness ends an
instruction at the next commit with another PC and guesses for instructions that jump to themselves.

**Interrupts.** The model takes an interrupt at the commit where the core took it, so lock step proves frame, SR, PC and vector but not that
the moment was right: that nothing is lost or doubled is what `t_irq_fuzz` counts. `lock_tap.sv` prints the latency, from the first clock with
a level above the mask on the pins, masked time left out (`t_irq_fuzz`, clocks of 8.8 ns):

| Port mode | To the first uop of the routine: mean, worst | To its last uop: mean, worst | Instructions in between, at most |
|---|---|---|---|
| `+wait=0` | 23 to 31, 96 to 159 | 50 to 60, 127 to 208 | 5 to 7 |
| `+wait=rand +slowack=60` | 118 to 125, 803 to 815 | 490 to 503, 1,365 to 1,372 | 6 |
| during RESET | 2,058 (`nresetout` is low for 2,048) | | |

The worst case, looked at with six seeds, is always the RTE of a throwaway frame (master stack) in front of the interrupt: one instruction of two
rounds, each of about 60 clocks with a flush at its end, the second 27 clocks after the first. Without the master stack it is one round. The
program has only short MOVEMs and no CAS2: a long one adds its own length, for an interrupt never breaks an instruction off.

A program that fails its own checks "but in step" is a defect of neither side in the instructions, or one of both: look at
what it reads from the bench first (counters, time).

### 3c. Random programs

```
tb/run_rand.sh [first seed] [count]              # 1 200: a few minutes on 2 cores; last line RAND PASS or RAND FAIL
COV=1 tb/run_rand.sh 1 200 && tb/cov_check.py    # section 5
X=11 GEN="--bank 2" tb/run_rand.sh ... FPU_BANK=2   # with FP8 to FP31
GEN="--caches 0" tb/run_rand.sh ...              # both caches off, and with 1 on, in the same programs
DEFS="+define+PIPES=2" tb/run_rand.sh ...        # any option of the core
CORE=<directory> tb/run_rand.sh ...              # another checkout's rtl/: a planted fault
tools/rand/gen.py <seed> 1 <directory> --asm --drop 3,7-12     # the program to read, without some of its groups
```

The seed gives the program, `X080` and `FINT_HW` (`X=11` fixes them) and the mode of the memory port: wait states, no bursts, slow
acknowledges, foreign writes, interrupts, the Amiga's vector reads. A program is a list of groups: runs of any instruction of
`tools/isa.py`, of the FPU, of AMMX and of the 68080's integer forms; branches behind long operations, loops, calls, jumps through
memory; stores into the code ahead and behind; pointers and indexes that are only just loaded; operands where no memory is or
that DTT1 protects; SR, CACR, DTT and VBR; RTE, STOP, RESET, FSAVE. It checks nothing itself: at every commit the model is compared,
and at the end, with the caches written back, all of memory. Nothing in it has to be legal, for the handlers
(`tools/rand/frame.s`) go on behind any instruction that traps.

When a seed fails: the model, the core or the generator is wrong, and the manuals say which. `--drop` makes the
program small; what it shows becomes a directed program of its own (`t_fbsun`, `t_wpframe`), for the generator changes and seeds do not
keep their meaning.

What it does not do: a bus error of a cache line that is written back (memory has to vanish: `t_berr` does it), a store and a load at
two addresses of the same memory, double faults, the reset line in the middle of a program.

## 4. Mutants

A checker counts only after it has caught a planted fault (trap B4). `tools/mutants/` holds small RTL patches, each with the fault and the one test that must catch it in its head;
`JOBS=5 tools/mutants/run.sh [patch ...]` (on the VM, 5 to 6 minutes) applies each to a copy, with `PIPES=2 FUSE=1`, runs its test and expects a check that fails; the test must pass without the fault. A patch that no longer fits, a build
that fails, or a test without a result is an ERROR, not a catch. To make one: `diff -U0` (no context: work beside the line does not break it), from a line that is in the file once.

Start set (T034): forwarding from the wrong pipe; a stale flag for a Bcc
in the second slot; a fused pair that keeps the first instruction's destination; a missing instruction-cache
invalidation on a store; a store that commits on a flushed path; a load forwarded from a store of another size;
the last-writer table of the register file not updated on a double write; DBcc.L treated as DBcc.W; a
predecoded length used after the line was rewritten; an interrupt taken between the halves of a fused pair.
A02: `ipl_v20` not among the pins that must agree, sampled apart from the level, used live, used at every level.
T082: a bypass in the FPU that looks at the low three bits of a register's number; a program of T072 over FP8 to FP31; the third operand taken as the second.
T086 (`20-map-*` to `38-map-*`): the critic's three findings put back, half a line that does not come again, a new mode or length that counts too early, sizes and formats that are refused, a name by bytes, lengths rounded down, a CPUSH that never ends under interrupts, a job alone that makes everything write-through, a cut push that forgets blocks named since.
`75-page-*`, `76-push-*`: the tag that a drop writes into a way is that of the last fill, not the line's own; a push that takes it goes on in another page, or writes a dirty line to a wrong address. The simulation checks every line that is pushed against the address of its fill, and that no line with a dirty block is dropped. With `+unsafe` such lines are counted, for a program that breaks the unit's rules on purpose (77; `sim/kick/cophcrit.c` of MinimigAGA_TC64).
Two of them have no place in this RTL, for a fused pair is two uops (ARCHITECTURE.md section 5), and stand for the nearest: slot 1's result written to slot 0's destination; an interrupt
in front of the Bcc of a pair (that is allowed) which stacks the PC behind it.
Gate: 100 % of the mutants caught. A surviving mutant is a missing test, written before the task closes.

## 5. Coverage

`tb/cov_tap.sv`, part of every lock step build, writes with `+cov=<file>` each point that a program reaches: the rows of
`tools/isa.py` it executed, operations of the FPU and of AMMX, exception vectors, where operands came from (`fwd`), why something
waited or was issued again (`stall`), why everything younger was thrown away (`flush`), special ways through D3 and the front
end. The list is `tb/cov_points.txt`; `tb/cov_check.py` prints the points that no file of `build/rand/cov/` has and fails, `-n` those that few
have. A point never hit fails the milestone gate. `tb/cov_check.py <programs>` does it for the rows and directed programs, with
the model's trace.

The points `pair ...` are for the core with two pipes (T060): how pairs are made, the sources of slot 1, the ways a pair is cut or issued again. They count
if the files come from such a core (`COV=1 tb/run_rand.sh 1 200 PIPES=2`). Fusing needs its points still: the kinds of fused pairs.

## 6. Gate-level and synthesis checks

| Check | Catches | Command (task T050) |
|---|---|---|
| Synthesis log scan | traps V1-V4 | `syn/check_log.sh build/<fit>/vivado.log` |
| Netlist regression: the core synthesised with the image's options runs the directed programs and random ones; see below | V1-V3, V10 and anything else synthesis changes | `syn/netlist_regress.sh` on the VM |
| RAM count gate | V4 | `syn/check_util.py build/<fit>/util.rpt budget.json` |
| Second synthesiser | vendor neutrality; memories that become flip-flops on Intel; SystemVerilog that is not legal | `syn/quartus/run.sh [map\|fit]`: Quartus Prime Lite 20.1 for a Cyclone V, on the PC (T051). `syn/quartus/convert.py` writes legal forms that Quartus cannot read in older ones; `syn/quartus/same.sh` shows that the result does the same; `syn/test/quartus_test.sh` plants faults |

### The netlist run (T050)

`syn/netlist.tcl` writes Vivado's functional netlist, every module with the prefix `n_`. In `tb_ap68080` the netlist
drives the bus and the RTL runs beside it on the same inputs (`syn/sim/ap68080_pair.sv`); every output is compared at every
clock. So a difference is reported at its first clock, equal means equal in clock counts too, and the RTL can be in step
with the reference model at the same time (random programs). With `NAME` and `SRC` the same is done to a copy of `rtl/`:
`syn/test/netlist_test.sh` plants traps V1 and V10. A PASS of this bench says `cycles=<n>/netlist`; the script refuses any other, for without
a simulator `run_tests.sh` and `run_rand.sh` build the RTL's and would pass on that.

What differs between the two only because one is a simulation:

| | |
|---|---|
| X at power-up | none: Verilator has two states. The netlist's registers and RAMs start at their INIT, as the device does after configuration; the RTL's start at 0. Outputs are compared from the end of reset on |
| Races at the clock | none: one clock, every primitive a non-blocking assignment, no delays |
| Block RAM, one address read and written in one clock by different ports | the device promises the old word only if the writing port is READ_FIRST; for any other mode the model returns the complement of the word and prints BLOCK RAM CLASH, so that a use of it shows |
| Vivado's models | Verilator 5.032 refuses them (procedural `deassign` in FDRE). `syn/sim/prims.sv` has small ones, for the options that occur; any other option stops the run. `syn/test/prims_test.sh` compares them with Vivado's (iverilog) for every set of options and tied ports in the netlist |

Not covered: the netlist is the core on its own. In the image Vivado moves logic across the core's boundary and ties inputs
(`mem_berr`), and placement copies registers; the core cut out of the image's checkpoint no longer has the core's ports.
`+cb` (a forced net) does not exist here; the programs' own copyback modes do.

## 7. On the board

Order: a copy of the HDF first (trap B7). Then: Kickstart boot to Workbench; `sw/ammxtest`; cputest on the board
(logging HDF, project note `cputest-board`); xSysInfo; AIBB; Ink; MP3 playback; the demos list of the backlog
(Roots 2.0, Starstruck, Nexus 7); HRTmon freeze and single step (trace); 68040.library from 3.1 and 3.2.
