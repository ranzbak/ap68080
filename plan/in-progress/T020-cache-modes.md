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

Part 1, what a boot needs (handed back on its own):

1. Data: nothing to build but one thing. A noncachable load already goes to the bus once, from WB, behind every store. New: a load over a
   line end reads the lower line first. The function code (FC2) travels with every access from AG on (`ag_t.su`, `acc_t.su`), for MOVES from SFC, DFC.
2. Instructions: fetch runs ahead of the program, also on wrong paths, and D2 follows direct branches it finds there. A block outside of all
   memory (`region().mem` in `ap68080.sv`: neither fast, chip, slow RAM nor ROM) is fetched only when nothing is left in front of it: window of D1,
   decode, issue and the back end's window empty for 8 clocks. Then its address is the program's.
3. Bench: region map by `$F180` or `+amiga` (chip RAM at 0, fast RAM at $01000000, the bench page at $00DFF000 as a device), a log of the accesses to the device.
4. `t_region.s`: every kind of access to the device, count and order; wrong paths; programs in the device's space. All sets again with `+amiga`.

Part 2:

5. DTT match in DC1 to registers for DC2: cached, copyback, protected. ITT match beside the fetch region.
6. Copyback: dirty bits per 16 bytes beside the tags; a victim is written before the fill. A change of the mode of a cached line (DTT, DE): see Progress.
7. Protection: a store or locked access that hits W is killed in WB like any other exception; format $7 by `EXC_FMT7`.
8. TC, URP, SRP, MMUSR read 0 (`spr`); `t_ec040`, `t_ttmode`, `t_cache*`.

## Progress

(dated lines, only added to)

- 2026-12-25: part 1. `t_region` failed first on: instruction fetches in the device's space from wrong paths (fetch ahead, D2's direct branches);
  a load over a line end that read the upper line first; FC2 of a store from SR at the time it left the buffer.
- 2026-12-25: found while reading for part 1, fixed: without CACR.DE the data cache was not looked at, so a store went past a line that was there and the
  old line served when DE came back. As on the 68040 DE only stops new lines. `t_region` 62-66.
- 2026-12-25: found by T017, fixed: with IE cleared the instruction cache still hit. The MOVEC now invalidates it. `t_region` 67-69.
- 2026-12-25: with that the MOVEC2 slices of the corpus went from 25 and 11 mismatches to 14001 and 27: the replay changes memory behind the core and
  relies on CPUSHA, which did nothing for the data cache; until then a cleared DE had hidden it. CINV and CPUSH now empty the data cache.
  `t_region` 70-71.
- 2026-12-25: the condition "row a has nothing" in the quiet clocks of fetch changed no result when it was taken out in a copy: removed.
- 2026-12-25: part 2. A change of a DTT does not sweep the cache (the plan left it open): the mode belongs to the access, and a noncachable one that finds a line writes it back
  and invalidates it. CINV, CPUSH, eviction, that case and the reset sweep are one state machine that sends its addresses through AG; the hit compare and the RAMs stayed as they were.
- 2026-12-25: lock step on `t_ttmode` found that a forbidden store still wrote its flags (the CCR in the frame): `v` in `ap68080_commit.sv` now leaves it out.
- 2026-12-25: locked accesses use the cache like others. A 68040 takes them to the bus; no program sees the difference, `t_cache2` 5 to 7 count it.
- 2026-12-25: two planted faults were not found at first. CINVL dropping its neighbours: `t_ttmode` 20 is new. A read that does not wait for stores only the cache takes: cannot
  go wrong with `SB_N` = 4 (at most two of them wait, gone within one bus access); with `SB_N` = 8 `t_ttmode` 44 finds it.
- 2026-12-25: main with T028 merged; ports of `agen` and `backend` joined.

## Result

(test command, result, commit hash)

Part 1:

| Command | Result |
|---|---|
| `tb/run_tests.sh t_region` | ALL PASSED, 4 port modes; `ref/run_ref.sh t_region`: REF PASS |
| `tb/run_lock.sh t_region +wait=0`, `+wait=rand` | LOCK PASS |
| `tb/run_tests.sh` with the programs of `sup.txt`, `int_all.txt` | ALL PASSED |
| the same with `+amiga` (all data noncachable, device in the map) | ALL PASSED before the CACR changes; not run again |
| `tb/run_unit.sh fetch +seeds=60`, `PIPES=1` and `2`; `backend +seeds=200`, both; `useq` | PASS (`backend` before the CINV change, `PIPES=1` again after it) |
| `tb/run_cputest.py ... --sample 300:24 --instruction MOVEC2 --slice 0001` | Basic 16, Default 4 mismatches with `X080=0`, all TC; 731 and 292 with `X080=1` |
| T017's `t_cacr_off` (branch t017) | ALL PASSED, LOCK PASS (before the CINV change) |

Planted faults, in copies, each found: fetch does not wait for devices; the wait without the 8 quiet clocks (`t_region`); without `empty`; a noncachable load
taken as cached; the lines of a crossing load in the wrong order; IE cleared without invalidation; a fill without DE; no lookup without DE;
CINV without the data cache; FC2 from SR (`t_exceptions`). Not found by `tb_fetch` alone: the 8 quiet clocks, its model has no clocks between D1 and issue.

Not checked: timing (paths made longer: `iv[0]` to `qc`; `b_go`; `miss_addr` through the region compare to `miss_dev`; one bit more in `acc_t`).
