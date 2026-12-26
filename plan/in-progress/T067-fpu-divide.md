# T067 Faster FDIV and FSQRT

## Goal

FDIV and FSQRT in about 20 clocks, correctly rounded (today 67 and 66; the 68080 10 and 22). First goal: no test slower than on today's core.

## Needs

T042

## Reads

- `plan/ideas/I210-fast-fdiv-fsqrt.md` (what was considered); `doc/ARCHITECTURE.md` section 9
- `study/README.md` E15: AIBB's FMath is slower on this core than on the AP68040 at half the clock, 1,314 clocks a round against 552

## Files to create or change

- `rtl/ap68080_fpu.sv` and the FPU's divide unit

## Tests to write first

- The FPU corpus of T018 (905 and 48 tests, 0 mismatches) and random operands against the host, all rounding modes, denormals
- Planted: one missing correction step in the last bit

## Acceptance

```
tb/tools/aibb.py run <dir> <sim> FMath      # at most 1,100 clocks a round: today's core's time; target 750
```
The corpus as T018 left it. VM gate: margin not below +1.0 ns, at most 800 LUTs more, DSP blocks free to use.

## If the gate fails

Two bits a clock (about 40 clocks) if its path fits in 8.815 ns; if not, tell Paul that FDIV-heavy code stays slower than today's core.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
