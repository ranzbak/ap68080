# T071 FixFPSP: the FPSP's constants for a 53-bit FPU, changed in memory

## Goal

A small Amiga program, run once after SetPatch, that makes FSIN, FCOS, FTAN, FSINCOS, FTENTOX and packed output of 68040.library right on this core. No RTL, no change to the library's file.

## Needs

T027 (measurements, causes, `patch()` in `tools/fpacc_ref.py`)

## Reads

- `plan/done/T027`, `doc/ISA.md` 4.3
- superproject `amiga_sw/Set68080` (style of such a tool, README)

## Files to create or change

- `sw/fixfpsp/`: the program, its Makefile, a README with copy-and-paste build steps
- `tools/fpacc_ref.py`, `sw/fpacc/`: run the tool's own code on the library in the model

## Tests to write first

- `sw/fpacc/run.sh` at 53 bits after the tool ran: fails before, passes after
- the tool changes nothing and says so: on an FPU with 64 mantissa bits, with a library it does not know, without a library, and when run a second time

## Acceptance

Every group of T027 at most 8 units at 53 bits with 46.3 (packed output with 17 digits: as T027 found it, stated in the README). The logarithms too if a few instructions do it; if not, listed with their error.
37.30 and 40.2 (both on this PC): works, or refuses cleanly. Every place is checked against its old content before the first byte is written: all or nothing.
On the board, by Paul: FSIN(100) before and after.

## If the gate fails

Report which constant cannot be found safely. Then I201 (functions in the core) or an FPSP of our own goes to Paul.

## Plan

1. `sw/fpacc/fpacc.s` runs an Amiga program (hunk file, stubs of exec and dos, user mode) between the library's start-up and the calls; `tools/fpacc_ref.py` loses its Python copy of the repair.
2. FixFPSP: find the FPSP from the handler of vector 55 (through VBR), search 48 KB on both sides inside its memory region for known content, compare every place and the checksum of both tables, then change.
3. New values from the old ones by calculation in the tool, no table in the source.
4. Logarithms: one routine in allocated memory, if one place in the code is enough.
5. All cases of refusal, the other two versions, planted faults, then a small run on the RTL.

## Progress

- 2026-12-25: tool written; 46.3 repaired in the model, logarithms too (one `jsr` in the code all four share, 37 table lines).
- 2026-12-25: 40.2 and 37.30: the stub of exec needed two corrections (AttnFlags without the 68881/68882 bits, which 40.2 takes for "FPSP already there"; lib_Version, and vectors through VBR, for 37.30). Then both start, and the tool repairs both.
- 2026-12-25: a planted fault (quotients 3 or 4 bits longer) was **not** found: `report()` had no limit for the group "huge". Now it has the same limit as the others, and the fault is found.
- 2026-12-25: once on the RTL, main merged.

## Result

**Works in the model on all three versions and on the RTL with 46.3. The board test is open.** Use, build, undo, return codes, accuracy: `sw/fixfpsp/README.md`.

| Command | Result |
|---|---|
| `sw/fpacc/run.sh 1000` with 46.3 | FPACC RUN PASS: the 9 cases of the tool; 64 bits PASS; 53 bits FAIL (25 of 161 groups, as it must); 53 bits after FixFPSP PASS |
| the same with 40.2 and with 37.30 (`LIB68040=`) | FPACC RUN PASS twice (`plant` is for 46.3 only and says SKIPPED) |
| `tools/fpacc_ref.py run --bits 53 --fix --n 10000 --seed 11` | PASS, 1,190,312 calls, 0 of 161 groups above 8 units, 0 wrong results |
| `tools/fpacc_ref.py run --bits 53 --fix --n 8 --seed 21 --sim <simulator>` | PASS, 1,264 calls; results, FPSR and traps the same as the model's bit for bit |
| `LIB68040=/nix sw/fpacc/run.sh` | SKIPPED, exit code 77 |

Largest errors after the repair (units of a double): FSIN, FCOS, FSINCOS 1.5, FTAN 2.7 (against the FPSP's own pi/2, as on a 68040); FTENTOX 1.0; FLOGN 1.9, FLOGNP1 2.6, FLOG10 3.2, FLOG2 2.8 (before: up to 18);
packed output with 6 digits or 2 places all right, 15 digits right in 95 to 97 %, else the neighbour; 17 digits up to 3.5 units, or 35 in the 17th digit. T027's trial had 41 units: rounding the quotient up is better than a larger constant.

Planted faults in copies of the tool, `run --bits 53 --fix`: 2^53 for 2^52, quotients 3 and 4 bits longer, the rest of pi/2 not added, the rest of log10(2)/64 not added, K not made larger, the quotient of packed output still cut: all found.
Not found, and right so: quotients 2 bits longer (22 bits times the 31 bits of pi/2 still fit in 53) and the logarithms' table changed from the next line on (the line next to sqrt 2 may belong to either half).

Limits:
- FLOG10 of 9 of the powers 10^1 to 10^22 is one or two units below the integer (10 before the repair, 0 with 64 bits).
- A task that is inside the FPSP when the tool changes it can get one wrong result: run it at boot.
- The tool prints FSIN(100); it does not test the other functions on the Amiga.

Not checked: the tool on an Amiga (real exec, dos, SetPatch, mmu.library with the MMU on); a debugger or monitor that puts its own handler on vector 55 (the tool then refuses); the cosine of FSINCOS; FPCR other than round to nearest; the RTL with 40.2 and 37.30.

**2026-12-25, Paul's decision:** the library is not patched; sine and cosine go into the core with block RAM (T072). FixFPSP is finished but not used and not handed to anybody. Its methods, constants and the bench `sw/fpacc` are the base of T072. The board test is dropped.
