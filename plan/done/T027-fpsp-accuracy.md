# T027 FSIN, FETOX and the others through 68040.library on a 64-bit FPU

## Goal

Know early how accurate the functions are that a 68040 leaves to software. The FPSP inside 68040.library was written for a 64-bit mantissa: its argument reduction and tables use extended constants. On the 68080 this never shows, because its core executes these functions itself.

## Needs

T013

## Reads

- `doc/ARCHITECTURE.md` section 9
- `doc/ISA.md` C1, C3
- MC68040 user's manual, section 9 (unimplemented instructions, FSAVE frames)

## Files to create or change

- `sw/fpacc/`: a test program that runs every unimplemented function over its argument range and writes the results
- `tools/fpacc_ref.py`: the exact values and the comparison (error in units of a double's last bit)

## Tests to write first

- With the model at 64 mantissa bits the errors must be those of a real 68040 (under 1 unit). This proves the method before the 53-bit run counts.

## Acceptance

A table in Result: per function the largest and the typical error, at 64 and at 53 bits, for small, medium and large arguments; packed decimal input and output too (Amiga programs print numbers with it).
Pass: no function worse than 8 units in the last place for arguments below 2^20, no hang, no wrong exception.

The FPSP to run is the one in the 68040.library Paul uses. The main session supplies the file; the implementer does not fetch one from the internet.

## If the gate fails

The functions that fail are listed for Paul with the errors. Then I201 (the functions inside the core, as Apollo did) becomes a planned task for those.

## Notes from other tasks

From T013:
- The model has a precision parameter (64 or 53 bits) and runs FPU programs without a simulator: `ref/run_ref.sh`.

From the main session, 2026-12-25:
- Paul's 68040.library is **46.3** (`version 68040.library` on the board, image b6). The file: `~/.cache/ap080-lib68040/68040.library-46.3` (43,924 bytes, sha256 3759ffe7..., 30.04.2017, MMULib group; taken from an old hard disk image, three identical copies in two images, the size Paul's own copy has is not checked). It is read by path and never committed, like the Kickstart files. It carries an `fpsp.resource 46.3`. ISA.md section 4 describes 37.30 and 40.2, not 46.3: read its start-up code (TC, DTTx, PCR tests) as well.

## Plan

1. The library's own start-up code runs in the reference model against a stub of exec (`sw/fpacc/fpacc.s`): the place of its fpsp.resource and what it needs around it are then its own, not our guess. A patch of the vectors by hand is not needed. Every entry through vectors 11 and 48 to 55 is counted for each call; any other vector, and any of these that the library hands on, is a wrong exception. A watchdog interrupt ends a call after 60,000 instructions.
2. The library is relocated in memory by `tools/fpacc_ref.py`, which also makes the arguments, builds the image for `build/ref/ref_main`, reads the log and compares with mpmath (it is installed). Nothing of the library is written outside `build/`. No library: SKIPPED.
3. Arguments are doubles in a register (`FMOVE.D`, `Fop.X FP1,FP0`, `FMOVE.D`: what compilers write), result compared as a double; special values apart; FMOD, FREM, FSCALE, FMOVECR, packed in and out as well.
4. Planted faults: one bit of the library's image in the model's memory, and one result changed by one unit. Then 64 bits, then 53.
5. Row 46.3 in `doc/ISA.md` 4.3, Result.

## Progress

- 2026-12-25: rules, task, model and the library's start-up code read; plan written.
- 2026-12-25: the start-up code of 46.3 runs in the model and puts its nine handlers on the vectors. One false alarm: a "wrong exception (vector 2)" was the bench's own planted bus error, which answers at $xxxxF140 in every 64 KB and hit an argument; the program now spends it first.
- 2026-12-25: 64 bits: every error above 1 unit was in FSIN, FCOS, FTAN next to multiples of pi/2. Cause: the FPSP's own pi/2 (66 bits above 15 pi, a table of about 88 bits below), so a real 68040 has it too. Against that pi/2 all results are within 0.501 units: method proven.
- 2026-12-25: 53 bits: fails. Same calls on the RTL (Verilator): bit for bit the model's results. Trial with other constants in the library's image in memory (`--patch`).
- 2026-12-25: main merged (53cfb26); documentation.

## Result

**Gate failed.** With 53 bits FSIN, FCOS and FTAN are useless from |x| = 15 pi (47.1) on, and packed decimal output is one off in the last printed digit
most of the time. No hang, no wrong exception and no wrong special case in any run. No RTL was changed.

