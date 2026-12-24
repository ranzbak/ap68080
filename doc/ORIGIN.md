# Where the 68080 came from, and what this core starts from

Marks: **P** published by others, **M** measured here, **E** estimated.

## The Apollo 68080 is not based on an open core

| Question | Finding | Kind, source |
|---|---|---|
| Was the first Vampire card built on an open core? | Yes. Majsta's Vampire 600 V1 ran TG68 (releases TG68.C v0.1 to v1.0, 2013); he published v0.1 under GPL v3. | P: majsta.com core-upload and "Core opensourced" news items |
| Is the 68080 a descendant of TG68? | No. When Majsta asked for help with caches for TG68, Gunnar von Boehn offered his own core instead. The "Phoenix" core in the Vampire V2 and the later 68080 are that core. | P: amibay.com archive thread 71144, atari-forum.com topic 27442, obligement.free.fr Vampire 600 article |
| Where does that core come from? | The Natami project: N68050 (simulation only), then N68070 (two-issue design); "Apollo core" is the N68070 carried on. Written from scratch by former IBM processor designers. | P: forum.amiga.org topic 63590, amigaworld.net topic 44218, apollo-computer.com/ourstory.php. Forum recollections and the team's own page; no neutral primary source |
| Is any of its source available? | No. The N68050 source circulated inside the Natami team but was never published or licensed. The 68080 is closed; licensing was offered to hardware makers as a binary. | P: forum.amiga.org topic 63590, amiga-news.de 2017-11-00011, misterfpga.org topic 5057 |

So Paul's belief holds for the Vampire card (it started on TG68) and not for the 68080 (a closed design, no source,
no licence). Nothing of it can be a base. This core is built only from published documentation: the 68080 PRM and
the decoder sheets as collected in `~/work/amiga/ApolloKnowledgeBase` (cited by path; no text copied, it has no
licence file), and Motorola's manuals.

## The options compared

| Base | Licence | What it is | Verdict |
|---|---|---|---|
| TG68K (in the superproject, `rtl/tg68k`) | LGPL | Multi-cycle 68000/68020, no pipeline, no FPU. | No: every instruction takes several clocks by design; nothing of the structure survives a pipeline. |
| WF68K30L (`~/work/fpga/wf68k30L`) | CERN OHL | Multi-cycle 68030, no FPU. | No, same reason. |
| AP68040, as it is (`AP68040-queue12`) | GPL-2 | Pipelined 68040, 11 stages, MMU, 80-bit FPU, AMMX subset, 525 directed tests, the cputest corpus. 56.7 MHz. | Not as a whole: out of context on this part it reaches 65.1 MHz at a 16.667 ns constraint (M, its `doc/XILINX.md` section 1) and 77.8 MHz when pushed to 12.0 ns (M, `study/results/vm1.txt`, `core_12p0`); the worst path then runs from the decoder attribute RAM to the fetch queue. 113.4 MHz is 46 % more than that: not a retiming job. |
| From scratch | - | | No: the 68040 contract (exception frames, FPU frames, undefined flags, 3,778 corpus slices) took the AP68040 its whole life to get right. The requirement "100 % 68040 except the MMU" makes that contract the expensive part. |
| **New pipeline, AP68040 units and tests (chosen)** | GPL-2 | New fetch, decode, issue, address, cache and execute stages for the new clock; the AP68040's ALU, slow ALU, multiply/divide, FPU, AMMX unit, microcode source, decoder tables and the whole bench carried over and changed where the pipeline requires it. | Yes. The contract and its proof are kept; the parts that set the clock are replaced. |

What is reused and what is new, file by file: `ARCHITECTURE.md`, section "Modules".
