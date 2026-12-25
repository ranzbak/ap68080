# T021 Store buffer complete, cache maintenance, self-modifying code

## Goal

CINV and CPUSH in all forms, MOVE16, MOVES, copyback pushes, and the rule that a store into cached code takes effect on the very next instruction.

## Needs

T020

## Reads

- `doc/MEMORY.md` sections 2 to 4
- `doc/ISA.md` C18
- `doc/ARCHITECTURE.md` section 3 (flush on a store into the I-cache)
- `doc/TRAPS.md` B5, B8, S3

## Files to create or change

- `rtl/ap68080_dcache.sv`, `ap68080_fetch.sv` (store address compare against the I-cache tags and against the instructions already in F1..EX), `ap68080_useq.sv`

## Tests to write first

- `tb/asm/t_xinv*.s`, `t_sbuf*.s`, `t_cinv*.s`, `t_move16*.s`, `t_moves*.s` of the import fail first
- New `tb/asm/t_smc_near.s`: a store that changes the instruction 2, 4, 6 ... 30 bytes ahead, in the same and in the next cache line, with and without a taken branch between; the changed instruction must execute every time
- Planted fault: the compare against instructions already fetched removed: `t_smc_near` must FAIL

## Acceptance

```
tb/run_tests.sh $(cat tb/sets/mem.txt)
tb/run_lock.sh t_smc_near +wait=rand
```

## If the gate fails

If the compare against the pipeline costs timing: compare line addresses only (26 bits) and flush more often than needed; correctness first, the flush is rare.

## Notes from other tasks

From T017:
- A write of SR, RTE, STOP and NOP wait for `dw_busy` of the bus unit (a store waiting or on the bus, not only taken). A copyback store that hits must not count as busy, or every RTE costs a push; a store to a serialised page must.

From T020:
- MOVES shows its function code on the bus; `HAVE_MOVESFC` is 1 in `tb/asm/t_exceptions.s`.
- A MOVEC that clears CACR.IE invalidates the instruction cache through the states CINV uses (`ms` in `ap68080_units.sv`).
- CINV and CPUSH of the data cache are done in all scopes, with pushes of dirty blocks and CINVL's neighbours (`ks` in `ap68080_dcache.sv`, state `M_DC`; `t_ttmode`,
  `t_ec040` 410-417). The corpus replay depends on CPUSHA (`cpusha dc` in `cputest_mon.s`). For the instruction cache every scope but the line still empties all of it.
- An instruction fetch does not see a dirty line of the data cache. Copyback code needs CPUSH, as on the 68040; the compare of this task finds a store into cached
  code, but the new words are then in the data cache only: push the line before the refetch, or say that it is the program's job.
- A reset drops dirty lines (the sweep writes nothing). See T013's note below.
- A copyback store that hits does not touch the bus, but it does count in `dw_busy` until it has left the buffer (one clock each).
- `dr_v` waits for `!dw_pend`. With `SB_N` = 4 nothing can go wrong without it; with 8 a device's read overtakes a store (`t_ttmode` 44 finds it then).
- `t_cache`: test 3 stores into cached code without CINV.
- While IE is set, a store into cached code still leaves the old words in the instruction cache, in chip RAM too: the core's own writes do not
  come back on the snoop port.

From T016:
- `t_integer` (`tb/sets/int_wait.txt`) stores into the next instruction without CINV: in step for 910 of 956 instructions, then the core runs the old word.

From T003:
- Dirty bits are per 16 bytes; CINVL writes the dirty neighbours of the block it drops (MEMORY.md section 2). `t_ec040` tests 415-417. Planted fault: CINVL drops the whole line: must FAIL. Also test that a push does not write clean blocks.

From T013:
- MEMORY.md section 4 says both caches are empty after reset; `t_halt` test 5 and the UM say a 68040's data cache survives a reset. Decide which reset (pin, RESET instruction) clears what; no dirty line may be lost on a keyboard reset.
- See T014: a load that overtakes a store to a mirror of the same memory.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
