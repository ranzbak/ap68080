# T020 Cache modes from DTT/ITT, the no-MMU registers

## Goal

What replaces the MMU: DTT0/1 and ITT0/1 with the region inputs decide cachable write-through, copyback, noncachable serialised, and write protection; TC, URP, SRP, MMUSR, PFLUSH and PTEST behave as `doc/ISA.md` section 4 says.

## Needs

T017, T003

## Reads

- `doc/ISA.md` section 4
- `doc/MEMORY.md` sections 1 to 3
- `tb/asm/t_ec040.s` (from T003)
- AP68040 `rtl/ap68040_dmu.sv` (the TT match and cache mode logic; read in the source tree, it is not imported whole)

## Files to create or change

- `rtl/ap68080_dcache.sv`, `ap68080_fetch.sv` (ITT), `ap68080_commit.sv` (MOVEC)
- `tb/asm/t_ttmode.s`

## Tests to write first

- `tb/asm/t_ec040.s` fails first
- `tb/asm/t_ttmode.s`: for each mode, a store and a load in a region the port model watches: write-through reaches the port at once and stays cached; copyback reaches it only on CPUSH or eviction; noncachable never hits; serialised accesses appear in program order with no access on a wrong path (the model counts reads of a read-sensitive register: exactly one per instruction executed)
- Write protect through DTT: the store traps, memory unchanged

## Acceptance

```
tb/run_tests.sh t_ec040 t_ttmode t_cache*          # ALL PASSED, all port modes
tb/run_lock.sh t_ttmode
```

## If the gate fails

A speculative read of a device register (the serialised test counts two reads): the access must wait until its instruction is the oldest (`doc/MEMORY.md` section 3).

## Notes from other tasks

From T017:
- MOVEC stores and reads ITT0/1 and DTT0/1 (mask `FFFFE364`), TC, URP, SRP, MMUSR; nothing acts on them. `t_ec040` stays red for that.
- An exception changes S while stores of user mode may still wait in the store buffer: their function code must travel with the store, not come from SR when it leaves. (A write of SR by an instruction waits for the stores; an exception entry does not.)

From T003:
- `t_ec040` is written (T003). The DTT match uses the function code of MOVES; the W bit of an ITT does nothing; the $7 frame of a write protection fault has SSW.ATC set. Clearing CACR.DE must not lose dirty blocks.
- `t_ttmode` also checks that an address no DTT covers is really cached; `t_ec040` does not.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
