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

1. **Is the store into code?** Found out before the store commits, so that the next instruction never gets out. A second copy of the instruction cache's tags
   (written with the first, block RAM) is read with the store's address in DC2 and compared in DC3; the line that is being filled is compared too. The result is one
   register in EX (`code`). Fetch keeps its own tag port.
2. **Instructions fetched from a line that the tags no longer name** (its way was filled again, the chipset dropped it, or it was never valid because it may not be cached):
   a flag `stale` in fetch, set by every tag write and by the use of a block that is not kept, cleared by a redirect and when nothing is left in front of fetch. While it is set
   every store counts as one into code. That costs a flush too many now and then and saves a compare with every stage.
3. **Then:** the store's line goes to the invalidation port of fetch at commit, in front of the snoop queue. At the end of the instruction the state machine of
   `ap68080_commit.sv` takes over as for a trace or an interrupt with nothing to do, waits until the invalidation is done, and jumps to the next instruction.
4. **Copyback:** an instruction line is asked for only when the store buffer is empty and no dirty block of the line is in the data cache. The dirty bits of its set
   say so in one clock nearly always; if not, issue stops, `ks` writes the line back (it stays valid), and the fill goes on. So new code is seen however it was stored,
   as in the reference model.
5. **Resets.** 68040 UM 8.2.1: a reset leaves the data cache alone; the RESET instruction touches no cache. Here fast RAM is no longer at its address after either
   (autoconfig), and the host may have written RAM meanwhile. So dirty lines go out before: the RESET instruction writes back and empties the data cache before `nresetout` falls,
   and a new pair of ports (`rst_req`, `rst_ack`) lets the wrapper ask for the same before it pulls `rst_n`. A bare `rst_n` drops everything, in both caches.
6. Tests: `t_smc_near` (stores 2 to 30 bytes ahead, in this and the next line, with and without a branch between, write-through and copyback, through MOVEM, MOVE16, a store over a line end),
   `t_cpush`-like cases beside those of `t_ttmode`, `t_halt` 5 through the new ports, `tb/sets/mem.txt`.

## Progress

(dated lines, only added to)

- 2026-12-25: `t_smc_near` first: red on the core of T020 (test 2), green on the reference model. Then items 1 to 5 of the plan.
- 2026-12-25: item 2 with one flag was too coarse: nearly every program has a fill of a way that was in use, and from there to the next redirect every store ended its instruction with a jump
  (`t_exceptions` failed 142, it counts on a loop). With "the 4 KB they lie in, two such regions count as all": `t_mix` 14 %, `t_ea` 18 % slower, 7,281 false hits. Now six bits of the
  line's address in a table (64 entries of 8 bits, forgotten all at once by counting): the false hits are gone.
- 2026-12-25: found while the code was read, not by a test: a block that is not kept is used some clocks after its fill, and was compared with nothing in them. `tb_fetch` has a check now
  that every store into the line of an instruction behind it is noticed (seeds 1 to 200); it found that the table was forgotten too early while D1 waits with half an instruction.
- 2026-12-25: T030 merged. OP_SPW in `ap68080_issue.sv`: both changes kept (an accumulator needs N_ACC, everything else waits).
- 2026-12-25: planted faults: seven of 21 were not found at first. New tests 1009 (a store waits in the buffer while its line is asked for), 1010, 1011 (a long word over a line end, one of
  the lines in the cache) find two of them.

## Result

(test command, result, commit hash)
