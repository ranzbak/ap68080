# T077 The instruction cache uses all four ways

## Goal

Code in sequence uses the whole 32 KB. Today `fl_rr` in `rtl/ap68080_fetch.sv` moves on with every fill, whatever the set: a loop body over 8 KB misses on every line (idea I221, found in T075).

## Needs

T075

## Reads

- `plan/ideas/I221-code-way.md`, `plan/done/T075*` (the same fault in the data cache: its rule, its planted faults), `rtl/ap68080_fetch.sv`, `doc/ARCHITECTURE.md`, `study/README.md` E2d

## Files to create or change

- `rtl/ap68080_fetch.sv`, one directed test, the unit bench of the fetch unit if it needs it, `doc/ARCHITECTURE.md`

## Tests to write first

- A loop of 4, 8, 12, 16, 24 and 30 KB of straight code; the fills of the second round counted. Red today above 8 KB.
- Code whose lines are 128 bytes apart (every other set), so that a rule that only looks at the last set fails.

## Acceptance

- No fill in the second round of a loop up to 30 KB, with either step.
- Clocks before and after: dhry.c, xSysInfo, AIBB, SysInfo; none slower by more than 0.5 %. Misses per 1000 instructions on the trace of mpega.
- run_tests.sh, run_rand.sh, run_lock.sh, the fetch unit bench, with PIPES=1 and PIPES=2 FUSE=1.
- syn/gate_t077.sh: WNS >= 0 with one and two pipes, at most 20 LUTs more than main, no path that touches the way over 9 levels.

## If the gate fails

Read the turn a clock earlier into a register, as T075 did. If that costs a clock for each fetch or fill, stop and report.

## Plan

1. `t_icway` first: straight code of 4 to 30 KB, each line at 64 or 128 bytes from the last, made at run time in memory that was never fetched; every line adds its own number and each word counts, so a line from the wrong way shows.
   The bench counts code beats in the watch window (new: `$F2CC`); round 1 must read the lines, round 2 nothing. Red on main above 8 KB.
2. `tb_fetch` gets a check of its own: the way whose tag goes is the way that is written and whose tag comes, for the whole fill, and it is the next one of its set.
3. The rule: 2 bits for each set in a LUT RAM (`turns`), no reset. Read at `f3_pc`, the register that names the held block, where the fill starts (X_START): `fl_way` takes the turn there as it took `fl_rr`. No clock more, one LUT RAM
   between two registers. Written while `fl_inv` holds (`fl_way + 1` at `fl_a`, all registers), together with the victim's tag. Nothing reads it before: the next fill starts when this one is over.
4. `f3_vv` read the tag of the way `fl_rr` straight behind the block RAM. Now the four valid bits go into registers there (no choice of way behind the block RAM: shorter), and the turn picks one where the fill starts, into `fl_vv`.
5. Blocks that may not be cached (`kv`) take the way of a fill too. With one turn for all sets four such blocks one after the other always had four ways; blocks of two sets can now meet in one. `bench_nocache` before and after.
6. Planted faults, acceptance, `syn/gate_t077.sh`, documents.

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
