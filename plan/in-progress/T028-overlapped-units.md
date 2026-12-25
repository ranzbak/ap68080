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

## Result

(test command, result, commit hash)
