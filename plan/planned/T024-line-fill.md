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

From T003:
- Dirty bits are per 16 bytes (MEMORY.md section 2): a store into a block that has arrived marks only that block.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
