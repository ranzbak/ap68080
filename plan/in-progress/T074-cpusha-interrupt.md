# T074 CPUSHA lets interrupts in

## Goal

An interrupt no longer waits for the whole data cache to be written back.

## Why

Paul, 2026-12-26: serial at 57,600 baud is worse than on the AP68040. Paula holds one byte, 174 us at that rate. exec's CacheClearE, CacheClearU and CachePreDMA end in CPUSHA for
any length (ROM 47.115, $DF2, $DF8, $E0C), and an interrupt waits for its end. `tb/asm/bench_cpusha.s` with +cb, 113.44 MHz:

| Data cache | +slowack=0 | 7 | 15 |
|---|---:|---:|---:|
| 960 lines all dirty | 30,499 (269 us) | 49,753 (439 us) | 82,051 (723 us) |
| 960 lines, one long word dirty | 8,988 (79 us) | 12,842 (113 us) | 20,532 (181 us) |
| clean | 538 | 545 | 553 |

An interrupt raised 200 clocks into it: the handler's first instruction comes after the end. The AP68040 (its bench, all 16 KB dirty): 5,260 to 6,734 clocks at 56.72 MHz, 93 to 119 us.
Not proven: that this is what loses the bytes on the board. How often the board's software calls it is not known.

## Files to create or change

`rtl/ap68080_dcache.sv` (`ks`), `rtl/ap68080_commit.sv`; `doc/MEMORY.md` section 2, `doc/ARCHITECTURE.md` section 6

## Idea

An interrupt above the mask ends CPUSHA behind the line in progress, with the PC of the CPUSHA itself in the frame: after RTE it starts again, and lines that are done cost about one
clock. Second: write a dirty line as bursts, if the wrapper's port allows it.

## Acceptance

Latency of an interrupt during CPUSHA under 5 us; CPUSHA ends also under a steady stream of interrupts; no dirty line lost; trace and level 7 as before; planted faults caught.

## Plan

1. `t_cpushirq` first: interrupts at the clocks of every form, eight handlers, storms, masked, trace, level 7, push error, STOP, RESET. It must fail on main by its latency.
2. The data cache ends CPUSHA and CPUSHP when `cm_int` says so, behind the 16 bytes in progress (a 68040 line), and says so (`cm_cut`). A whole set or a whole line is too much: a line takes 118 clocks
   at +slowack=0 and 320 at 15.
3. The next run goes on where the last one stopped (`rp`, `rm`) and goes once round. Beginning at set 0 again would, with a handler that dirties lines of low sets, never come to the end.
4. The units end with a new kind `X_AGAIN`: commit takes the interrupt with the instruction's own PC, without a trace or a commit. The instruction cache is invalidated only by the run that comes to its end.
5. After five times past the last set interrupts wait once: so it ends whatever the handlers do.

## Progress

(dated lines, only added to)

- 26 Dec: `t_cpushirq` fails on main (403086a): test 105, 1,493 clocks with only 12 dirty lines.
- 26 Dec: a cut per set, then per line: over 567 clocks at +slowack=15. Per 16 bytes with the next way in `rm`: passes.
- 26 Dec: the test finds a fault in the first version: a cut decided before anything of a way was written took `kc` and `kd` of the way before, and dirty bits were lost (test 103).
- 26 Dec: the table under "Why" is too low: `bench_cpusha` had 256 dirty lines, not 960, for the cache puts lines 16 KB apart into the same way (I218). The bench now makes one fill more every 16 KB.
- 26 Dec: 585 clocks once for CPUSHA BC: the interrupt came in the last 16 bytes, and the instruction cache's 128 clocks followed. Now an interrupt that waits at that point cuts too.
- 26 Dec: planted faults, round 1: 5 of 27 survive. Added to the test: interrupts at every fifth clock around the end of the data cache's part of CPUSHA BC, and that CINVA is not cut. One is no fault
  (a run that is not cut always passes the last set, so `laps` needs no second term: removed), one, a commit of the cut instruction, is seen by the lock step only.
