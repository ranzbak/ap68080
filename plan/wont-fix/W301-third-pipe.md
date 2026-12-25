# W301 Third pipe, three decoders, three ALUs, six instructions per clock

## Goal

Paul's list: 3 decoders, 3 EA units, 3 ALUs, up to 6 instructions per clock.

## Needs

none

## Reads

- `doc/FEASIBILITY.md` N1
- `study/README.md` E2, E4, E6

## Files to create or change

- none

## Tests to write first

- none

## Acceptance

n/a

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

**What it is, who notices:** speed only. The model gives 0 to +3 % over two pipes (`study/README.md` E2); six instructions in one clock never occurred in 2.7 million traced instructions.

**Why not (not possible: clock and fit):** the instruction window for three decoders misses 8.815 ns by 1.85 ns alone on an empty device, with lengths already predecoded (M, E6). The register file with the ports of three pipes is 7,226 LUTs (M, E4). With a third decoder and ALU the CPU is about 38,500 LUTs and the image 57,200 of 63,400 (E, with the FPU of T026); the largest image ever built, 56,349, filled 99.7 % of the slices.

**Why Apollo managed:** they did not. Released 68080 cores have two pipes; the third is announced (documented: December 2024 manual, chapter "The 080 Integer Unit"; knowledge base `core/cpu-68080/superscalar-issue.md`).

**What it would take:** a device about twice as large and faster (Kintex-7 class), and it would still be worth 0 to 3 %.

## Stretch goal (Paul, 2026-12-25)

Paul would like three pipes as a stretch goal. Look at it again after T062 (two pipes) and T070 (the V4 gate), with these questions:
- What does T062's core leave: clock, slices? A third pipe asks for about 6,500 to 8,000 LUTs (BUDGET.md).
- What would it gain on the benches of T070? The model says 0 to 3 % over two pipes with fusing (study/README.md).
- Can the window take three instructions with one clock more in front, and what does that cost in branches?
- Is there a larger device by then? The core stays vendor neutral, `PIPES` stays a parameter, and nothing may assume two.
