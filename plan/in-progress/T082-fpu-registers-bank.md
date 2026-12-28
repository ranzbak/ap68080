# T082 FPU registers 8 to 31 and three operands, through BANK

Paul, 2026-12-28: plan and implement Maggie 3D. This is its condition on the CPU side: no copy of Apollo's `maggie.library` runs without it. Taken from
I224 (its `$FCxx` encoding stays an idea). Replaces the "trap" of `doc/ISA.md` section 3 (three-operand FPU through BANK) and W303 for this part.

## Goal
Behind a parameter `FPU_BANK` (default 0; it needs the 68080 switch), as Apollo's cores before 12969 run it:
1. E0-E23 as FPU registers FP8-FP31, named by a BANK prefix in front of an FPU instruction, two operands.
2. The three-operand form (`fadd.x fp1,fp2,fp3` and the like), destination apart from both sources.
Every form that library version 5.0 uses: FMOVE, FMOVERZ, FADD, FSUB, FMUL, FDIV, FINTRZ, FCMP, with every operand size and address mode in its source.

## Needs
-

## Reads
`doc/ISA.md` 1, 3, 7, 8; `doc/ARCHITECTURE.md` (FPU); `doc/TRAPS.md`; T036, T072, T079, T080 in `plan/done/`; `plan/ideas/I224-*`;
`~/work/amiga/ApolloKnowledgeBase` (`prm/integer/bank.md`, `prm/fpu-unit.md`, `prm/fpu/*-3op.md`, `lessons/2026-12-fpu-bank-core-12969.md`; its
`origin/main` is newer than the files checked out, use `git show`, do not change the checkout); the library's assembler in
`~/.cache/maggie-0.5.3/MaggieLibrary-0.5.3` (read only; `fpu2op.awk` shows the two-operand form); the superproject's study, sections 2 and 3:
`/home/paul/work/fpga/Xilinx/artix7/MinimigAGA_TC64-maggie/plan/maggie/STUDY.md`.

## Files to create or change
The FPU register file (32 deep today; entries 8 to 31 serve T072's functions: move them or make the RAM 64 deep), FPU decode, issue and write-back, the
forwarding and hazard compares (register numbers get wider), `doc/ISA.md`, `doc/INTERFACES.md`, tests.

## Tests to write first
- Directed, with the instruction words written out by hand from the documents: each instruction with registers low and high in every place, three operands with the
  destination equal to either source, back-to-back dependence through each register field, an exception in a banked instruction (and its frame), an interrupt
  between the prefix and its instruction, FSIN and the other T072 functions between uses of FP8-FP31 (nothing lost).
- The words the library's own source gives: a list of its distinct instruction forms, each run once against a small model.
- FSAVE, FRESTORE and FMOVEM as before, and what they leave out written down.
- Planted: a compare that ignores the high register bits; T072 writing over FP8; the third operand taken as the second.

## Acceptance
- `FPU_BANK` = 0: the same results and clocks as main, all suites.
- `FPU_BANK` = 1: the new tests, the whole acceptance set (corpus, directed set, random programs with PIPES 1 and 2), Dhrystone and FPU loops not slower.
- A synthesis script `syn/gate_t082.sh`: LUTs and timing with 0, with step 1 and with step 2. The main session runs it.

## If the gate fails
More than 1,500 LUTs or no timing: keep step 1 alone and measure again; if that fails too, stop and report. Do not make the FPU slower to save it.

## Plan

## Progress

## Result
