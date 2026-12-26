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
