# T072 FSIN, FCOS, FSINCOS and FTAN in the core: a microprogram and tables in block RAM

## Goal

These instructions run in the core, on the FPU's own adder and multiplier, with a program and a table in block RAM: right to about a unit of a double, without 68040.library and without a trap. Decision by Paul, 2026-12-25: "blockram + luts for sine and cosine, not 68040 patching please".

## Needs

T026, T027 (causes, bench), T071 (methods for 53 bits), T035 (merge it in when it is in main)

## Reads

- `plan/done/T027*`, `plan/done/T071*`, `plan/ideas/I201*`, `doc/ISA.md` C1, C3, section 5, `doc/ARCHITECTURE.md` (microcode, section 9), `doc/BUDGET.md`, `doc/TRAPS.md`

## Files to create or change

- `rtl/`: the FPU and its interface or the existing microcode sequencer (decide with numbers), a ROM file made by a script in `tools/`
- the reference model, so that lock step and the random programs stay exact
- `sw/fpacc`: a run without the library
- parameter `FTRANS_HW`: 0 = trap as a 68040 (vector 11, today's behaviour, bit for bit), 1 = in the core; the default is 1 in the image once the gate passes

## Tests to write first

- a directed test (values, quadrants, zero signs, denormals, infinity, NaN, FPSR bytes, FPCR rounding and precision, every addressing mode's operand path, interrupt and trace during the calculation)
- `sw/fpacc` for these functions with `FTRANS_HW=1`: fails before

## Acceptance

- FSIN, FCOS, both results of FSINCOS: at most 1.5 units of a double against the true value for |x| < 2^20 where the result is not next to zero; next to multiples of pi/2 no worse than a real 68040 (T027's figures at 64 bits). FTAN at most 3. Larger arguments: a result between -1 and 1, no hang, no worse than a 68040.
- `FTRANS_HW=0`: whole test set and lock step as before. `FTRANS_HW=1`: the same, less the tests that expect the trap (listed).
- An interrupt waits no longer than the longest instruction today, or the calculation is dropped and starts again.
- Cost out of context: at most 1,000 LUTs and 4 block RAMs more; at most 9 LUT levels on every new path.
- Clocks of one FSIN, FCOS, FSINCOS, FTAN measured, against 2,489 through the library.

## If the gate fails

Over the LUTs or the clock: the numbers go to Paul, `FTRANS_HW=0` ships.

## Second step, only when the first one is done

What T027 found wrong beside the trigonometry is wrong again without T071: FTENTOX from x = 256, FLOGN, FLOG10, FLOG2 a little below 1 (9 to 18 units), packed output (last digit). If program and tables fit into the same block RAMs, say what the exponentials and logarithms cost, in LUTs, block RAM and clocks; for packed output say what is possible. A proposal, nothing built.

## Plan

## Progress

## Result
