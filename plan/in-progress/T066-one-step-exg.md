# T066 Instructions the 68080 does in one step

## Goal

EXG in one micro-operation instead of three, and a list of every other instruction that takes more steps here than on the 68080, each with its decision.

## Needs

T042

## Reads

- `tools/ucode.py` (`EXG_DD`, `EXG_AA`, `EXG_DA`); `doc/ARCHITECTURE.md` sections 3 and 4
- ApolloKnowledgeBase `core/cpu-68080/prm/instruction-timing.md`, `decoder/`
- `study/README.md` E15: 40 EXG in a pass of SysInfo's loop

- `plan/done/T068-fpu-moves.md`, "Row 1090": the change in `rtl/ap68080_fetch.sv` that FADD.X #imm waits for (its own commit)

## Files to create or change

- `tools/ucode.py`, `rtl/ap68080_exec.sv`, `rtl/ap68080_issue.sv` (the second result can use the write port of the address update)

## Tests to write first

- EXG of every register pair, the same register twice, A7 with both stack pointers, each result used by the next instruction as data and as address; a bus error and an interrupt on both sides

## Acceptance

```
tb/run_tests.sh ; tb/run_rand.sh 1 200
tb/tools/sysinfo.py run <hex> <sim>         # at most 940 clocks a pass with one pipe (1,011 before)
```
`t_fpmove_clk` passes and leaves `tb/sets/int_wait.txt` (row 1090).
VM gate (27 December 2026, main after T068: 28,789 LUTs / +0.288 ns with two pipes, 24,407 / +0.554 with one; the image has 93 % of its slices in use and +0.013 ns): slack of the core alone not below +0.2 ns with
either pipe count, at most 150 LUTs more. (The 1,011 clocks are from before T061; measure both pipe counts first and write them here.)

## If the gate fails

EXG in two steps.

## Plan

### What the clocks are before the change

Main fd54f6b in a simulator, 27 December 2026, before any change of this task (the same programs as in T068):

| | one pipe | two pipes (`PIPES=2 FUSE=1`) |
|---|---|---|
| SysInfo SPEED, clocks a pass | 959.4 | 619.3 |
| SysInfo MFLOPS, clocks a pass | 82.5 | 81.5 |
| Whetstone, clocks a pass | 381,760 | 374,146 |
| FMath / FMatrix | 990.0 / 428,060 | 989.0 / 395,688 |
| CplxTest / Savage / TranTest | 11,203 / 1,418.6 / 9,702 | 10,081 / 1,409.6 / 9,615 |
| xSysInfo's Dhrystone | 616.3 | 540.4 |

### A. EXG

