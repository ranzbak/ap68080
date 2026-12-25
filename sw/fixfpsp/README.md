# FixFPSP

Makes the sine and its relatives right on this core.

A 68040 has no FSIN, FCOS, FTAN, logarithms and so on in hardware. `68040.library` computes them, in a part called the
FPSP. The FPSP expects an FPU with 64 mantissa bits; the AP68080 has 53 (a `double`). Without a repair, `FSIN(100)` gives
-742079605562894200 instead of -0.506.

FixFPSP finds the FPSP in memory and changes the few constants that need 64 bits. The library on the disk stays as it is.
It has to run once after every boot.

## Build

You need `make` and vasm with the Motorola syntax (http://sun.hasenbraten.de/vasm/). In the directory with `vasm.tar.gz`:

    tar xzf vasm.tar.gz && cd vasm && make CPU=m68k SYNTAX=mot
    mkdir -p ~/bin && cp vasmm68k_mot ~/bin/
    export PATH=$HOME/bin:$PATH

Then, from the top directory of this repository:

    cd sw/fixfpsp && make

That makes the Amiga program `FixFPSP` (about 2.4 KB).

## Install

Copy `FixFPSP` to `C:` on the Amiga and try it in a Shell:

    FixFPSP CHECK       looks and reports, changes nothing
    FixFPSP             repairs

It should print:

    Before: FSIN(100) = -0.7420796055628942E+18, WRONG (-0.5063656411097588 is right).
    FPSP repaired. After: FSIN(100) = -0.5063656411097588, right.

If that works, put this line into `S:User-Startup` (which runs after `SetPatch`):

    C:FixFPSP >NIL:

Run it at boot, before programs that calculate: a program that is in the middle of a sine at the moment of the repair gets one wrong result.

To undo it, remove the line and reboot.

## What it does on other systems

It measures the width of the FPU's mantissa with a calculation. With more than 53 bits (a real 68040, the older AP68040
core) it says "Nothing to do" and changes nothing, so the same disk works with both cores.

It changes nothing either, and says so, when

- there is no FPSP (no `68040.library`, or it runs before `SetPatch`),
- the FPSP is not one it knows: every place must have the expected content, as often as expected, before the first byte is changed,
- the repair is already done. A second run is harmless.

| Return code | Meaning |
|---|---|
| 0 | repaired, already repaired, or nothing to do |
| 5 | with `CHECK`: a repair is needed |
| 10 | refused, "Nothing was changed"; or `FSIN(100)` is still wrong after the repair (the text says which): reboot without it |
| 20 | wrong arguments, or AmigaOS older than 2.0 |

It works with 68040.library 46.3 (MMULib), 40.2 and 37.30. **Tested in simulation only so far, not yet on a board.**

## How good the results are then

In units of the last place of a `double` (0.5 is perfect rounding), largest error seen in 1.2 million calls:

| Function | Before | After |
|---|---|---|
| FSIN, FCOS, FSINCOS, FTAN | wrong from 47 (15 pi) on, up to 5 digits lost near multiples of pi | 1.5 (FTAN 2.7) \* |
| FTENTOX (10^x) | 586 | 1.0 |
| FLOGN, FLOGNP1, FLOG10, FLOG2 | 18 | 3.2 |
| packed decimal output, up to 15 digits | last digit mostly one too small (100 printed as 99.9) | up to 6 digits: all right; 15 digits: last digit right in 95 of 100, else one off |
| packed decimal output, 17 digits | wrong in the last two digits | up to 35 off in the 17th digit: 17 digits do not fit into 53 bits |
| all others | 5 | 5, not changed |

\* Compared with the pi that is built into the FPSP. It has only 66 bits, so for large angles, and next to multiples of pi/2,
there is a further error. A real 68040 has the same.

FLOG10 of a power of ten can be one unit below the whole number (1.9999999999999998 for 100), so do not cut it to an integer.

## How it works

- Angles above 15 pi: the reduction takes quotients of 21 bits instead of 28 and rounds them with 2^52 instead of 2^63.
- Angles below: the table of multiples of pi/2 is split again, into 53 bits and a rest.
- FTENTOX: log10(2)/64 is split again, into 33 bits and a rest.
- Packed output: one division rounds up instead of down.
- Logarithms: for numbers a little below 1 two almost equal logarithms cancelled. The table and a small routine (about 40
  bytes of memory, kept until the reboot) avoid that.

New values are calculated from the old ones at run time. The test is `sw/fpacc/run.sh`.
