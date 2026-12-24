# T012 Skeleton core and the clock decision

## Goal

**The biggest risk of the project.** Join fetch, the real decoder ROM, one-pipe issue, the back end and all reused units into a core of the final size that executes a small program, and measure whether it meets 8.815 ns alone and in a full device. The result fixes the clock.

## Needs

T010, T011, T026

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
- `rtl/ap68080.sv`: the top. `ap68040_muldiv`, `ap68040_alu_slow`, the FPU of T026 with `ap68040_fpif`, and `ap68040_ammx` are instantiated behind operand and result registers with start/done (`doc/INTERFACES.md` section 4) so that they are in the netlist with real fan-in and fan-out
- `syn/ap68080.xdc`: only if T026 ended in the fallback `FPU_DIV=2`: its two-clock constraint (`doc/ARCHITECTURE.md` section 9)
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

1. `t_skel.s`, its checksum from the AP68040 (`tb/ref040`).
2. D2 in four clocks (`ap68080_decode.sv`, from the AP68040's decoder), D3 in two (`ap68080_issue.sv`, the whole microcode word), so
   that the three block RAMs of the decoder are in the netlist with their real fan-out.
3. All units behind registers in `ap68080_units.sv`; their uops wait in EX, RR lets nothing follow them.
4. The top `ap68080.sv`; `syn/full.sv` with filler blocks on a second clock; `syn/gate_t012.sh`.

## Progress

- 2026-12-24: the DBcc override acts on the ALU's result (`ap68080_exec.sv`; the change T011 proposed for T060). Back-end bench passes.
- 2026-12-24: `t_skel` runs on the core in all four modes of `tb/run_tests.sh`; its checksum D3D9CE81 is the AP68040's.
- 2026-12-24: planted faults, each in a copy of the tree (`build/mut`): `t_skel` fails with every one of them, under `+wait=0` and
  `+wait=rand`: bit 4 of the ALU result inverted; RR does not wait for a unit; the pending-register entry of a unit's uop moves on
  while it waits; the same entry lost at the end of a divide; carry of a shift not taken over; bit 0 of the AMMX result, bit 0 of
  the FPU result inverted; MOVEM (An)+ updates A7 by one register too little.
- 2026-12-24: beyond the acceptance, under `+wait=0`: `t_btb`, `t_fpmove`, `t_s1fwd`, `t_snstress`, `t_sbcnt`, `smoke`, `bench_fpu` pass. The
  other programs of `tb/asm` that were tried stop at something listed under Result as missing. They found two faults, now
  corrected: a word immediate for CMPA.W was not sign-extended, and CPUSHA did not reach the instruction cache.
- 2026-12-24: a steady stream of chipset writes (`+snoop=40`) hung the first version for ever: a second write during an invalidation
  emptied the whole cache, which took longer than the time to the next write. Now a queue of 16 lines.

## Result

Simulation: `tb/run_tests.sh t_skel` ALL PASSED, `tb/lint.sh` LINT PASS. The fits are still to be run (`syn/gate_t012.sh`).

**In the skeleton**: the complete fetch unit; the decoder with both ROMs and all addressing modes; the microcode ROM with its sequencer,
MOVEM and memory-indirect addresses; the window; data cache 64 KB, store buffer, bus unit; ALU; shifts and BCD, multiply and divide,
the 53-bit FPU with `ap68040_fpif`, AMMX with the instructions the AP68040 has; SR, CCR, CACR, VBR; CINV and CPUSH for the instruction
cache; the queue for chipset writes. Regions as in the superproject's bridge.

**Not in it** (the core stops with `debug_halted`, or does nothing), estimates from `doc/BUDGET.md` and the AP68040's modules; in the full
device filler blocks stand in for them:

| Missing | LUTs (E) | Task |
|---|---:|---|
| Exceptions, interrupts, trace, frames, STOP, RESET, bus errors, SFC, DFC, TTRs | 2,900 | T017 |
| Cache modes, copyback, CACR.DE = 0 over a filled cache, CINV of the data cache, locked accesses | 2,400 | T020 |
| 64-bit accesses, bank prefix, B and E registers in integer forms | 500 | T030, T032 |
| The rest of the AMMX list, MACL | 500 | T032 |
| Bit fields, CAS, CAS2, CHK2, CMP2, dynamic FMOVEM lists, overlapped FPU and AMMX issue | 700 | T015, T016 |
| Compare of stores with the instruction cache | 100 | T021 |

The filler runs on the slow clock, the missing parts will run on the fast one: the full-device fits show what the crowding costs, not what these
parts' own paths will need.
