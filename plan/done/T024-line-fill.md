# T024 64-byte line fill on the 16-byte port

## Goal

A cache miss answers the waiting instruction after the first 16-byte burst and completes the line with three more, in both caches.

## Needs

T021

## Reads

- `doc/MEMORY.md` section 2
- `doc/INTERFACES.md` sections 1, 4

## Files to create or change

- `rtl/ap68080_biu.sv`, `ap68080_dcache.sv`, `ap68080_fetch.sv`

## Tests to write first

- `tb/unit/tb_fill.sv`: a store by the CPU into a line while it is being filled; a snoop of that line during the fill; a bus error on the third burst (the line stays invalid, no trap unless the instruction needed that part); a flush during the fill
- Planted fault: a store during the fill overwritten by the late burst: must FAIL

## Acceptance

```
tb/run_unit.sh fill +seeds=200
tb/run_tests.sh $(cat tb/sets/mem.txt) +noburst
tb/run_bench.sh        # Dhrystone and Whetstone results recorded with the clock counts
```

## If the gate fails

If partial lines make the tag logic too complex: fill all four bursts before answering (about 240 ns more per miss; note the cost on mpega with `study/model`).

## Notes from other tasks

From T020, on the Kickstart run's loop in ROM that is 38 % slower than on the AP68040 without the instruction cache. Read in `ap68080_fetch.sv` and `ap68080_biu.sv`, **not
measured**; no beat is read twice within one fill:
- Without the cache a block of 16 bytes is read for one use (`force_x`) and forgotten. A loop inside one block reads all four long words again in every round, also those in front of its
  first and behind its last instruction. Keeping the last one or two blocks valid until a redirect that is not a branch, a store or an invalidation would save most of it.
- A fill cannot be given up: `xs` stays in X_START while `busy`. If fetch has started on the block behind the branch (a branch that the branch cache or D2 finds late), the target waits
  for its four long words first.
- The block is used only when all four long words are in and through the predecoder, then it is read again from the RAM (`rp1`, `rp2`); the wanted word comes first on the bus but waits.
- A dirty victim is written before the fill starts; a buffer for it belongs here if traces with copyback want it.

From T003:
- Dirty bits are per 16 bytes (MEMORY.md section 2): a store into a block that has arrived marks only that block.

## Plan

