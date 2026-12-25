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

1. **Late results.** A shift, BCD, PACK, multiply or AMMX uop without a store passes EX in one clock and commits in WB like a MOVE that writes
   nothing. Its unit starts in EX as today (`go`: no kill can come any more) and its result reaches the register file n clocks after EX (shift 2, ROXx 3,
   AMMX 4, multiply 4 instead of 6), through the write port of the address updates. One result bus: RR keeps a row of bits, one per coming clock, so that two
   results, or a result and an update, never meet. ROXx holds the next uop one clock, the others take one a clock.
2. **Who waits** is decided in RR only, from registers: a busy bit per register that can be written late (D0-D7 and the temporaries of PACK), one set
   for EX operands and destination, one for addresses; a count of clocks for XNZVC; a compare with the last AMMX uops for the E registers. A result can be
   forwarded to EX (`S_R1`) and AG (`F_WB1`) one clock before it is in the register file: inputs that one pipe has free; two pipes wait one clock more.
3. **Flags.** CCR keeps per flag the number of the late uop that owes it. A younger flag writer takes the flag over, and the late one is dropped. The
   committed copy has the same, so a kill restores both.
4. The rest stays in EX as today and waits until no late result is under way: divide, bit fields, compares, FPU, control registers, unit uops that store.
   AMMX stores of a plain register (STOREx) become ordinary stores: DC2 reads the AMMX file.
5. MULx.L with 64 bits: MUL and its two MDRES go down the multiplier one behind the other. The multiplier takes signed 33-bit operands: no negation before
   and behind it, two clocks less.
6. Commit port: `ap68080_cmtq.sv` (simulation only) between WB and the port keeps the uops in program order until the late register and flags are there.
7. FPU: stays blocking. Its registers, condition codes and FPIAR can only be checked once T018 has them on the commit port.
Order: tests (backend model, `t_overlap`, generator), AMMX, multiply, shift, model row, gate.

## Progress

(dated lines, only added to)

- 2026-12-25: **the rule for exceptions, for T017.** A uop with a late result commits in WB like any other; from then on it is only a register write under way.
  1. It never traps after EX, so nothing that has committed is ever taken back. Uops that can trap (divide, CHK2, FPU) stay in EX until they are done.
  2. A `kill` stops what has not committed, in AG to EX. What has started in a unit (EX at least one clock before the kill, no `ex_slow`) finishes and writes
     its register and the flags it still owes: into the register file and into `ccr_arch`.
  3. An interrupt, a trace or an exception is taken at the same boundary as before; nothing has to be drained before the `kill`.
  4. Behind the `kill` the state machine must wait until `u_late` is 0 (a unit still has a result to write; at most 5 clocks) before it (a) reads `ccr_arch` for
     the stacked SR, (b) writes T8 to T12: the late result uses the same register file port as the address updates. In T017's `ap68080_commit.sv` that is one
     condition in `S_NEXT`; the routine's own uops need nothing, RR makes them wait.
  5. A blocking unit starts only when no late result can come in its clocks, so STOP, RESET, RTE, MOVE to SR see registers and flags complete.

- 2026-12-25: the FPU is not part of this task any more (main session); it stays blocking. What its overlap needs is in the notes of `T018-fpu-attach.md`.
- 2026-12-25: a store of an AMMX register (STH, STL) is an ordinary store now: DC2 reads the AMMX file. The model gave 0.4 on mpega for it (stores that hold EX: 2.62, not: 3.04).
- 2026-12-25: t017 and then main merged; `S_NEXT` waits for `u_late` and adds `x_add` once, when it leaves.

## Result

(2026-12-25, in simulation; the clock is not measured: `syn/gate_t028.sh`)

| Command | Result |
|---|---|
| `tb/run_unit.sh backend +seeds=200` (in pieces of 6 seeds, 204 of them) | PASS; `PIPES=2`, 60 seeds: PASS |
| `tb/run_unit.sh` `ammx`, `slow`, `alu`, `useq` (`X080` 1, 0); `tb/build_decode.sh`; `tb/lint.sh` | PASS; DECODE PASS; LINT PASS |
| `tb/run_tests.sh t_overlap t_skel t_late` | ALL PASSED, 4 port modes |
| `tb/run_lock.sh t_overlap`, `+wait=0` and `+wait=rand` | LOCK PASS, 96,595 instructions |
| `tb/run_lock.sh t_late +irq=rand +seeds=50`; 20 seeds with `+wait=rand +slowack=60` | LOCK PASS, 1,598,017 and 1,043,458 instructions |
| `tb/run_lock.sh t_irq_fuzz +irq=rand +seeds=50` | LOCK PASS, 946,356 instructions |
| `tb/run_lock.sh`, all 53 programs of `sup` and `int_all`, `+wait=0` and `+wait=rand` | 106 of 106 LOCK PASS (`t_exceptions` with `+cap=3`). `t_muldiv_div +wait=0` failed in the big run and passed twice alone: the two runs of a program assembled it at the same time |
| `tb/run_tests.sh` for both sets | ALL PASSED, 4 port modes |
| `UNITS=1 tb/run_dualrand.sh 1 300`: random programs, a third of the instructions for units, in lock step | ALL IN STEP, 17,887,436 instructions |
| `tb/run_dualrand.sh` (`PIPES=2` against 1) | DUALRAND FAILURES: no units with two pipes (T060); the same on main |
| Corpus, `X080=0`, `--sample 300:24`: shifts, BCD, PACK, multiply, DIVU, ADDX, SUBX, NEGX, Scc, TRAPV, CHK, SR and CCR, all groups | 426 slices: 417 PASS, 9 XFAIL as listed, 0 other |

