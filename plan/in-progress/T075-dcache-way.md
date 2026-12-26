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

1. `t_dcway` first: spans of 8 to 64 KB, step 64 and 128, write-through and copyback, the cache empty or full of other lines; the bus reads and writes of the second round counted. Red on t074.
2. The rule: a turn of 2 bits for each set in a LUT RAM with one address, that of `kln`, which holds the line of the miss from the first clock of W_VIC on, as the dirty bits already use it. Where W_VIC ends (`pick`)
   `vic` takes the way and the turn goes on. `vic` then stays until the next `pick`: over the push (`kop.vic`) and the fill. No clock more; `vic` stays a register in front of the write enables.
   A fill that is given up has used its turn: harmless. The start value does not matter: four fills in a set take four ways from any start.
3. Traces: today's rule, 2 bits a set, LRU, for mpega, Ink, Dhrystone. An invalid way first only if they show a gain.
4. `bench_cpusha` without its extra fills. Planted faults. Acceptance, `syn/gate_t075.sh`, documents.

## Progress

(dated lines, only added to)

- 26 Dec: `t_dcway` fails on t074 at the third loop (24 KB, test 1). All its numbers there, step 64: nothing read up to 16 KB; 24 KB 256 of 384 lines a round; from 32 KB on every line, and in copyback mode
  every line written back as well. Step 128: the same shares of half as many lines. The bench has registers in every 64 KB, so the test uses the long word $34 of each line, which meets none that matters.
- 26 Dec: a turn of 2 bits for each set: `t_dcway` passes, no line read in any second round, 1,967,887 clocks (2,738,675 before, checks off).
- 26 Dec: the traces of `study/` are not in the repository; mpega and Ink made anew with the hook (study E2d). No line is invalid after the start, so an invalid way first gives nothing: not built.
- 26 Dec: the instruction cache has the same weakness (`fl_rr`, one counter for all sets; 8 of 32 KB for code in sequence): I221, not changed here.
- 26 Dec: the first VM run of the two-pipe leg had no `sw/` in its copy of the tree: `run_tests.sh` stopped before the first program ("aborting"). Run again.
- 26 Dec: planted faults, 11, each in a copy with two pipes. Ten caught at once by `t_dcway`: the turn stands still, moves two steps, is one for all sets, one for all with a step more behind set 255 (idea I219's
  first rule: step 128 finds it), one for four sets, moves only for a clean or only for a dirty victim, `vic` is moved in the fill (test 1); `vic` is taken where the fill starts and not in front of the
  push, or follows the turn between fills (test 4: dirty blocks lost). One survived: the push decided by the dirty bits of the last fill's way. The test now ends with 8,192 lines written or read by chance,
  which finds it (test 3).


## Result

(test command, result, commit hash)
