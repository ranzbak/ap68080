# T088 Can the unit's writes come too fast for the data cache?

Found by T086: `tb/run_unit.sh extw +seeds=10 +first=4361` stopped with "the unit's writes come too fast". The images m6a and i1c to i4a have this part (`EXT_WRITER`).

## Goal
Say whether the machine can do it. If not, write the bound down as a rule and watch it in simulation; if so, the smallest repair.

## Needs
T083. Superproject 66deec9a (`rtl/honig/honig_mem.v`, `rtl/ddr3/ddr3_sched.v`, `minimig_virtual_top.v`).

## Reads
`doc/MEMORY.md` section 4, `doc/INTERFACES.md`.

## Files to create or change
`rtl/ap68080_dcache.sv` (simulation only), `tb/unit/tb_extw.sv`, `tools/mutants/39-tags-port-twice.patch`, the two documents. Superproject, branch cc-t088: `sim/kick`.

## Result
**No.** No logic is changed and no image is concerned.

- *What it was*: the bench, not the core. `jgap <= $urandom_range(60)` can be 0, so the bench gave two strobes in clocks **one** behind the other (T086's note says two: wrong), against its own rule and that of `doc/INTERFACES.md`. The second
  line then takes the only waiting place while the first still waits, and the first is not dropped.
- *How long a drop waits*: one clock at most. The tags' port is held by `K_END` (one clock a line or set) and by the last clock of a fill. Behind `K_END` comes `K_LOOK` or `K_IDLE`, and `K_LOOK` waits while a fill is under way, so no two of these clocks
  are neighbours. Strobes every second clock are therefore enough.
- *What the machine gives*: 3 clocks at least, whatever the line, the card's blitter included. All writes leave through `honig_mem`'s one output register, which is empty for a clock behind each accept, and `ddr3_sched` takes a write only when it has waited
  a clock (`hold2_q`). The strobe is on the core's clock.
- *Watched from now on*: the core's simulation stops at `ext_stb` in two clocks running and at the port held in two clocks running; `sim/kick` stops at the first in every leg with the unit, EAGA's too.

## Proof
Core main 6519121 and T086's core 59c18d3 (`EXT_MAP=1`), each with this task's assertions; counters in a copy, not committed.

| | Core main | with T086's map |
|---|---|---|
| Whole machine (`sim/kick`, DDR3 scheduler of the board), strobes | 261,133 in the unit's fastest writes | the same, and 455,747 in `honig.c` and `eaga.c` |
| ... the nearest two, any line and another line | 3 clocks | 3 clocks |
| ... port held in two clocks running; longest wait of a drop | never; 1 clock | never; 1 clock |
| `tb_extw`: an end of a fill and a `K_END`, the nearest (3,000 seeds; 4,000) | 2 clocks, 77,375 times, never 1 | 2 clocks, 60,029 times, never 1 |
| ... of these in a job's push; `K_END` of a push that was cut | 74,473; 2,530 | 57,019; 1,488 |
| ... drops that waited, all 1 clock; of these in a job's push | 6,551; 266 | 7,758; 1,610 |

With T086's map and a screen the bench wants 1,000 stores kept a run, which 40 seeds do not give (962 with the old distances, 969 with the new ones): parts of 40 seeds say so, parts of 400 pass (seeds 4001 to 5200).

The fastest writes: columns, each pixel the next 64 bytes, clear, depth, one pixel a row, narrow triangles, and the second beside fills, CPUSHL, CPUSHP and CPUSHA. The nearest are 3 clocks apart in all but the narrow triangles without depth (23).
Bench at a fixed smallest distance, seeds 4001 to 6000 each: 2 clocks PASS, 3 clocks PASS; 1 clock: 35 of 40 parts of 10 seeds (4001 to 4400) stop.

Planted faults: `tb_extw +close` (strobes one behind the other), 40 of 40 parts stop at the first assertion; `tools/mutants/39` (a push that goes through clean sets one a clock) stops at the second; `sim/kick` `FAULT=mgclose` (the strobe does not
look at the accept) in a `coh` and in an `eaga` leg. Without a fault `honig.sh plain coh eaga earegs` pass.

## If the gate fails
A second waiting place in the data cache. Needed only for a wrapper with strobes in clocks one behind the other, or if the two holders of the port can ever be neighbours: the assertions say so.
