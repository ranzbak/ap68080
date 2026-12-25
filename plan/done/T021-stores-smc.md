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
- 2026-12-25: 1012 (a store of the FPU waits in EX while the line is filled) and 1013 (a load misses at every distance from the call of new code) find two more; with chipset writes
  every two to five clocks the existing tests find `no_force` and `no_xall`. The seventh is only a guard, see Result.
- 2026-12-25: t020 (de65e15) merged: its version of OP_SPW and of the state machine that waits for stores; `t_accst` passes.
- 2026-12-25: `t_ipendmask` failed (1) with `+wait=1`: a false hit made an interrupt come in front of a JMP that needs D0, which the program's handler destroys. The program was wrong, not the core:
  its handler keeps D0 now.

## Result

(2026-12-25, in simulation, with t020 at de65e15 and T030 merged; the clock is not measured: `syn/gate_t021.sh`)

| Command | Result |
|---|---|
| `tb/run_tests.sh $(cat tb/sets/mem.txt)`; `sup` | ALL PASSED, both on the final tree. (First run: `t_moves_fc` FAIL, it needs an MMU, `tb/dropped.txt`, and is off the list; `t_ipendmask +wait=1 +snoop=40` FAIL, see Progress) |
| `tb/run_lock.sh t_smc_near`, `+wait=0`, `+wait=rand`, `+wait=rand +cb`, 6 seeds each | LOCK PASS, 352,662 instructions each |
| the same with `t_integer`, `t_x080_rnd`; `t_irq_fuzz +wait=rand +irq=rand` | LOCK PASS |
| `tb/run_tests.sh` with `int_all`, `fpu` | ALL PASSED |
| `mem`, `int_all`, `sup` with `+cb` | those two, and `t_ttmode`, `t_region`, `t_sbcnt`, `t_sbuf`, `audit_push_frame` FAIL as on T020: they compare a line with the memory behind it, the last needs T023 |
| `tb/run_unit.sh` fetch, backend, 100 seeds, `PIPES=1` and `2`; useq | PASS |
| `tb/run_tests.sh t_accst`; `tb/lint.sh`; `ref/run_ref.sh t_smc_near` | PASS |
| `t_cache2`, `t_halt` | FAIL, 2 and 98: bus errors (T023, `tb/sets/int_wait.txt`) |
| cputest corpus, `--sample 300:24`, slices 0001: Basic, `X080=0` | 180 of 181 pass; MOVEC2 fails as listed (16 mismatches) |
| ... MOVEC2, Default; both with `X080=1` | 4 mismatches; 731 and 292: the numbers of T020 |
| main with T032 merged in: `mem`, `sup`, `int_all`, `fpu`, `ammx`; `t_smc_near`, `t_x080_rnd` in lock step, 6 seeds; backend, useq | ALL PASSED; LOCK PASS; PASS. The corpus, the planted faults, `tb_fetch` and `+cb` ran before that merge only |

**Planted faults** (`tmp` scripts, each in a copy): 21. The one of the acceptance, a store never compared with what is fetched: `t_smc_near` FAILs at test 2. 20 found, by `t_smc_near`, `t_reset`, `t_xinv` or
`tb_fetch`; one of them (a store in the clock behind a fill's last) by 8 or more of 75 random runs only. Not found: the state machine does not wait until the invalidation is done (`!xi_busy`). The invalidation goes when fetch has no use for the tag port, and fetch has filled its queue
before the jump comes. It stays: nothing proves it for two pipes or another queue.

**Decisions** (MEMORY.md section 4)
- Resets (T013): the RESET instruction writes dirty lines back and empties the data cache before `nresetout` falls; `rst_req`/`rst_ack` do that for a keyboard reset; a bare `rst_n` drops both caches.
  A 68040 keeps its data cache over both. Here fast RAM leaves its address, and the host may write it: a kept dirty line would go nowhere, or over something newer.
- Dirty lines and instruction fetch (T020): the line is written back before the fill. New code counts however it was stored.
- `dw_busy` (T017): a copyback store that hits counts for one clock, until it has left the buffer; it does not use the bus. RTE waits for no push.
- Mirrors (T014, T015): a load that is noncachable or misses waits for all stores in front of it; one that hits a line of the other address does not see the store, as on every 68040
  (MEMORY.md section 3). `t_sbuf` passes.
- CINVL's dirty neighbours: `t_ttmode` 20; a push writes dirty blocks only: `t_ttmode`, `t_reset` 11.
- For the instruction cache CINVP, CINVA, CPUSHP and CPUSHA still empty all of it, only the line form is exact. That costs fills, never correctness.

**Speed**, clocks with `+wait=1`, T020 (de65e15) and now: `bench_kern` 37,064, 37,077; `bench_insn` 428,617, 428,726; `bench_loop` 44,387, 44,389; `t_btb` 19,396, 19,569; `t_mix` 2,222,524, 2,302,638 (+3.6 %);
`t_ea` 2,031,233, 2,171,896 (+6.9 %). The last two run every instruction once: the two clocks per fill. **A variable in the 64 bytes of a running loop costs 72 to 87 clocks at each store** (a loop of
ADD, MOVE, ADD, DBRA: 78 clocks a round instead of 6). Compilers put variables elsewhere, assembler programs do not always: worth a look on real programs (T042).

**Paths made longer**
- DC2 to DC3: the store's line also goes to `u_stag` (1.5 block RAMs) and `u_gn`; DC3 to EX: tag compare, `fl_a` compare, table, OR to one register (`ex_code`).
- EX to `kill`, `att`: one input more (`ex_code`). `x_any` one more (`cs_n`).
- `inv_v`, `inv_addr`, `inv_all` of fetch: a third source, all registers.
- `kln` through the dirty bits, `if_now`, to the bus unit's `st` (new: dirty RAM, 16-bit zero, 2 more).
- `go`, `stop`: two states more. `clear` in agen: new, ends in a register.

**Block RAM:** 1.5 tiles for the second copy of the tags; 17 tiles stay free with 64 KB, 1 with 128 KB (T047).

**For later tasks:** notes in T022, T023, T040 and T060. With two pipes a store into code must be the last of its group (T060).

### Gate on the VM (main session, 2026-12-25)

`syn/gate_t021.sh` on 5c0eca1: skel_137 WNS +0.196 at 7.315 ns, full_128 +0.052 at 7.815 ns with 13 filler blocks, 87 % of the LUTs: **+1.05 ns at 8.815 ns in a full device** (T032 +1.23).
Core 23,224 LUTs, 45 BRAM (T032 43.5), 21 DSP. The worst path is `issue/uw_raw` to its own address, not T021's; it limits most full fits by now: shorten it before T060.
Two new log messages, waived by name.
