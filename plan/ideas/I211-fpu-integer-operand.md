# I211 FADD.L, FMUL.W... with an integer operand from memory or Dn, without the state machine

## Goal

Arithmetic with an integer source (`FADD.L <ea>,FPn`; also .W, .B and Dn) in about 7 clocks instead of 19. FMOVE.L
to a register and arithmetic with a single or double operand already take one.

## Needs

T026

## Reads

- `doc/ARCHITECTURE.md` section 9
- `rtl/ap68080_fpu.sv`: `q_static`, `rld_a`, states S_CLS and S_X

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

The 19 clocks: the state machine first sends the integer through the pipeline to normalise it (7), then classifies
the operands and runs the operation like any unusual one (12). An integer cannot skip the first pass: added
unnormalised it would lose rounding bits of the other operand. The classifying is not needed, because an integer is
always an ordinary operand.

- **Small form.** Issue the normalising pass when FPn is ready and ordinary and no exception is enabled, exactly as
  a pipeline instruction; hold the issue; when the value is in P6, load it back into P1 (`rld_a` does that today) with the
  real operation, as a pipeline instruction. One new state beside S_IDLE and a term in `q_static`; no new data path.
  About 7 clocks from start to start, 50 to 100 LUTs (E). Risk: one more input to `pipe_issue`, `pdone` and the
  loading of P1, which are near the critical paths.
- **Full rate.** Normalise in a clock of its own in front of D (sign, leading zeros, shift: 250 LUTs, E). One a clock, but
  either every memory operand gets one clock more, or integer ones do and the issue must keep the order.

Bench: `tb_fpu53` compares these forms already; its table of clocks has a row for FADD.L. Fit: `syn/gate_t026.sh`.
Do the small form, when FADD.L, FMUL.L and the like have been counted in real programs (Whetstone, Ink, AIBB): the
gain is not measured.
