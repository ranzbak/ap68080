# T060b The back half of the second pipe

## Goal

RR to WB with `PIPES=2`: the units, late results, faults and boundaries between the two slots. Part of T060; the front half (decode, issue, top) is
branch t060, the fetch unit t062f.

## Needs

T061

## Reads

- `plan/planned/T060-second-pipe.md` (notes of the other tasks), `doc/ARCHITECTURE.md` sections 3, 4, 8, `doc/TRAPS.md` B

## Files to create or change

- `rtl/ap68080_backend.sv`, `ap68080_agen.sv`, `ap68080_exec.sv`, `ap68080_commit.sv`, `ap68080_cmtq.sv` (simulation), `tb/unit/tb_backend.sv`, `tb/unit/backend_model.py`

## Tests to write first

- `tb_backend PIPES=2`: the units in the random programs and the directed list of late results; pairs with every event between or behind them: store into
  code, forbidden access, trace, interrupt. The same programs with `PIPES=1`.

## Acceptance

```
tb/run_unit.sh backend PIPES=2 +seeds=200
tb/run_unit.sh backend PIPES=1 +seeds=200           # clocks as before
tb/run_tests.sh                                     # PIPES=1: clocks as before
```

## If the gate fails

Say what is missing; a correct subset goes to branch t060.

## Plan

**What the back end asks of issue (`in_v`, `in_uop`); checked in simulation by `ap68080_agen.sv`.** A group of two has:
- in both slots the one and only uop of an instruction (`first`, `last`), `exc` = 0, `un` = U_NONE, `n` = 0, not `late`, not `wst`, no CHK, no TRAPcc;
- at most one uop with an address (`ag`, `upd_v`, `mem`): either slot;
- at most one branch (`br`, `bs.v`): either slot; in slot 0 only one that is predicted not taken;
- no register or flag from slot 0 to slot 1 (no source, no address, not the same destination); slot 1 updates no register that slot 0 uses in its address.

Not asked: trace bits, interrupts and stores in the last slot. The back end cuts such a pair itself.

1. **Units** on slot 0, one set. Forwarding input `S_R1` belongs to slot 1. A unit that holds EX delivers through the operand register: its uop ends one clock
   later with two pipes (`u_fin` and what comes with it go through one register in `ap68080_backend.sv`). No new input at EX; one input more in front of
   the operand register of slot 0. Late results use the register file's write bypass (`FW` = 1): a reader one clock later, an address one clock later.
2. **Cut.** When something has to happen between the two uops, slot 0 commits, slot 1 has no effect and its instruction is fetched again; it is then in slot 0,
   where every rule of one pipe holds. Causes: a wrong prediction in slot 0 (exists: the target instead); a fault of slot 1's access; trace; a store into
   code in slot 0. All but the first go through the state machine (`att`), which resumes at slot 1's PC, unless trace, interrupt or a store's error is due.
   A fault or an exception of slot 0 reports slot 0's PC: the window's side table gets that too.
3. Flags of a cut: EX leaves slot 1's flags out. Behind a wrong prediction slot 0 has written none, and the owed flags stay as they were before the group.
4. DBcc's override: already on the result (`3425ddb`, T012). Nothing to do.

## Progress

(dated lines, only added to)

- 2026-12-26: first usable state. Units, late results and pairs with `PIPES=2`; cuts; branches of slot 1 reach the fetch unit (`cp_bs` was slot 0's only, so the predictor
  would never have learnt them). `tb_backend` drives stores into code, forbidden accesses, interrupts, traces and odd jumps between and behind the uops of a pair:
  160 seeds with two pipes, 48 with one (`+flat`, the same programs), PASS. `PIPES=1`: 28 programs with `+wait=0` take the same clocks as before.
- 2026-12-26: found by that bench: the target of an odd jump alone in its group was taken from slot 1 (the stacked address was 0); ORs of `taken` for a uop that is no branch.
  DBcc's override has been on the ALU's result since `3425ddb` (T012).

## Result
