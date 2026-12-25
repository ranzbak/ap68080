# T028 Units work while the instructions behind them go on

## Goal

Shifter, multiplier, FPU and AMMX unit accept a new operation every clock, and only an instruction that needs a
result waits for it. In the skeleton of T012 the whole pipeline waits for every unit.

## Needs

T015, T016. Before T018 and T032, which use it.

## Reads

- `doc/ARCHITECTURE.md` section 3 (units, stalls), section 6
- `doc/BUDGET.md` section 4, "Speed of the skeleton"
- `study/model/skeleton.py`

## Files to create or change

- `rtl/ap68080_units.sv`, `ap68080_agen.sv` (the wait of RR), `ap68080_commit.sv`

## Tests to write first

- `tb/unit/tb_backend.sv`: random mixes of unit operations and ALU operations with and without dependences: data
  register, flags, address register, FP and AMMX register, store data; against a model in program order
- A trap, an interrupt and a wrong prediction while each unit is busy: no register of a killed instruction changes, no
  result of an older one is lost, FPU exceptions stay precise as `doc/ISA.md` section 3 asks
- `tb/asm/t_overlap.s`: clock counts of short loops (shift chain, independent multiplies, FADD beside integer code, AMMX kernel)
- Planted faults: one dependence check removed per register kind; each must FAIL

## Acceptance

```
tb/run_unit.sh backend +seeds=200
tb/run_tests.sh t_overlap t_skel ; tb/run_lock.sh t_overlap +wait=rand
```
`study/model/skeleton.py`, row "overlapped" within 5 % on the five traces with the clocks measured by `t_overlap`.
On the VM: the clock gate of T012 again, margin of the full device not below +0.5 ns.

## If the gate fails

Keep the order AMMX, multiply, FPU, shift: AMMX gives most (mpega 1.64 -> 2.83), then multiply and shift (Ink C), then
the FPU (Whetstone). Build as many as meet the clock.

## Notes from other tasks

From T016 (proposal):
- Can take one a clock: shift/BCD (`ap68080_slow`; ROXL, ROXR need the second clock), multiply (the product registers of `MPIPE`), AMMX. They need a tag of the destination and a result port
  each, or one shared by a fixed latency. Divide goes on beside the others with its own tag.
- Leave blocking: bit fields and the compare. Bit fields use one rotator two or three times, are always a sequence of uops over T0..T3, and are rare; CAS, CAS2 and CHK2 too.
- State that a unit writes and a later uop reads without a register number: `latch` (LATCH to BF, CAS, CHK2, FPU), `hiin` (MDHI to DIV), `md_hi` and `md_ovf` (MUL, DIV to MDRES), `off`, `w`, `top`, `lo`,
  `nb` in `ap68080_bf` (BFSET to BF, RT_HEAD, RT_TAIL), `cas2_eq` (CAS2C to CAS2W, CAS2R, RT_CAS2). Each needs its writer done before the reader's T+1; RT_* before the reader is in RR.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
