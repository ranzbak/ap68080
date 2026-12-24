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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
