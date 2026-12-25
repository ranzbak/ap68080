# I210 Faster FDIV and FSQRT

## Goal

Divide and square root in 10 to 20 clocks instead of 67 and 66 (T026: 55 of them are the bits, one a clock; the rest classifies, normalises and rounds), as the 68080 (10 and 22, pipelined, about 40 bits).

## Needs

T026

## Reads

- `doc/ARCHITECTURE.md` section 9

## Files to create or change

- not decided

## Tests to write first

- not decided

## Acceptance

not decided

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

A table for the first approximation and Newton steps on the FPU's own multiplier, with a last step that makes the result correctly rounded. 170 DSP blocks are free. Two bits a clock is the smaller step: about 40 clocks (E), but it puts two subtractions in one clock, the path that held the 80-bit unit at 97 MHz. Worth it only if the board shows that divides cost time: measure their share in Ink and AIBB first. (T029: with the FPU beside the
integer pipeline the model gives Whetstone 1.88 instead of 1.71 for 38 clocks.)
