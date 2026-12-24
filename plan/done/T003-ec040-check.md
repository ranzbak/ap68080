# T003 Check the no-MMU behaviour against the Motorola manual

## Goal

`doc/ISA.md` section 4 was written from memory of the MC68040 user's manual. Every row is checked against the manual and corrected.

## Needs

none

## Reads

- `doc/ISA.md` section 4
- Superproject `doc/MC68040RC25A.PDF` and the MC68040 user's manual (appendix on the MC68EC040 and MC68LC040; sections on MOVEC, PFLUSH, PTEST, the access control registers)
- `~/work/amiga/ApolloKnowledgeBase/core/cpu-68080/core-at-a-glance.md` (third-party notes: cite, do not copy)

## Files to create or change

- `doc/ISA.md` section 4: each row gets the manual's section number; rows that were wrong are corrected
- `tb/asm/t_ec040.s` (new, the test for T020): for every row, the instruction in supervisor and in user mode with the expected result or vector

## Tests to write first

- `tb/asm/t_ec040.s` is the test; it is written here from the manual and run in T020

## Acceptance

Result holds a table: row, manual section, "confirmed" or the correction. `t_ec040.s` assembles:
```
tb/build_asm.sh t_ec040
```

## If the gate fails

If the manual says the EC040 leaves a case undefined (TC writes, PTEST), keep the row of `ISA.md` and mark it "undefined on the EC040; our choice".

## Plan

1. Find out what the PDF is, extract the text, read appendix A and B and the sections on MOVEC, PFLUSH, PTEST, the
   transparent translation registers, CACR, CINV/CPUSH, MOVES, privilege, illegal and line F, format $7, FSAVE.
   The instruction pages (what an EC040 does with PFLUSH and PTEST) are in the Programmer's Reference Manual.
2. Read from the code of exec, SetPatch and 68040.library which of these they use, to choose where the EC040 is undefined.
3. `t_ec040.s`: a table of rows run in both modes, then the tests that need more than one instruction. Run it on
   `tb/ref040/`; show that it fails on planted faults.
4. Rewrite `doc/ISA.md` section 4.

## Progress

- 2026-12-24: `MC68040RC25A.PDF` is the complete M68040 User's Manual with appendices A (LC040), B (EC040), C (V parts);
  the Programmer's Reference Manual is `doc/M68000PRM.pdf` of the AP68040 trees. Nothing was used from the web.
- 2026-12-24: exec 40.68 and 47.115, SetPatch 45.15 and 47.10, 68040.library 37.30 and 40.2 disassembled at the places
  that use these registers: `doc/ISA.md` 4.3. Not run.
- 2026-12-24: the first version of the cache tests read memory with CACR.DE clear and hung on `ref040`: the AP68040
  serves hits with DE clear (from cputest on real boards). The tests now empty the cache and rely on neither.
- 2026-12-24: planted faults, all in copies of the AP68040, each reported by its numbers: CACR keeps bit 14 (20); PCR
  exists (54, 55); DTT1 before DTT0 (380-385); 8 KB pages for CINVP (414); MOVES matched by the S bit (350-357, 368,
  369); CINVL that drops the lines beside it (415-417). With the MMU left in (`MMU=1`) the program halts at row 1:
  TC.E stays set.

## Result

| Row of `ISA.md` section 4 | Manual | Result |
|---|---|---|
| ITT/DTT | UM 3.1.3, B.3 | confirmed; corrected: W in an ITT does nothing; added: FC2 match, register 0 first, read mask |
| No match: write-through | UM 3.1.2, 3.6.1, 4.3, B.3.2 | confirmed |
| TC | UM B.6; PRM 6-23 | "not implemented, use forbidden" was wrong: the two manuals contradict each other. Undefined; our choice (zero), needed by 68040.library |
| URP, SRP | UM B.6 | "not valid, indeterminate". Undefined; our choice (zero) |
| MMUSR | UM B.6 | was wrong: the EC040 has a writable status register without function. Our choice (zero) |
| PFLUSHx | UM B.6; PRM 6-37 | confirmed: no operation, no exception; user mode vector 8 |
| PTESTx | UM B.6; PRM 6-72 | confirmed: no operation; that MMUSR stays 0 is our choice |
| MOVES | UM 3.2.5, 7.4.1 | corrected: the function code also selects the DTT match and the frame's TM; 2 and 6 are 1 and 5 on the bus. 0, 3, 4, 7: our choice, not the manual's |
| CINV, CPUSH | UM B.6; PRM 6-4 | confirmed (4 KB); added: scope 00, and CINVL against 64-byte lines |
| MOVE16 | PRM 4-126 | corrected: the 68040 ignores address bits 3-0; "any address" only with `X080` |
| CACR | UM 4.2; PRM 6-22 | confirmed |
| Access errors | UM 8.4.6, B.3 | corrected: DTT only, not ITT; SSW.ATC is set |
| User mode, "privilege violation" for all | UM 8.2.5 | confirmed for the 68040; corrected for `X080`=1: MOVEC Rc,Rn is allowed (C10), the row contradicted section 6 |
| New rows | UM 8.2.4, 9.6.1, 9.8, 8.4.5 | other MOVEC registers, 68030 MMU opcodes and line F, FSAVE/FRESTORE, RTE with format $4 |

`~/bin/vasmm68k_mot` is this machine's vasm (the scripts' default path does not exist here).

```
VASM=~/bin/vasmm68k_mot tb/build_asm.sh t_ec040                                             exit 0
SIM=$(DEFS="+define+X080=0" tb/ref040/build.sh | tail -1) tb/run_tests.sh t_ec040           ALL PASSED (4 port modes)
SIM=$(tb/ref040/build.sh | tail -1) tb/run_tests.sh t_ec040                                 FAILURES, expected
```

The last one, `X080`=1: only the 15 rows with MOVEC Rc,Rn in user mode fail (502 to 540: vector 8 where C10 says it
runs). The AP68040 allows it for ACC0 and ACC1 only. So a run of all programs on `ref040` with `X080`=1 now has this
one failure.

Commit: 344afc7.
