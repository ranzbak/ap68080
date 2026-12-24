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
- 2026-12-24, after the first VM run (200 seeds): `PIPES=1` failed at seed 48 ("read 95 noncachable bytes, not 93"),
  `PIPES=2` at seed 141 (127, not 125). **The fault was in the model, not in the RTL.** In both programs an ADD to memory
  reads a long word at `$7FFFE`, two bytes before the noncachable region and two bytes in it; the model counted a load
  by its start address only, so the two bytes were missing from its sum. The bus read them once.
  A sum could not show that, so the model now gives the number of reads of every noncachable byte and the bench compares each
  one. Seed 0 has the accesses over the region's edge (3, 2 and 1 bytes before it: load, store, ADD to memory).
- Planted for this, seed 0 alone:

  | Fault | Caught by |
  |---|---|
  | the model's old count (start address only) | byte `$80000` read 17 times, not 5 |
  | a noncachable read is repeated on the bus, the load value stays right (`PIPES` 1 and 2) | byte `$80000` read 122 times, not 17 |

- The 12 faults of the table above again on the changed RTL: all caught.
- Vivado log: `commit` gets the two result fields it uses instead of the whole `ex_t`, and the last-writer table is gone from a
  file with one write port. The rest is waived by field name in `syn/log_waivers.txt`, with the reason.

## Result

Seeds 0 to 399 with `PIPES=1` and with `PIPES=2`, in runs of 100:

```
tb/run_unit.sh backend +first=<0 100 200 300> +seeds=100 PIPES=1     PASS backend PIPES=1 DC_KB=64 seeds 0 to 99 (and three more)
tb/run_unit.sh backend +first=<0 100 200 300> +seeds=100 PIPES=2     PASS backend PIPES=2 DC_KB=64 seeds 0 to 99 (and three more)
tb/lint.sh                                                           LINT PASS
```

Fits on the VM (18 block RAM tiles and no DSP in every one), of commit 251441b; `be_p2_80` and `be_p2_73` are from a snapshot of
the worktree taken during the clean-up:

| Fit | Period | Slack | Reaches | Levels | LUTs | FF |
|---|---:|---:|---:|---:|---:|---:|
| `be_p1` | 8.815 | +0.616 | 8.20 ns | 21 | 3,740 | 2,930 |
| `be_p1_7315` | 7.315 | +0.323 | 6.99 ns | 18 | 3,749 | 2,924 |
| `be_p1_d90`, region filled to 90 % | 8.815 | +0.377 | 8.44 ns | 20 | 3,743 | 2,927 |
| `be_p2` | 8.815 | +0.181 | 8.63 ns | 13 | 5,955 | 3,702 |
| `be_p2_80` | 8.0 | -0.243 | 8.24 ns | 18 | 5,977 | 3,703 |
| `be_p2_73` | 7.315 | -0.440 | 7.76 ns | 13 | 6,027 | 3,727 |

**Gate:** 3,740 LUTs of 6,500 and 18 of 19 block RAM tiles. `be_p1` itself shows +0.62 ns, not the +1.5 ns the
acceptance names, because the tools stop once the constraint is met; against 7.315 ns the same RTL reaches 6.99 ns, which is
+1.82 ns. By that fit the coordinator counts the gate as passed. In a filled region only the loose constraint was run.

**Not met:** the rule of `doc/BUDGET.md` section 4 of 9 logic levels at most. The longest path has 21, of which 8 are the
carry chain; what it is and how it goes away without a stall is in T060's notes.

The fits are of the RTL before the clean-up for the Vivado log (ports of `commit`, `last` in `rf`; no logic changed). With the
new waivers the old logs keep only messages about exactly those two; a log without any is not shown before the next fit.

Not built, with the task that needs it: copyback, DTT, CACR (T020); `upd2_*`, `dmv`/`dma`, `dyn` of `uop_t`, multi-cycle units
(T012, T015, T016); exceptions, a bus error only marks the line as not valid, so a load from it repeats for ever (T017, T023);
64-bit loads and stores (T032). The wide file is only tested through its ports.
For T051: `ap68080_bram` says `no_rw_check`, but the data cache needs the old word when a store writes other bytes of
the word a load reads in the same clock; on Intel devices the attribute must go for that instance.
