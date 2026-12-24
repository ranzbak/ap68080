# I212 A CPU library of our own

Paul asked on 2026-12-24 whether there is a dedicated 68080 library.

- Apollo has one, under the name 68040.library, in the ROM of the core since GOLD2.12 (release notes on majsta.com, 2020:
  "to be picked up by 3.1 and later SetPatch"; GOLD2.13: "68040 dummy library v40.3c with the fast CopyMem"). The V4
  software list (github.com/slaapliedje/ApolloSoftware) has "68040.library for the AC68080" 40.2 and a 680x0.library 40.1.
  No licence is given, so it is not for us to ship, and it is written for Apollo's core.
- The same notes list `fpsp080_...` as a part of the core: by its name a floating-point support package, so the real 68080 also seems to
  leave part of the FPU functions to software in ROM. Not verified. It would fit our choice to trap (`doc/ISA.md` C3).

What a library of our own could add to Commodore's: the data cache on for Zorro II and slow RAM (`doc/ISA.md` 4.3), AttnFlags bit 10 and
the PCR key (what `Set68080` does now), a CopyMem with MOVE16 or 64-bit moves, an FPSP made for 53 bits if T027 says
that Commodore's is not accurate enough. Worth it only when T041, T042 or T027 show one of these as a real loss.