**What works beside the pipeline:** shift, rotate, BCD, PACK, UNPK (one a clock; ROXL, ROXR every second), MULU, MULS with 16, 32 and 64 bits, all AMMX uops but those that store something else than a plain
register. **What still holds it:** FPU (T018), divide, bit fields, CAS, CAS2, CHK2, control registers, PACK and masked AMMX stores. One pipe only.

**Clocks measured** (`t_overlap`, a round with its DBRA): 4 shifts in a chain 8, without dependence 5; 4 MULS.W in a chain 16, 4 independent multiplies 5; 4 MULU.L with 64 bits in a chain 24; shift and Scc on its flags, four times, 17;
shift and a load it indexes, four times, 29; FADD and three ADD.L 13 (the FPU holds the CPU: 10); 4 PADDW in a chain 8, independent 5; two filter steps (load, PMULL twice, PADDW twice) 27; PADDW to Dn and its reader, four times, 21.

**Model** (`skeleton.py`, today's core = 1), with these clocks:

| | Dhrystone | mpega | Ink C | Ink AMMX | Whetstone |
|---|---:|---:|---:|---:|---:|
| Built before | 1.79 | 1.64 | 1.81 | 1.69 | 1.45 |
| Row "overlapped" (plan, FPU as planned) | 1.80 | 3.13 | 2.03 | 1.94 | 2.00 |
| T028, FPU as planned | 1.84 | 3.07 | 2.45 | 2.03 | 2.02 |
| T028 as it is | 1.84 | 3.07 | 2.42 | 1.94 | 1.48 |

Within 5 % of the plan with the FPU as planned, but Ink C, which is 21 % faster: the multiplier takes 4 clocks, not 6. As it is, Whetstone is not: the FPU.

**Planted faults** (each in a copy; `backend +seeds=40`): 33 of 34 found. Removed: the wait for operand a, operand b, the destination, an address register, AMMX operand a, AMMX operand b, an AMMX store (also only its last clock), N Z V C, X, the result bus (update,
shift, ROX), a unit that holds EX, the clock behind ROX; one clock less for operands, for addresses; no forwarding into EX, into AG, inside AMMX (three places); flags without the tag (speculative, committed), a younger writer that does not take the flag over, owners not restored by a
kill, committed owners, a late flag in the clock of the reload, a killed uop starts its unit, X for the shift behind, X of ROXx in T+2, result select, late flags not in `ccr_arch`. Not found: a late uop also offered as a WB result; RR lets no reader come early enough to
use it, so nothing changes. In `t_late +irq=rand +wait=rand`: exceptions do not wait for late results, wait one clock short, late flags of what has committed, a killed uop starts, operand wait, uops that only write flags: 6 of 6.

**Defects found:**
- In this task's own first version, by the new random test, not by the 31 programs in lock step: ROXL and ROXR read X in T+2 again, when a uop behind them may own the flag.
- A DBRA waited for the flags of the shift in front of it. It does not read them (`frd`).

**Paths made longer:** the waits of RR (busy bits, AMMX registers, flags, result bus) to `rr_go`: 6 LUT levels instead of 4 (yosys, a model of the cone); `u_res` to EX operand a and to the AG base and index (inputs that were there, copies of slot 0's result);
DC3's operand select (one more compare); the CCR's input and `ccr_arch`'s (late flags); the data input of write port 0; the select of `u_res`; I2 to the window (`late`, `frd`, AMMX registers); inside AMMX the results of T+3 and T+4 to the operand registers;
`ua`, `ub` through a 33rd bit straight into the multiplier (4 DSP, two product registers). If the multiplier is too slow: `N_MUL` = 5 and a register in front.

**Not covered:** two pipes (`FW` = 1 is written, units exist with one only); AMMX on the 68080's registers beyond what the programs use; `t_ammx`, `t_ammxi` (masked stores), `t_ammx2` (test 422) fail at the same commit as before this task: T032.

### Gate on the VM (main session, 2026-12-25)

`syn/gate_t028.sh`: skel_137 WNS +0.131 at 7.315 ns, full_128 +0.331 at 7.815 ns with 13 filler blocks: **+1.33 ns at 8.815 ns in a full device** (T017 +1.21).
Core 20,984 LUTs (T017 20,241), 45 BRAM, 21 DSP. The script ended with FAIL for the log check only: unconnected port bits and removed registers of T028, each looked at and waived by name in
`syn/log_waivers.txt`; the check on the same log passes with them. Two copies of the AMMX register file (`ammx/rfa`, `rfb`) became block RAM (2 RAMB36) because the read is registered now:
to look at in T032 if block RAM gets short.
