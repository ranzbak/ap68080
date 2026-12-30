# I224 32 FPU registers and three operands

Reason: `maggie.library`, the only way programs use Apollo's 3D unit, does its setup with E registers as FPU registers (BANK prefix, about 470 instructions,
three operands, `fmoverz`). This core traps them (`doc/ISA.md` section 7, W303). Without this the library does not run here, even with a 3D unit beside the core.

What changed since W303 was written (ApolloKnowledgeBase, origin/main bdcfc2d, 26 December 2026):
- The new encoding (FP0-FP31, three operands, no BANK) is in the decoder sheet of core 12969 and was tested on a V4: load and store of single, FADD, FSUB, FMUL.
  `lessons/2026-12-fpu-bank-core-12969.md` has the words. The rest of the forms is not tested.
- Core 12969 ignores the BANK prefix in front of FPU instructions: Apollo's own library gives wrong numbers there until it is ported.

So there are two encodings: BANK (the library as released) and the new one (after the port). Look which the released library uses before building anything.
FMOVEM and FSAVE have no place for the extra registers. LUTs and timing: not worked out. The FPU's register RAM is 32 deep already, part of it used by T072.

**2026-12-27 (Paul): parked,** together with the 3D unit: both look experimental on Apollo's side. Look again when a released `maggie.library` uses the new FPU encoding.

**2026-12-28 (Paul): no longer parked.** The BANK form, which library 5.0 uses on cores below 12857, is T082. The new encoding (`$FCxx`) stays here, for a core number of 12901 or more.

**2026-12-30 (Paul):** the new FPU encoding "sounds good", but wait: "alpha design can change a lot". Start when Apollo releases a core with it, or a program we want needs it. The registers and the three-operand forms exist (T082), so it is mostly decoder work.
