# T012 Skeleton core and the clock decision

## Goal

**The biggest risk of the project.** Join fetch, the real decoder ROM, one-pipe issue, the back end and all reused units into a core of the final size that executes a small program, and measure whether it meets 8.815 ns alone and in a full device. The result fixes the clock.

## Needs

T010, T011

## Reads

- `doc/BUDGET.md` sections 4 and 5
- `doc/FEASIBILITY.md` sections 3 (D1) and 6
- `doc/ARCHITECTURE.md`
- `study/rtl/x_full.sv` and `study/vm/run3.sh` (how to fill a device)
- `study/README.md` E8 to E11
- `doc/TRAPS.md` T1-T5

## Files to create or change

- `rtl/ap68080_issue.sv`: D1 to D3 for one pipe, direct micro-operations only
- `rtl/ap68080_decode.sv` from `ap68040_decode.sv`: attribute ROM output registered at the end of D2
- `rtl/ap68080.sv`: the top. `ap68040_muldiv`, `ap68040_alu_slow`, the FPU with `ap68040_fpif`, and `ap68040_ammx` are instantiated behind operand and result registers with start/done (`doc/INTERFACES.md` section 4) so that they are in the netlist with real fan-in and fan-out; the FPU has its clock enable every second clock
- `syn/ap68080.xdc`: the two-clock constraint of the FPU island (`doc/ARCHITECTURE.md` section 9)
- `syn/full.sv`: the core plus filler on a second clock, as `study/rtl/x_full.sv`
- `tb/asm/t_skel.s`

## Tests to write first

- `tb/asm/t_skel.s`: MOVE, MOVEQ, ADD, SUB, CMP, AND, LEA, Bcc, BSR/RTS, JSR (An), with (An), (An)+, -(An), d16(An), d8(An,Xn) and absolute operands, one MULU, one FADD, one PADDB; ends in the bench's PASS protocol with a checksum. It must run on the skeleton in `tb/tb_ap68080.sv`.
- The same program with one ALU result bit inverted in the RTL must FAIL (proves the bench looks)

## Acceptance

```
tb/run_tests.sh t_skel                          # ALL PASSED under +wait=0 and +wait=rand
tb/lint.sh
```
On the VM, one script `syn/gate_t012.sh` with these fits in parallel:
```
syn/ooc.sh skel_113 ap68080 8.815  PIPES=1
syn/ooc.sh skel_094 ap68080 10.578 PIPES=1
syn/ooc.sh full_113 full    8.815  PIPES=1    # filled to 89-90 % LUTs and >= 96 % slices; check util.rpt
syn/ooc.sh full_094 full    10.578 PIPES=1
syn/check_log.sh build/syn/skel_113/vivado.log
```
Gate, written into `doc/BUDGET.md` section 4 with the four numbers:

| Result | Clock |
|---|---|
| `skel_113` >= +1.0 ns and `full_113` >= +0.5 ns | 113.44 MHz |
| else `skel_094` >= +1.0 ns and `full_094` >= +0.5 ns | 94.53 MHz: T046 leaves `plan/blocked/` |
| else | stop condition 1 of `doc/FEASIBILITY.md` |

Also in Result: LUTs of the skeleton per module (`util.rpt` hierarchy) against `doc/BUDGET.md` section 2, and the ten worst paths by stage.

## If the gate fails

Between +0.3 and +1.0 ns at 8.815: spend one more session on the three worst paths only (each must end up starting and ending in a register of the same module), then re-run the gate once. Do not tune with placement constraints: the image will not keep them. After the second miss the 94.53 MHz row applies; tell the main session, it is decision D1.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
