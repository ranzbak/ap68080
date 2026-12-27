# I229 NaN and infinity in the FPU's pipeline

## Goal

FMOVE, FADD, FSUB, FCMP and FMUL with a quiet NaN or an infinity as operand take the pipeline, as ordinary numbers do, and not the state machine (10 to 12 clocks, one at a time).

## Needs

T068 (done)

## Reads

- `doc/ARCHITECTURE.md` section 9, "Speed"
- `plan/ideas/I210-fast-fdiv-fsqrt.md`, its last point: two class bits for each register, 60 to 100 LUTs (E). The FPU with `fpif` has 6,530 of its 6,600 LUTs

## Files to create or change

- `rtl/fpu/`, not decided

## Tests to write first

- `tb/run_unit.sh fpu53` with more special operands; the FPU corpus; `t_fpexc` (a signalling NaN and an invalid operation stay with the state machine)
- clocks: `tb/tools/sysinfo.py`

## Acceptance

not decided

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

- 27 December 2026, board, image p7a: SysInfo 4.4 shows 20.41 MFLOPS where T068 had promised about 69. SysInfo sets no FPU register; after a reset they are NaN. `tb/tools/sysinfo.py` had put 1 and 2 into them.
  M, core 74d1bd4, clocks a pass: NaN 276.9 (20.5 MFLOPS), infinity 276.8, zero 72.5, ordinary numbers 73 to 82 (69 to 78). A V4 at 99.26 MHz: 52.5 (94.49 MFLOPS).
- xSysInfo up to 0.12.0 runs into infinity after 4,570 passes: 80 clocks a pass there, about 10 MFLOPS on the board. Its fixed loop (f3f66a4) stays finite: 51.5.
- AIBB's FMath consists of such operands too (`study/README.md` E15). No real program is known to gain.

## Result