| Command (branch t027, the commit "T027: FSIN, FCOS, FTAN and packed output ...") | Result |
|---|---|
| `sw/fpacc/run.sh 12000 --seed 11`, 64 bits | FPACC PASS: 1,428,312 calls, 1,428,312 entries through vectors 11 and 55; 0 of 161 groups above 1 unit, 0 wrong results. Largest error 0.502 (trigonometry: against the FPSP's own pi/2, 0.501) |
| the same, 53 bits | **FPACC FAIL: 24 of 161 groups above 8 units**, 0 wrong results; 1,332,287 entries (FINT and FINTRZ are hardware) |
| `tools/fpacc_ref.py run --bits 53 --n 12000 --seed 11 --patch` | FPACC FAIL: 6 of 161 groups above 8 units (logarithms 9.0 to 15.1 units; packed output with 17 digits up to 9.3) |
| `tools/fpacc_ref.py run --bits 53 --n 12 --sim <tb/build_sim.sh>` | the core itself: 1,740 calls, result, FPSR and number of traps bit for bit as the model with 53 bits |
| `tools/fpacc_ref.py plant` | PLANT PASS: without a fault nothing found; one result one unit away: found; one bit (2^-47) of the sine's coefficient: found in 55 of 400 calls; the library refuses to start: every call reported as vector 11 |
| `LIB68040=/nonexistent sw/fpacc/run.sh` | SKIPPED, exit code 77 |

**How the FPSP was reached:** its own start-up code, against a stub of exec. All nine vectors then point into the library, and every call is counted
through vector 11 (functions, FMOVECR) or 55 (packed, denormal). Vectors that the library hands on would end in the program's own handler: none did.

**Errors** in units of a double's last place, largest / median, 12,000 calls a group. Correctly rounded is 0.5 / 0.25. Small 2^-30 to 2^-4, medium 2^-4 to 2^4,
large 2^4 to 2^20; exp functions large = 8 to 675 (FTENTOX 8 to 294); inverse functions large = 0.71 to 1; logarithms small = 2^-1000 to 2^-4.
With 64 bits every group not listed below has 0.50 / 0.25 (0.18 to 0.50).

| Function | 53 bits: small | medium | large | Gate |
|---|---|---|---|---|
| FSIN | 0.5 / 0.22 | **11,300** / 0.37 | **5e54** / 6e44 | fails |
| FCOS | 0.5 / 0.23 | **20,300** / 0.44 | **4e57** / 1e46 | fails |
| FSINCOS (sine) | 0.5 / 0.21 | **9,040** / 0.38 | **8e53** / 5e44 | fails |
| FTAN | 1.4 / 0.28 | **72,300** / 0.90 | **5e18** / 6e15 | fails |
| FASIN; FACOS | 1.8 / 0.36; 1.5 / 0.32 | 2.5 / 0.40; 2.2 / 0.34 | 1.8 / 0.34; 2.4 / 0.32 | passes |
| FATAN | 0.5 / 0.22 | 1.4 / 0.29 | 0.8 / 0.27 | passes |
| FSINH; FCOSH | 1.9 / 0.34; 0.6 / 0.21 | 2.8 / 0.39; 1.4 / 0.28 | 1.8 / 0.30; 1.4 / 0.30 | passes |
| FTANH; FATANH | 1.8 / 0.41; 2.5 / 0.45 | 2.8 / 0.32; 3.0 / 0.44 | 0.5 / 0; 1.5 / 0.33 | passes |
| FETOX; FTWOTOX | 1.0 / 0.25 | 1.0 / 0.29 | 1.0 / 0.30 | passes |
| FETOXM1 | 0.5 / 0.25 | 2.5 / 0.32 | 1.2 / 0.13 | passes |
| FTENTOX | 0.9 / 0.26 | 1.0 / 0.29 | **586** / 0.29 (from x of about 256) | fails |
| FLOGN | 1.3 / 0.33 | **9.0** / 0.37 | 1.0 / 0.28 | fails, only x = 0.7 to 0.94 |
| FLOG10 | 2.6 / 0.45 | **14.1** / 0.51 (17.3 in a denser run) | 2.3 / 0.39 | fails, the same x |
| FLOG2 | 2.3 / 0.42 | **15.1** / 0.47 (17.8) | 2.0 / 0.04 | fails, the same x |
| FLOGNP1 | 2.3 / 0.47 | 2.6 / 0.37; x < 0: **11.2** (12.0) / 0.33 | 1.0 / 0.27 | fails, only x = -0.3 to -0.06 |
| FMOD, FREM, FSCALE, FGETEXP, FGETMAN, FINT, FINTRZ | 0 | 0 | 0 | exact, 64 and 53 |
| FMOVECR | 0.49 for the constants it has (the same with 64) | | | passes |
| Packed input (exponents to 5, 40, 300) | 1.7 / 0.23 | 2.4 / 0.25 | 3.9 / 0.52 | passes |
| Packed output, 17 digits | 2.8 / 0.87 | 3.1 / 0.75 | 5.0 / 0.86 | passes, but up to 51 units of the 17th digit; a double does not survive printing and reading |
| Packed output, 15 or 6 digits, or 2 places | | | | **fails: 82 to 88 % of the numbers have a wrong last digit** (one too small) |

FSIN, FCOS and FTAN with 64 bits have large errors in the last place too where the result is close to 0 (to 1.5e5 for random x below 2^20, 6e14 for the doubles next to
a multiple of pi/2): the FPSP's pi/2 is that short. This is the 68040's behaviour, counts as passed above, and is not what fails with 53 bits.

**What a program sees** with 53 bits: `FSIN(48)` = -1.1e13, `FSIN(100)` = -7.4e17; FMOVE.P with 3 digits of 100 gives 99.9, with 2 places of 8044 gives 8043.99,
17 digits of 1 are 0.9999999999999999; FLOG10(100) = 1.9999999999999998 (10 of the powers 10^1 to 10^22 are below their integer; 0 with 64 bits). 10^n and log2(2^n) stay exact.

**Causes and cost of a repair**

| What | Cause (read in the library) | Repair |
|---|---|---|
| FSIN, FCOS, FTAN from 15 pi | the quotient is made an integer by adding and subtracting 2^63, which needs 64 bits; its products with the two parts of pi/2 have up to 60 bits | **constants only**: 2^52, and quotients of 21 bits (3 constants in 2 places). With `--patch`: 1.5 (FTAN 2.6) against its own pi/2, as good as a 68040 |
| the same below 15 pi | table of N pi/2 as 64 + 24 bits, cut to 53 by the FPU | **constants only**: the same table as 53 + 24 bits (64 entries). 1.5 (FTAN 2.5) |
| FTENTOX | log10(2)/64 in 38 bits times a 17-bit integer | **constants only**: 2 constants. 1.0 |
| packed output | a cut quotient gets $80 added to its 64-bit mantissa, less than one unit of 53 bits | **constants only**: 2 constants in 2 places. All numbers of 6 digits and 2 places right, 15 digits right in 97 to 95 %. 17 digits stay wrong (to 41 units): 17 digits do not fit in 53 bits |
| logarithms | for x a little below 1, -log 2 and log F cancel, each rounded to 53 bits | a few instructions (log 2 in two parts, or a wider interval for the series around 1); not tried. 1.2 decimal digits lost at worst |

So all serious failures can be repaired with about 75 other constants in the FPSP and no RTL. That means a changed 68040.library (patched on the user's machine, as it cannot be
distributed) or an FPSP of our own. The other way is I201, functions in the core: it does not need the library, is faster, costs 3,000 to 5,000 LUTs (I201's estimate), and does not cover
packed decimal. Programs that run with an unpatched library get the wrong values until one of the two is done; **the images on the board (53 bits) have this defect today**.
Other 68040.library versions were not run; those built from Motorola's FPSP source can be expected to have the same constants.

**Speed today** (instructions in the library for one call; clocks of the core, caches on, memory without wait states, the library's data in the first 16 MB and so not cached):
FSIN 152 / 2,489; FCOS 155 / 2,488; FTAN 143 / 2,373; FETOX 159 / 2,412; FLOGN 163 / 2,771; FATAN 149 / 2,341; FASIN 171 / 2,749; FMOD 370 / 2,880; packed in 365 / 3,869, out 1,022 / 7,305.
At 113 MHz FSIN takes 22 us. The longest call was FMOD with 900 binary places between the operands: 14,214 instructions.

**The library's start-up code** (row 46.3 in `doc/ISA.md` 4.3): no MMU test of its own; a PCR that can be read at boot makes it refuse to start.

Not checked: FPCR other than round to nearest and extended; enabled FPU exceptions (vectors 48 to 54 were never entered); FMOVECR offsets without a documented constant; packed operands of
functions; the cosine of FSINCOS; the FPSP's treatment of extended denormals; the patched library on an Amiga or on the RTL; which Amiga programs use these instructions.
