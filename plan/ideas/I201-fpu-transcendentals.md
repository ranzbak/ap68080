# I201 FSIN, FCOS, FETOX... inside the core

## Goal

Execute the transcendental FPU instructions without the trap to 68040.library, as the 68080 does.

## Needs

see Result

## Reads

- `doc/ISA.md` C3
- `doc/FEASIBILITY.md` N6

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

**What it is:** the 68080 runs these in built-in microcode (documented, lower precision, destroys E23). **Why not now (68040):** a 68040 traps them, with defined frames, and the corpus pins that. **What it would take:** a parameter `FTRANS_HW`, about 3,000 to 5,000 LUTs for CORDIC or table methods at 80 bits (E, no measurement), plus proofs of precision. **Value:** programs call the library today; the trap costs about 100 times a native instruction.

**2026-12-24:** the FPU now has 53 mantissa bits (D6), so 53-bit methods suffice. If T027 shows that 68040.library is too inaccurate on it, this becomes a planned task.

**2026-12-25 (Paul asks for the LUTs):** T027 measured it: the library is too inaccurate on 53 bits, and T071 (FixFPSP) repairs that in memory without RTL. What is left for this idea is speed (FSIN 2,489 clocks through the trap) and programs without a library. Two ways:
- a unit of its own (CORDIC or tables): the 3,000 to 5,000 above, which were for 80 bits; 53 bits need less (E, no number);
- a microprogram that uses the FPU's own adder and multiplier: a sequencer, a few working registers and the way into the FPU, about 500 to 1,000 LUTs and 1 or 2 block RAMs for program and constants; about 150 to 300 clocks for FSIN (E, all of it: no design, no fit). The methods and constants of T071 can be used, so the accuracy is known to be reachable.
Packed decimal stays with the library in both. Look at it after T062 (two pipes), when the space that is left is known. First step then: the micro-operations of FSIN counted in the model, and a trial fit of the sequencer.

**2026-12-25:** Paul decided for the microprogram with block RAM: task T072. FSIN, FCOS, FSINCOS and FTAN are built there; its Result has the proposal for the exponentials and logarithms.
