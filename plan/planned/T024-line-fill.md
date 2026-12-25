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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
