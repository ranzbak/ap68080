# T048 PADDUSW/PSUBUSW with signed saturation

## Goal

If a real 68080 saturates signed for codes 15 and 17, change ours.

## Needs

decision D5 in `doc/FEASIBILITY.md`; a log of `sw/ammxtest` from a real 68080

## Reads

- `doc/ISA.md` C16
- project note `ammx-068080-rule`

## Files to create or change

- `rtl/ap68080_ammx.sv`, `tb/tools/gen_ammx.py`

## Tests to write first

- the `ammxtest` rows for both instructions

## Acceptance

`ammxtest` log equal to the real 68080's.

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

**Waits for:** a run on real hardware. Nobody in the project has a 68080.

**Looked up on 2026-12-25:**
- Apollo's own AMMX.doc.txt (apollo-core.com) describes PADDUSW and PSUBUSW as unsigned, like the PRM and the name in vasm.
- "Signed" is a name in the decoder sheet of development cores (PADDss.W, from 12883 on); knowledge base PR #102 (2 December 2026) says so, without a measurement and with nothing about older or released cores. PR #172 (open) touches the rows again.
- A real core does not help in simulation: Apollo gives out cores as configuration files for its own Intel FPGA boards, without source, netlist or model. The free core limited to 68060 speed (November 2017) was an offer to makers of boards.
- Stays unsigned until a released core is seen to do otherwise. Paul (2026-12-25) leans the same way: what the assemblers say is what developers use.
