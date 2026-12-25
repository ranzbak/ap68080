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

## Result

(test command, result, commit hash)
