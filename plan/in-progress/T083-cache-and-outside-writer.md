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

## Progress

## Result
