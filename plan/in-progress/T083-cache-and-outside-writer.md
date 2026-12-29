# T083 The data cache beside a unit that writes to memory behind it

The core's half of Maggie 3D's M05 (superproject, branch `maggie`, `plan/maggie/in-progress/M05-cache-coherency.md`; STUDY.md section 3 "Cache coherency").

## Goal
Behind a parameter `EXT_WRITER` (default 0): a span unit on the DDR3 port reads and writes memory that the data cache may hold. Copyback lines make this harder than on Apollo's
machine, where programs know that the unit does not look at the CPU's cache. Needed:
1. Lines the CPU has written are in memory before the unit reads or writes there. No dirty line may be written over the unit's pixels later.
2. After the unit has written, the CPU reads the new bytes: at the latest when the unit reports idle.
3. CPU stores into a line beside the unit's pixels change only the bytes stored.
Proposal of the study: while the unit is in use the DDR3 window is write-through, the unit's job starts when the store buffer is empty, its writes drop matching lines. The
change from copyback to write-through needs one push of all dirty lines. **Work out the cheapest form that is right**, write down what was considered and with what numbers,
and what a program (Apollo's library, our demos) has to do, if anything.

## Reads
`doc/MEMORY.md` (caches, stores, snoop, the port to the design); `doc/INTERFACES.md`; `doc/TRAPS.md`; the snoop the chipset's writes already use;
superproject `rtl/soc/ap68080_minimig.sv`, `rtl/ddr3/ddr3_fastram.v`, `rtl/maggie/maggie_mem.v` (branch maggie, read only).

## Tests to write first
A model of the unit as a second master on the bench's memory: the CPU clears a buffer, the unit draws, the CPU reads; stores beside the unit's pixels in one line; a second
job after the CPU changed the texture; interrupts and task switches between. Random programs with random writes of the unit against a reference memory. Mutants: dirty lines
left behind; no drop; the job starts while a store waits; a line dropped that holds a newer CPU store.

## Acceptance
- `EXT_WRITER` = 0: clock for clock as main in all suites.
- `EXT_WRITER` = 1, unit not in use: Dhrystone, the FPU loops and memory loops clock for clock as with 0.
- Unit in use: no wrong byte; the cost of write-through measured (Dhrystone, memory fill and copy).
- `syn/gate_t083.sh`: LUTs and timing with 0 and 1. Goal 300 LUTs or less and no slack lost. The main session runs it.

## If the gate fails
The simplest form that is right, even if it is slower while the unit is in use; then report.

## Plan

**Checked in the superproject (maggie, read only)**
- The card's memory **is** in the data cache. With RTG on DDR3 it is board 1 at $40000000 (`z3ram_base0`), `region()` says cached, and `z3ram_rtg` only makes its stores write-through. So it has no dirty lines,
  but a line the CPU has read there is old once the unit has drawn into it. (The card's driver pushes such lines for its own blitter only.) Pictures and textures that the CPU made in fast RAM are dirty lines.
- `ddr3_sched.v`: a read taken after a write to the same line sees it, whatever the ports. So the time to tell the cache of a write is the clock of its accept or later.
- `ddr3_fastram.v` with `L2=0` holds the last line read and one or two posted writes; `rtg_wr` drops the first, `wr_idle` tells of the second.

**What was considered**, clocks measured with `tb/asm/bench_extw.s` on main's RTL, +slowack=28 +wrack=7 (that is near the board: a line of 64 bytes 139 clocks, a store 13):

| Design | A job | A picture of 20,000 jobs | Right? |
|---|---|---|---|
| A. Push all dirty lines at each job, copyback in between | 777 clocks more than now (512 of them look at the 256 sets) for a job with six registers saved | 137 ms | no: a store beside the unit's pixels while it draws makes the 16 bytes dirty, and they go back over the pixels |
| B. The same with a list of the dirty lines, or a range of addresses | 150 to 250 (E; two to three blocks of stack) | 26 to 44 ms | no, as A; and the core does not know the range (a continued job, a texture with its levels) |
| C. The unit asks the cache for each line it reads and writes | none, but a look-up for each of 25 M lines a second, in a cache that has no port for it | - | yes, but the unit waits for the CPU's bus while the CPU waits for the unit: they can lock each other |
| D. **Write-through while the unit is in use, one push at its first use, its writes drop lines** | 39 | 7 ms | yes |
| E. D, but only for 64 KB pages that the unit has touched | less than 39 | | the first touch comes too late for the dirty lines; needs C's push for it |
| F. D without the drop, CINVA when the unit is idle | 512, and the refill of 64 KB: 142,000 | - | no: Apollo's library never asks if the unit is idle |

**Chosen: D.** What write-through costs while the unit is in use is under Result; a fill of memory gets 30 % faster, since a store that misses brings no line in.

1. *When.* The core sees the program's stores to `$DFF2xx` itself. If memory is not known to be up to date (`xok`), such a store is issued again (the replay that misses use), all stores are write-through from
   then on, all dirty lines are pushed and stay in the cache clean, and then the store goes. So no register of the unit is written before memory is right, and no signal has to come from outside.
   If the wrapper asked for the push instead, the CPU's next register write could already be held on the port, and the push would wait for it for ever.
2. *Fence.* A job's register write takes its turn in the store buffer and on the port: every older store of the program is on the port before it, no younger one is. So the unit never waits for the CPU to have no
   store under way, also with a queue of jobs in front of it. The wrapper has one thing to add: it takes the write that starts a job only when `ddr3_fastram` has no posted write left (`wr_idle`). No new one can
   come meanwhile, for the port is held by this very write: two DDR3 writes at most.
3. *Drop.* The unit's writes (`ext_stb`, `ext_addr`) are compared with a copy of the tags, 8 bits and the valid bit of each (half a block RAM), and with the line being filled. Two lines with the same 8 bits: one is
   dropped for nothing, 1 in 64 at random. No line is dirty then, so that costs a fill, never data. Write-through stores also go to memory with their bytes only.
4. *End.* 2**17 clocks (1.2 ms) after the last register write and the last `ext_busy` stores are copyback again. That time costs about as much as the push it may save: at 2.5 times the clocks (Dhrystone, the worst
   case) 1.2 ms lose 0.7 ms, a push of 900 dirty lines takes 1.5 ms.
5. *Interrupts.* The push ends for one like CPUSHA (T074) and goes on where it stopped; the store is not done yet, its instruction starts again.

Tests: `tb/unit/tb_extw.sv` (random programs, a unit that draws, interrupts, reference memory), `tb/asm/t_extw.s` (directed: the push, its latency, the end), `tb/asm/bench_extw.s`; mutants by hand.

## Progress

- 29 Dec: base numbers on main, table above.
- 29 Dec: tests, then the RTL. `ext_addr` has bits 21 to 6 only: the copy of the tags has no more, and the DDR3 address has the same low 24 bits as the Amiga's in every board (`maggie_mem.v`), so the wrapper
  need not go back from one to the other.
- 29 Dec: planted faults `nofhit`, `nokill`, `noflq`, `nohold` were not found by a wrong byte in 40 seeds. The bench got steps for them: the unit writes into a line at each clock of its fill, and of another line's.
  Still not enough for `noflq` (it needs one certain clock): now the bench's unit aims at the last clocks of the fill. `nobusy` needed a job that begins after the idle time.
- 29 Dec: the main session's gate failed for one thing: `k_x` was used in front of its declaration. Moved (f02a905), no other change of the RTL since c850b78.
- 29 Dec: `tb_extw` seed 507 did not end in 2,000,000 clocks. No lock: it ends right after 5,000,000. Its handler (CPUSHA, slow memory) takes 2,100 of every 2,450 clocks and is longer than the bench's idle time of
  1,024, so nearly every interrupt costs a new push. The bench waits longer now. See "Limits".

## Result

29 December 2026, branch `t083`, RTL f02a905. Built as planned (D). `doc/MEMORY.md` section 4 "A unit that writes behind the cache" has the rules for the wrapper and for programs, `doc/INTERFACES.md` the ports.

**Cost with the unit in use** (`bench_extw`, `EXT_WRITER=1`; clocks; "board": +slowack=28 +wrack=7). A write-through region without the unit gives the same figures within 0.1 %, so nothing else is in them.

| | copyback, at once / board | unit in use, at once / board |
|---|---|---|
| fill 144 KB | 274,918 / 637,933 | 184,453 / 442,429 |
| copy 48 KB | 113,193 / 306,224 | 81,435 / 253,474 |
| 64 times read, add, write over 4 KB | 133,681 / 140,856 | 330,198 / 795,309 (5.6 times) |
| 2,000 calls that save six registers | 226,357 / 226,476 | 262,346 / 304,447 (39 clocks a call) |
| push of 900 dirty lines at the first use | | 103,273 / 173,356 (1.5 ms); the store into the unit after it: 29 / 43 |
| Dhrystone, a run (write-through region) | 705 / 705 | 901 / 1,774 (2.5 times) |
| Whetstone, 4 rounds (write-through region) | 1,281,227 / 1,285,981 | 1,536,428 / 2,231,679 (1.7 times) |

**Planted faults** (40 seeds of `tb_extw`; `t_extw`): each one is found.

| Fault | Found by |
|---|---|
| no push; stores stay copyback; a cut push taken as complete | both |
| the unit's writes drop nothing; the line being filled is not compared; the fill is kept; `fl_q` missing (the clock behind the fill); a drop that has to wait is forgotten | `tb_extw`, wrong byte or register |
| `ext_busy` ignored | `tb_extw` |
| the wrapper starts a job in front of a posted store (`+nofence`) | `tb_extw` |
| the interrupt waits for the push; the push empties the cache; never copyback again | `t_extw` 11, 3, 7 |
| the store is not given up for the interrupt | both (no end) |

**Clocks against main**: 181 programs of `tb/asm`, 4 modes of the memory port, main, `EXT_WRITER=0` and `=1`: the output and the PC after 300,000 clocks are the same in all 724 (in 112 to 124 of each 181 the program has ended by
then). Dhrystone and Whetstone, whole, are the same with 0 and 1 (`+slowack=0`; `+slowack=28 +wrack=7`).

**Correctness** (VM; the RTL of c850b78 where nothing else is said; f02a905 only moves a declaration):

| Command | Result |
|---|---|
| `tb/run_unit.sh extw`, seeds 401 to 600, with two pipes and with one | pass, but for seed 507 (time limit, see Progress) |
| the same, seeds 601 to 800, and 507; f02a905 and the last bench | pass |
| `DEFS="+define+EXT_WRITER=1" tb/run_tests.sh`, all programs to their end | 732 runs, 732 PASS |
| `DEFS="+define+EXT_WRITER=1" X=11 tb/run_rand.sh 1 100`; `1001 60 +irq=rand` (lock step) | RAND PASS, RAND PASS |
| the same `2001 40 PIPES=1`; f02a905 | RAND PASS |
| `run_rand.sh 3001 40` with `EXT_WRITER=0` and `=1`; f02a905 | RAND PASS, the clocks of each seed the same |
| `tb/run_unit.sh backend` (`PIPES=1` too), `fill`, `snoop` with 0; f02a905 | pass |
| `tb/lint.sh`; f02a905 | LINT PASS |

Not run: the cputest corpus with `EXT_WRITER=1` (it is not on the VM), `run_dualrand.sh`, the yardstick programs, `run_rand.sh` without X080 or FINT_HW, the netlist (`syn/netlist_regress.sh`). In the random programs in lock step the
unit is not in use; only `tb_extw` and `t_extw` use it.

**Synthesis** (`syn/gate_t083.sh` on c850b78, by the main session; it failed for `k_x` only, f02a905 has not been through it):

| | LUTs | flip-flops | block RAM | WNS at 8.815 ns |
|---|---|---|---|---|
| `EXT_WRITER=0` | 29,227 | 15,247 | 52 | +0.426 ns |
| `EXT_WRITER=1` | 29,286 (+59; the data cache alone +181) | 15,330 | 52.5 | +0.324 ns |

The 0.1 ns less is in the fetch unit (`a_reg` to `b_reg`), which T083 does not touch: another placement (I). Worst path through the new logic: +1.98 ns, 8 levels, `xte` to the CCR.

**Paths made longer**: a store that must wait (`xte`, `irq`) to EX's fault flag and from there to the CCR and WB; the unit's page (24 bits compared in DC2) to `c3`; `dp`, `dr_done` to address, data and write enable of the tags;
`irq` to the state machine `ks` (`kint`); `wt` to the reset of `dc_cb`. None is among the 400 worst.

**Limits**
- An interrupt can end the push as often as it likes; there is no count as in CPUSHA (`laps`). A program gets no further only if less than about 512 clocks (4.5 us) lie between the end of one handler and the next interrupt, every time.
- The time in which stores are write-through costs up to 2.5 times (Dhrystone), 5.6 times in a loop that only reads and writes the same 4 KB. Not built: store combining, write-through by page.
