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
