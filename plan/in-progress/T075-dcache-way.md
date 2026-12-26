# T075 The data cache uses all four ways

## Goal

Data that is read or written in sequence uses the whole 64 KB. Today `vic` in `rtl/ap68080_dcache.sv` moves on with every fill, whatever the set: lines n and n + 256 get the same way, so a stream uses 16 KB
and a loop over 17 to 64 KB misses on every line (idea I219, found in T074).

## Needs

T074

## Reads

- `plan/ideas/I219*`, `rtl/ap68080_dcache.sv`, `doc/MEMORY.md`, `tb/asm/bench_miss.s`, `study/model/cache.py` (it assumes LRU: its numbers are for the cache we wanted)

## Files to create or change

- `rtl/ap68080_dcache.sv`, `tb/unit` of the data cache, one directed test, `doc/ARCHITECTURE.md`, `doc/MEMORY.md`

## Tests to write first

- A loop over 8, 16, 24, 32, 48 and 60 KB, read and written, second round: misses counted. Red today from 24 KB on.
- The same with a step of 128 bytes (every other set), so that a rule that only looks at set 255 fails.

## Acceptance

- No miss in the second round of a loop up to 64 KB in sequence, with either step.
- The way of a set turns on its own (2 bits a set), or a rule that passes both tests with fewer LUTs. Measure on the traces of `study/` against today's rule and against LRU: misses per 1000 instructions for mpega, Ink and Dhrystone.
- Clocks before and after: dhry.c, xSysInfo, AIBB, SysInfo; none slower by more than 0.5 %.
- run_tests.sh in every mode, run_rand.sh, run_lock.sh, PIPES=1 and PIPES=2 FUSE=1; the T074 tests still pass, and the 960 dirty lines of `bench_cpusha` no longer need its extra fills.
- syn/gate_t075.sh: WNS >= 0 with one and two pipes, at most 30 LUTs more than t074, no path that touches `vic` over 9 levels.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