1. **Code without the instruction cache.** Measure with `tb/asm/bench_nocache.s` (Kickstart's checksum loop at `$F800E0`, eight places in its 16 bytes; a call; a poll; a copy) on this core and on the AP68040
   (`tb/ref040`), and with the Kickstart bench. Then: the last 16-byte block of each of the four ways stays (`kv`, `ka` beside the tags) until a redirect that no branch asks for, a store into it (the store's
   line is compared with them too) or a chipset write (`sn_gone`; the redirect that `refetch` causes drops them). A device's block is still used once.
2. **Data.** The fill becomes a job in the background: the victim's tag goes first, `got` says which blocks are here, the access that waits is issued again when its 16 bytes are in and hits "the line on its way".
   Loads and write-through stores may use what is there; a copyback store and a noncachable access wait for the end, so a line that ends in an error never holds data that memory lacks. A block that is not here:
   again when it comes. A second miss, CINV, CPUSH and the pushes wait for the end of the fill.
3. **Instructions**, the same: blocks of the line on its way serve from the clock they are in the RAM (`fg`, `fh`), if step 3 gains something measurable.
4. T023 merged; `tb/unit/tb_fill.sv` (stores, snoops, bus errors and pushes during fills) with planted faults; the acceptance set; `syn/gate_t024.sh`.

## Progress

(dated lines, only added to)

- 2026-12-25: `tb/ref040/build.sh` did not build since T021 (new ports of the core); fixed.
- 2026-12-25: measured before the change: the loop reads 9.1 long words of code a round, the AP68040 4.7 to 4.9 (its burst unit reads the line once a round; here the block behind the loop is read too),
  and 1 of data. So the slow part is the bus, not the pipeline: ROM is read over the chipset's 16-bit bus with the OSD's settings of the Kickstart run.
- 2026-12-25: step 1: 0.8 long words of code a round (wrong paths behind BCC and DBRA). Kickstart's overlay off at 131.2 ms instead of 979.7 (AP68040 711.8): the checksum takes 111 ms, not 960.
- 2026-12-25: tried and left out: a "used again" bit that keeps the loop's block when fetch runs ahead of a wrong DBRA: 0.65 instead of 0.83 long words, 1 to 4 % of the loop.
- 2026-12-25: planted faults for step 1: seven, six found by `tb_fetch`, `tb_snoop` and `t_smc_near`; the seventh (a device's block is kept) by the new `t_region` 72.
- 2026-12-25: step 2, planted faults: ten, seven found by `tb_fill`. A line invalidated while it comes in was not (the bench never changed memory behind the cache), nor a noncachable store into it: `tb_fill` has both
  now and finds them. Not found: `aerr` set for an access that no longer waits (`st == W_FILL`); it is a guard.
- 2026-12-25: step 3 built, tested and taken out again: cold straight code 5 to 8 % faster (`bench_miss` 7), but Kickstart to its first disk access 951.1 instead of 951.4 ms, Ink no gain, Dhrystone and Whetstone have no misses. It needed
  a 26-bit compare and more state in fetch, where the worst paths are.
- 2026-12-25: T023 merged (da85f67). `t_exceptions` 141 then failed: with the cache off its target was in a block that fetch had held since before the error was armed. The test drops it now (CINVA).

## Result

A load goes on after the first burst; code without the instruction cache runs short loops without the bus. Fetch still waits for the whole line (below). Timing is not measured: `syn/gate_t024.sh` waits for the VM.

On the VM (Verilator, one pipe unless noted), T023 merged at da85f67:

| Command | Result |
|---|---|
| `tb/run_unit.sh fill +seeds=300`; `+seeds=60 +first=1001 +noerr` | PASS; the second FAIL at first (the bench asked for bus errors in spite of `+noerr`), PASS after that was corrected |
| `tb/run_tests.sh $(cat tb/sets/mem.txt)`, also `+noburst`; the sets `sup`, `int_all`, `fpu`, `ammx` | ALL PASSED |
| `tb/run_tests.sh t_berr t_berr_sweep audit_rte_fault_* audit_rte_natural_0000 _300c audit_push_frame audit_negx_1 audit_roxl_1`; `t_berr t_berr_sweep t_exceptions t_halt t_xnest +snoop=3` | ALL PASSED |
| `tb/run_unit.sh backend` 200 seeds, `fetch` 100, `snoop`; with `PIPES=2` 100, 100, `snoop`; `mem_port_model`; `slow` | PASS |
| `tb/run_lock.sh` `t_smc_near`, `t_berr_sweep`, `t_mix`, `t_cache2`, `t_region` (`+wait=0` or `rand`, some `+cb`); `t_irq_fuzz +irq=rand +seeds=20` with `+wait=rand` and `+wait=0 +cb` | LOCK PASS |
| Kickstart 40.68 in simulation, 68080, to the first disk access | PASS |
| the superproject's `sim/ap080_bridge` with this core (t022's copy) | `t_ddr3` PASS; **`t_ichip` FAIL, test 9 only**: it wants 1000 fetches from a loop that may not be cached, and there are 4 now. The test must change with the core |
| `tb/lint.sh` | LINT PASS |

| Clocks (M) | Before | After | AP68040 |
|---|---|---|---|
| Kickstart's checksum loop, long words of code a round | 9.1 | 0.8 | 4.7 |
| the same, clocks a round, 0 wait / 13 to the first beat | 45 to 64 / 89 to 124 | 23 to 28 / 39 to 49 | |
| Kickstart: overlay off / first disk access, ms | 979.7 / 1,793.5 | 131.2 / 951.4 | 711.8 / 1,551.7 |
| `bench_miss`: six loops that read cold lines, 0 wait | 189,161 | 153,458 | |
| ... 13 clocks to the first beat | 412,825 | 359,067 | |
| Ink C (before T023 was merged), 0 wait / 13 to the first beat | 9,531,045 / 12,662,954 | 9,522,203 / 12,638,179 | |
| Dhrystone, cycles an iteration; Whetstone, a loop | 944.5; 522,166 | 944.6; 522,166 | |

Kickstart's gain is all from step 1. mpega was not run (a third-party program); its trace has 1.36 data misses in 1000 instructions, so a few per cent at most.

**Planted faults**, each in a copy: 18, 17 found (`tb_fetch`, `tb_snoop`, `t_smc_near`, `t_region` 72, `tb_backend`, `tb_fill`). Not found: `aerr` for an access that no longer waits, a guard. A block with a bus error that is kept: only by seed 163 of `tb_fill`.

**Left out:**
- Instructions after the first burst (in the goal): see Progress; the RTL is in commit 350a6f5.
- Dropping a fill nobody wants: a burst cannot be stopped. The block of a wrong path is kept instead, and often serves later.
- A buffer for dirty victims; a copyback store that misses waits for the whole line (`bench_miss` 206 is unchanged).

**Defects in earlier work:** `tb/ref040/build.sh` did not build since T021 (fixed). `t_exceptions` 141 counted on a refetch (changed).

**Limits:** code that ran from low memory with the ROM overlay on and runs there again after it went off, with only branches between and at most four blocks, is seen as it was. No known program does that; CINV or any exception drops the blocks.

## Gate on the VM (2026-12-25, `syn/gate_t024.sh`; the tree has T023, not T036)

- Core alone at 7.315 ns: WNS +0.075, 24,267 LUTs (T022: 23,716), 12,983 flip-flops, 46.5 BRAM, 21 DSP.
- Full device (56,470 LUTs, 96.7 % of the slices) at 7.815 ns: WNS +0.391, reaches 7.42 ns: **1.39 ns left at 8.815** (T022: 1.33).
- The script's FAIL was two new messages in the synthesis log: bit 7 of the special status word is always 0, and `sec` of the second push is always 1. Both are
  meant so and stand in `syn/log_waivers.txt` now; the check passes.

## Behind the merge with T036 (2026-12-25, on the VM)

The sets `fpu`, `mem`, `sup`, `ammx` and `int_all` ALL PASSED; the units `useq`, `fill`, `fetch +seeds=60`, `backend`, `snoop`, `slow`, `mem_port_model` PASS; `t_irq_fuzz` 12 seeds and `t_irq_fpu` 6 LOCK PASS;
every program of the sets in lock step with `+wait=rand`: 128 PASS, 4 FAIL as before: `t_ammxirq`, `t_m16u`, `t_x080` at MOVE16 `$0ED8`, and `t_reset`.  No corpus run yet: T019.
`sim/ap080_bridge` in the superproject: test 9 rewritten (the loop is fetched again after other code), PASS; with the instruction cache left on, it fails.

