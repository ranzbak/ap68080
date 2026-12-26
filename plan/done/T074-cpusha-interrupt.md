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
- 26 Dec: the table under "Why" is too low: `bench_cpusha` had 256 dirty lines, not 960, for the cache puts lines 16 KB apart into the same way (I219). The bench now makes one fill more every 16 KB.
- 26 Dec: 585 clocks once for CPUSHA BC: the interrupt came in the last 16 bytes, and the instruction cache's 128 clocks followed. Now an interrupt that waits at that point cuts too.
- 26 Dec: planted faults, round 1: 5 of 27 survive. Added to the test: interrupts at every fifth clock around the end of the data cache's part of CPUSHA BC, and that CINVA is not cut. One is no fault
  (a run that is not cut always passes the last set, so `laps` needs no second term: removed), one, a commit of the cut instruction, is seen by the lock step only.
- 26 Dec: `tb/run_lock.sh t_cpushcode +irq=rand` reaches the script's limit of 8,000,000 clocks (in step; 8,346,787 with seed 1, main 7,239,585: 17,129 interrupts, many of them restart a CPUSHA).
  With +timeout=20000000 it passes. `t_s1irq +irq=rand` fails on main too (test 9): it is not made for it.

## Result

Clocks from the interrupt (raised 200 clocks into CPUSHA DC, 960 dirty lines) to the handler's first instruction, `bench_cpusha +cb`, PIPES=2, 113.44 MHz:

| | +slowack=0 | 7 | 15 |
|---|---:|---:|---:|
| before (403086a) | 109,951 (969 us) | 184,854 (1,630 us) | 307,336 (2,709 us) |
| after | 195 (1.7 us) | 355 (3.1 us) | 531 (4.7 us) |
| CPUSHA DC without an interrupt, before and after | 110,080 | 184,957 | 307,399 |
| ... one dirty long word a line, before and after | 29,433 | 46,682 | 76,932 |

These include the store that asks for the interrupt. `t_cpushirq` measures from the clock of the request itself: 504 clocks (4.4 us) at most at +slowack=15 (limit 567).

On the VM, after the merge of main (T067), p1: PIPES=1, p2: PIPES=2 FUSE=1:

| Command | Result |
|---|---|
| `tb/run_tests.sh`, all programs, all modes, p1 and p2 | ALL PASSED: 680 runs each, and 4 of t_fpmove_clk that wait for T068 |
| the same programs on main's RTL, +wait=rand | same clocks, but `bench_cpusha` (it has an interrupt); `t_cpushirq` fails there |
| `tb/run_rand.sh 1 300 +irq=rand`, p1 and p2 | RAND PASS both: 1,494,711 and 1,509,650 instructions in step; a CPUSH was cut in 108 and 107 of the 300 programs |
| `tb/run_rand.sh 1 120` against main's RTL, the 60 programs without interrupts | same clocks with one pipe and with two |
| `tb/run_lock.sh t_irq_fuzz`, `t_irq_fpu` +irq=rand +wait=rand +seeds=20, p1 and p2 | LOCK PASS |
| `tb/run_lock.sh t_cpushcode` +irq=rand +wait=rand +seeds=20 +timeout=20000000 | LOCK PASS both: 6,004,711 and 5,996,264 instructions |
| `tb/run_unit.sh backend` and `snoop`, p1 and p2; `fill` | PASS; seeds 1 to 20 |
| `tb/lint.sh` | LINT PASS |
| `syn/gate_t074.sh` at bdc3d86 | WNS +0.221 (p2, 28,452 LUTs, 52 block RAMs) and +0.246 (p1, 24,172 LUTs); GATE FAIL: three paths of 10 levels from `kln` to `ks`, and a message for `fp_x.k[2]` |
| ... after the change below | not run yet (main session) |

Planted faults, 26, each in a copy, with one or two pipes. 25 caught by `t_cpushirq`: stale `kc` (201); the first set not visited again, the start not at `rp`, the start's set not moved on, the last
set cut (101, timeout); RESET's flush from set 0 (809); no invalidation of the instruction cache, two ways (timeout); traced twice (509); the next PC stacked (101); tags or dirty bits of ways and blocks
that are left (101, 101, 101, 101, 708); no `laps`, a handler's CPUSH ends `laps`, no minimum (timeout); a masked request (402); a page's end and carry (101); no `cm_cut` (101); CINVA cut in the data cache
or in front of the instruction cache (906); no cut in front of the instruction cache (105 at +slowack=15). One, the cut instruction seen as a commit, only by the lock step (`t_cpushcode +irq=rand`).

Not changed: CINVA (640 clocks for BC, an interrupt waits up to 1,100 at +slowack=15), and an interrupt behind a store miss with a dirty victim (about 370 clocks at 15).
Second part: the wrapper has no line write today; the DDR3 behind it could take one: I220. Found on the way: I219.

After the gate (26 Dec): `klast`, `kmark` and the dirty bits that K_SEL reads (`dirty_q`) are registers now, a clock old. What they come from (`kln`'s set, `kop`, `rp`, `rm`, `kfst`, the dirty RAM) changes only
when `ks` goes to K_LOOK, or in K_SEL's cut, where `kcut` stands in front of `klast`; and every way to K_END and K_SEL has a clock of K_LOOK in it, `kset`'s too. No clock is added. The dirty bits are in it
because T065's and T067's fits, before this task, had 10 levels from `kln` to `ks` already. `fp_x.k` is always X_EXC: waiver for bit 2.

On the VM, in a copy that compares the three with their unregistered values in every clock of K_END and K_SEL (it stops with `klast` one clock later): `run_tests.sh` p2 all modes and p1 +wait=rand,
`run_rand.sh 1 100 +irq=rand` p1 and p2, all with the clocks of bdc3d86; `t_cpushirq` +slowack=15 504 clocks at most; `bench_cpusha` the numbers above; `t_cpushcode` in lock step, 20 seeds, p2;
`fill`, `backend` p1 and p2, `snoop` p2: all pass. Faults planted, all caught by `t_cpushirq` (101): the first set not visited again, a page's end, the last set cut, `klast` a clock late, the first set ends the round.

Gate, 2026-12-26 (main session), `syn/gate_t074.sh` at 137284a: two pipes WNS +0.197 ns, 28,452 LUTs, 52 BRAM; one pipe +0.583 ns, 24,163 LUTs; both logs clean. The script says FAIL for two paths of 10 levels, `kln` to `ks`,
slack 1.23 and 1.36 ns. Accepted: T065's and T067's fits had the same paths with 10 levels and 0.73 to 1.01 ns, so T074 did not make them, and they are far from the worst.
Open: the proof on the board. Before: a ZModem transfer at 57,600 baud on image p3a (without T074) stepped back 80 times in its first 297 KB, 2.2 KB/s.

Board, 2026-12-26, ZModem (`sz -b`) at 57,600 baud, sent by the Ink session: image p3a (without T074) 132 step-backs, 637,952 bytes sent again, about 2,200 to 2,500 B/s (MpegaCombo.zip, 504,958 bytes);
image p5a (with T074) none, nothing sent again, 5,453 B/s (Mesh.zip, 568,711 bytes). Two different files, so not a strict comparison; p5a also has T065, T067, T069 and T075.
At 115,200 baud, p5a with the same file as p3a (MpegaCombo.zip): no step-back, 10,472 B/s, one run.
