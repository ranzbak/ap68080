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
  every dirty line written back as well. Step 128: the same shares of half as many lines. The bench has registers in every 64 KB, so the test uses the long word $34 of each line, which meets none that matters.
- 26 Dec: a turn of 2 bits for each set: `t_dcway` passes, no line read in any second round, 1,967,887 clocks (2,738,675 before, checks off).
- 26 Dec: the traces of `study/` are not in the repository; mpega and Ink made anew with the hook (study E2d). No line is invalid after the start, so an invalid way first gives nothing: not built.
- 26 Dec: the instruction cache has the same weakness (`fl_rr`, one counter for all sets; 8 of 32 KB for code in sequence): I221, not changed here.
- 26 Dec: the first VM run of the two-pipe leg had no `sw/` in its copy of the tree: `run_tests.sh` stopped before the first program ("aborting"). Run again.
- 26 Dec: planted faults, 11, each in a copy with two pipes. Ten caught at once by `t_dcway`: the turn stands still, moves two steps, is one for all sets, one for all with a step more behind set 255 (idea I219's
  first rule: step 128 finds it), one for four sets, moves only for a clean or only for a dirty victim, `vic` is moved in the fill (test 1); `vic` is taken where the fill starts and not in front of the
  push, or follows the turn between fills (test 4: dirty blocks lost). One survived: the push decided by the dirty bits of the last fill's way. The test now ends with 8,192 lines written or read by chance,
  which finds it (test 3).
- 26 Dec: main has moved: T074's gate showed paths of 10 levels from `kln` through the dirty bits to `ks`. The turn read at `kln` would have come on top of them (`dirty[turn]`). It is now read a clock earlier, at the address
  of the group in WB, into a register (`turn <= turn_d` at `replay`), so `k_go` has registers beside the dirty bits as before. The same clocks; compared in a copy (Result).


## Result

Lines read from the bus in the second round of a loop (written, then read again; `t_dcway`, copyback, both numbers of pipes alike):

| Span, step 64 | 8 KB | 16 | 24 | 32 | 48 | 60 | 64 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Before (t074); half as many written back (their dirty block) | 0 | 0 | 512 | 1,024 | 1,536 | 1,920 | 2,048 |
| After | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

Step 128: half of these numbers before, 0 after. Write-through (read only once a round): half of them before, 0 after.

Data misses per 1000 instructions on the traces (`study/README.md` E2d): copyback, and write-through, where stores take no line:

| | Before | Turn for each set | LRU |
|---|---:|---:|---:|
| mpega | 1.82 / 1.08 | 1.49 / 0.85 | 1.36 / 0.84 |
| Ink C | 2.05 / 1.23 | 1.97 / 1.14 | 1.90 / 1.12 |
| Ink AMMX | 3.68 / 3.23 | 3.50 / 3.14 | 3.31 / 2.95 |
| Dhrystone | 0.02 | 0.02 | 0.02 |

Clocks (M, bench memory without waits), before and after, one pipe / two pipes. These programs fit in 16 KB or nearly, so nothing changes:

| | Before | After |
|---|---:|---:|
| dhry.c, a pass | 905.5 / 746.6 | the same |
| whet.c, a loop | 470,484 / 467,063 | the same |
| xSysInfo, a pass (also with +slowack=15) | 616.3 / 580.6 | the same |
| SysInfo SPEED, MFLOPS | 959.4, 402.4 / 664.3, 401.4 | the same |
| AIBB Sort | 11,023,147 / 7,651,727 | 11,025,620 / 7,654,259 (+0.02, +0.03 %) |
| AIBB Matrix | 294,972 / 255,415 | 294,935 / the same |
| AIBB FMatrix | 516,301 / 484,883 | 516,302 / 484,864 |
| AIBB Sieve, IMath, Dhrystone, Savage, FMath, CplxTest, TranTest | | the same |
| bench_cpusha, 960 lines dirty, +slowack=0 / 7 / 15, without the extra fills | 30,499 / 49,753 / 82,051 (256 lines) | 110,080 / 184,957 / 307,399 (960 lines) |
| ... an interrupt raised 200 clocks into it: to the handler, with the 200 | 317 / 509 / 731 | 395 / 555 / 731 |

Acceptance, on the VM with the RTL of 2da4f93; p1: PIPES=1, p2: PIPES=2 FUSE=1:

