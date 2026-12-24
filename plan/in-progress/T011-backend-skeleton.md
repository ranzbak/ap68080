# T011 Register files, address stage, data cache, execute, bus unit

## Goal

Stages RR to WB for simple micro-operations, driven by a test driver in place of the decoder: register read, address add, three-clock data cache with store buffer, ALU with forwarding, commit, and cache fills through the memory port.

## Needs

T002

## Reads

- `doc/ARCHITECTURE.md` sections 2, 3, 6, 8
- `doc/MEMORY.md` sections 2, 3
- `doc/INTERFACES.md` sections 1, 2, 4
- `doc/BUDGET.md` sections 2, 4
- `study/rtl/x_rf.sv`, `x_dc.sv`, `x_ex.sv`, `x_join.sv`
- `study/README.md` E3, E4, E5, E10
- `doc/TRAPS.md` T1-T5, V2, V4, B5

## Files to create or change

- `rtl/ap68080_rf.sv` (low file and wide file)
- `rtl/ap68080_agen.sv`
- `rtl/ap68080_dcache.sv` (`DC_KB`, 4 ways, 64-byte lines, store buffer `SB_N`; cache mode inputs present, tied to "cachable, write-through" until T020)
- `rtl/ap68080_exec.sv` (instantiates `ap68040_alu` per pipe)
- `rtl/ap68080_commit.sv` (register write, store release, redirect; no exceptions yet)
- `rtl/ap68080_biu.sv` from `ap68040_biu.sv`: line fill as four 16-byte bursts, single reads and writes
- `tb/unit/tb_backend.sv`, `tb/unit/backend_model.py`

## Tests to write first

- `tb/unit/tb_backend.sv`: random `uop_t` streams (register-register ALU, loads, stores, load-op-store, postincrement and predecrement, compare and branch) against `backend_model.py`; random memory wait states; every commit compared (register, value, flags, store address and data).
- Directed cases written first: load right after a store to the same address, to an overlapping address, to the same line; store on a flushed path must not reach memory; an address register used by the next uop after a postincrement; a result needed as an address by the next uop (the 4-clock wait).
- Planted faults the checker must catch: forwarding select off by one clock; store released before commit; last-writer table not updated when both write ports hit the same register

## Acceptance

```
tb/run_unit.sh backend +seeds=200              # PASS with PIPES=1; PASS with PIPES=2 (the driver pairs only independent uops)
tb/lint.sh
```
On the VM:
```
syn/ooc.sh be_p1 ap68080_backend_top 8.815 PIPES=1    # WNS >= +1.5 ns; LUTs <= 6,500; block RAM <= 19
syn/ooc.sh be_p2 ap68080_backend_top 8.815 PIPES=2    # recorded
```
(`ap68080_backend_top` is a wrapper of the five modules with registered ports, in `syn/`.)

## If the gate fails

Under +1.5 ns with one pipe: look at the worst path's stage. Tag compare to load data: register the hit one stage later (this is model row C8, -1 to -5 %). Flags to redirect: the redirect must already be a register (section 3); check. Do not remove a forwarding path without adding the stall to `ARCHITECTURE.md` section 3.

## Plan

- **No stall behind RR.** The task's sources let the pipeline hold (E10: a registered stall). Here a group that cannot
  complete is killed in WB and issued again from a window of 16 groups that keeps every group until it commits. No clock
  enable and no stall net crosses the stages. Price: 8 clocks per miss, noncachable load or full store buffer
  (`doc/ARCHITECTURE.md` section 3). The same window is the skid buffer towards D3.
- ALU operands are read in DC3, so EX has one forwarding source per slot. Base and index are read in RR; a front file holds
  address updates that have not committed.
- Tag compare in DC2 on the RAM's raw output, one register, then way select and alignment in DC3 behind the data RAM's output
  register: the trial's worst path (tag RAM to load data in one clock) does not exist.
- Data RAM as two 32-bit banks with their own addresses: a long word at any address inside a line is one read.
- One module more than the task lists, `rtl/ap68080_backend.sv`: the wiring, shared by the bench, the fit wrapper and T012.

## Progress

- 2026-12-24: RTL, model, bench; `PIPES=1` and `PIPES=2` both work. `rtl/ap68080_ram.sv` is T010's file, copied unchanged.
  The bus unit's instruction port follows T010's fetch unit (`fill_v`, `fill_last`, `fill_keep`).
- Found by the random programs: the CCR had no reset value. Found by a planted fault that nobody noticed: the wait for an empty
  store buffer before a fill was redundant, the bus unit takes stores first anyway; removed.
- Planted faults, each on a copy of the tree, 12 seeds:

  | Fault | Caught by |
  |---|---|
  | forwarding select of EX taken from the wrong clock (`PIPES` 1 and 2) | register value |
  | a store enters the buffer although its group was killed | load after a wrong prediction |
  | last-writer table: the lower port wins when result and update hit one register (`PIPES` 1 and 2) | MOVEA.L (A0)+,A0 |
  | front file marks survive a kill | random program |
  | the oldest overlapping store is forwarded, not the youngest | two stores, one load |
  | a data read goes before the stores in the buffer | noncachable load after a store |
  | lanes of a noncachable read not all kept, read again | load value |
  | wrong way kept for the second line of a crossing store | load behind it |
  | RR waits 3 clocks, not 4, for a result used as an address | clock check |
  | store buffer takes one store too many; the same only for a store over a line end | store lost |
  | flags not restored after a kill | flags |

  The first version of the noncachable fault changed nothing (its condition was constant) and was replaced.

## Result

Before the fit (this commit):

```
tb/run_unit.sh backend +first=0 +seeds=40 PIPES=1     PASS backend PIPES=1 DC_KB=64 seeds 0 to 39
tb/run_unit.sh backend +first=0 +seeds=40 PIPES=2     PASS backend PIPES=2 DC_KB=64 seeds 0 to 39
tb/lint.sh                                            LINT PASS
```

Open: the 200-seed runs and the fits, both in `syn/gate_t011.sh` (VM).

Not built, with the task that needs it: copyback, DTT, CACR (T020); `upd2_*`, `dmv`/`dma`, `dyn` of `uop_t`, multi-cycle units
(T012, T015, T016); exceptions, a bus error only marks the line as not valid, so a load from it repeats for ever (T017, T023);
64-bit loads and stores (T032). The wide file is only tested through its ports.
For T051: `ap68080_bram` says `no_rw_check`, but the data cache needs the old word when a store writes other bytes of
the word a load reads in the same clock; on Intel devices the attribute must go for that instance.