The uop: `MOV.L a=Rx, b=Ry -> d=Ry` with condition 12, last of its instruction. The ALU gives Rx's value to Ry as for any MOVE. The other operand (Ry) leaves EX on the way of an address-register update
(`ex_upd_*`, then commit's `upd_*`, then port 0 of the register file) to register `a_reg` (Rx). Decode names it `uop_t.swp`.

The same with one and with two pipes. Not taken: the second result out of AG (Ry would be read as an address: four clocks of wait in a chain of EXG); two MOVEs in the two slots (needs an exception in
commit's cut, and there is no second slot with one pipe). It goes alone: the pairing table leaves out a MOV with a condition, so issue has no new logic. Pairing would gain nothing in SysInfo's loop
(`exg d0,d1` stands before `clr.l d1 ; neg.l d0`) and would need a third write port or a rule in commit.

Hidden reads: who tracks what a uop writes, and what each does about the second register:

| Place | What it does now |
|---|---|
| issue, pairing table (`gen/ap68080_pair.svh`) | EXG is not in it, so no uop shares its group; no dependency check inside a group |
| decode (`iuop`) | the flag from the uop's condition 12; no other MOV of the ROM has one but MOVE16's (13, 14), and EXG has no operand in memory, so no pointer load either |
| agen `slot1()`, group rules (assertions) | slot 1 has no flag; the assertion forbids EXG in a pair |
| agen RR, registers still to be written by EX (`pv`, `pr`) | the second register takes entry 1 (with one pipe too: entry 1 is new there); an address waits for either |
| ... the clock in which the result is taken from `wb_res` | entry 1 of an EXG is not in `wb_res[1]`: the address waits one clock more (`sw[4]`) and takes it through the write bypass |
| ... `spec` (the front file is newer than the register file), the ADDQ banks | cleared for both registers |
| ... bus and port conflicts (`l_hold`) | a late result may not use the port of the update in that clock: EXG counts as an update there |
| ... late results still to come (`bx`, `ba`) | EXG reads both registers that it writes, so the read's wait is enough |
| exec DC3, operands of the next groups | the source "update of the group in EX" (`ue`) has the second register and the value b |
| commit: `upd_v`, `t_we` (shared port), `un_*` (update without a commit) | as an update; the uop is the last of its instruction |
| kill, exceptions, trace | one commit a group with both writes: `ue.v` needs `v3[0]`, and commit writes the update only with its uop |
| store forwarding in the D-cache | takes `wb_res` of the store's own operand, which EX already has; nothing to do |
| units (FPU, AMMX, multiplier) | read their operands in EX; nothing to do |
| lock step (`tb/sim/lockstep.cpp`, commit port) | `upd_we/upd_reg/upd_val` is already compared; the reference model runs the instruction, not the uop |
| benches: `tb_useq` (its own interpreter of the ROM), `backend_model.py` | both know the second result |

Tests: the back end alone (`tb_backend`: directed distances with clocks, random EXG), the ROM (`tb_useq`), `t_exg` (all 192 operation words in a generated sequence, checked by a table of the registers before each
instruction; plain, traced, interrupted at every clock, with bus errors before and behind; USP, ISP, MSP), clocks in `t_overlap`, lock step. A fault planted for each row of the table above.

### B. The list

From the ROM (uops) and `tb/asm/bench_insn.s` (clocks on both pipe counts) against Apollo's table of times.

### C. Row 1090

T068's change of `fetch.sv`, read again after T077, with `t_fpmove_clk`.

## Progress

- 27 December 2026: plan and the clocks before the change. The table of hidden reads was made before the RTL.
- First version of the RTL: `tb_backend` seed 0 (its new cases have the clocks of the plan) and 19 random seeds passed at once with both pipe counts.
- `tb_backend +events=-1` failed from seed 4 on, on main too, since f9d15c8 (T074): an interrupt that is still waiting at the end cuts the CPUSHA that the *bench* gives before it compares memory. Bench only, own commit. The
  leg had not run since T069.
- `t_exg` first stood still with MSP: RTE of the two frames of an interrupt takes about 40 clocks, so the next interrupt always came before the first instruction. The distance goes to 71 now.
- Faults planted one at a time, each in a copy; B `tb_backend` seeds 0 to 11, E the same with every event, X `t_exg`, O `t_overlap`:

  | Fault | pipes | found by |
  |---|---|---|
  | `spec` stays set for the second register | 1, 2 | B X (E with one pipe) |
  | the second register not in `pv` | 1, 2 | B E X O |
  | no extra clock for the second register as an address | 1, 2 | B E X O |
  | `pr` has the wrong register | 2 | B E X O |
  | the port of the update not claimed against late results | 1, 2 | B E X (the check in `ap68080_backend.sv`) |
  | a killed EXG writes its second register | 2 | B E X |
  | the second value is an update's; is a's | 2 | B E X |
  | the second register is an update's; is b's | 2 | B E X |
  | no second write | 2 | B E X |
  | DC3 does not see the second result | 2 | B E X |
  | EXG An,Am in the ROM with its operands in the wrong order | 2 | X O |

## Result

(test command, result, commit hash)