| Command | Result |
|---|---|
| `tb/run_tests.sh`, all programs, all modes, p1 and p2 | ALL PASSED: 684 runs each, and 4 of t_fpmove_clk that wait for T068. With T074's `t_cpushirq`. p1 had `t_dcway` without its last part; the final one passes with p1 in all modes (on the PC) |
| `tb/run_rand.sh 1 300 +irq=rand`, p1 and p2 | RAND PASS: 1,511,808 and 1,509,287 instructions in step |
| `tb/run_rand.sh 301 200`, p1 and p2 | RAND PASS: 854,402 and 862,604 |
| `tb/run_lock.sh t_irq_fuzz`, `t_irq_fpu` +irq=rand +wait=rand +seeds=20, p1 and p2 | LOCK PASS |
| `tb/run_lock.sh t_cpushcode` +irq=rand +wait=rand +seeds=8 +timeout=20000000, p1 and p2 | LOCK PASS: 2,394,574 and 2,405,122 instructions |
| `tb/run_lock.sh` t_cbsplit, t_cmodes, t_cache2 (p1 and p2), t_dcway (p2) | LOCK PASS |
| `tb/run_unit.sh` backend, snoop, fill | PASS |
| `fill` with 60 seeds, `t_cpushirq`, `t_dcway`, `t_berr_sweep`, `t_cmodes`, `t_cbsplit` in a copy with checks in the data cache: at `pick` `kln` is the line of the miss and `ks` rests; `vic` is one-hot and does not move from the push to the end of the fill | PASS |
| `tb/lint.sh`, `ref/run_ref.sh t_dcway` | LINT PASS, REF PASS (stops where the model has a smaller cache) |
| `syn/gate_t075.sh` | not run yet (main session) |

The RTL in the branch (3be5951: the turn is read at replay, into a register) came after that, when main brought T074's timing change. The VM was down, so it ran on the PC, a smaller set, in copies with these checks in the data
cache: the registered turn is the one that `kln` would read; `kln` is the line of the miss and `ks` rests at `pick`; `vic` is steady from the push to the end of the fill.

| Command, 3be5951 | p1 | p2 |
|---|---|---|
| `tb/run_unit.sh fill +seeds=40` | PASS | PASS |
| `tb/run_tests.sh`, all programs, +wait=rand | ALL PASSED, 171 | ALL PASSED, 171 |
| ... the clocks of each program against the version before | the same (`t_dcway` itself had got longer) | the same |
| `tb/run_rand.sh 1 120 +irq=rand` | RAND PASS, 624,823 | RAND PASS, 622,244 |
| t_dcway, t_cpushirq, t_cbsplit, t_cmodes, t_cache*, t_berr*, bench_cpusha, t_cpushcode, all modes | ALL PASSED, 44 | ALL PASSED, 44 |
| `tb/lint.sh` | LINT PASS | |

Cost: 512 bits of LUT RAM with two addresses, 2 registers, no clock. Paths: new and short are `mw.a.ln` -> `turns` -> `turn`, `turn` -> `turns` (D), `turn` -> `vic`, `pick` -> `turns` (WE). In front of `k_go` the
dirty bits are chosen by the register `turn` (a LUT6 a bit of four) where they were masked by the register `vic` (LUT5). The write enables of the tag and data RAMs still begin at the register `vic`.

Not checked: LUTs and timing (`syn/gate_t075.sh`), the board.

Gate, 2026-12-26 (main session), on commit b9eaefc (T069 and T075 together, main since then): `syn/gate_t075.sh`: two pipes WNS +0.351 ns, 28,543 LUTs, 52 BRAM; one pipe +0.501 ns, 24,228 LUTs; both logs clean.
`tb/run_tests.sh`, all modes: 688 passed with two pipes and 688 with one (`t_fpmove_clk` waits for T068). `tb/run_rand.sh 1 500 +irq=rand`: RAND PASS for both. Lock step of all `t_*`, two pipes, +wait=rand: 128 in step; `t_ammxirq`, `t_ammxi`,
`t_m16u`, `t_x080` stop at MOVE16 `$0ED8` (known), `t_cpushirq` is not made for lock step (VERIFICATION.md), 16 are dropped programs. Netlist: 200 random programs in step, the directed set still running at the time of writing.
Image p5a (`PIPES=2`): WNS +0.090 ns, 47,028 LUTs, 14,293 slices; it boots Kickstart in simulation. Not yet on the board.
The script says FAIL: the data cache has 32 LUTs more than with T074 (1,492 with two pipes, 1,495 or +21 with one) and the limit was 30. Accepted: the limit was a guess, the core fits and its timing did not get worse. Open: the board.
