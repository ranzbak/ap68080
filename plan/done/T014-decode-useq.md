# T014 Decoder and microcode sequencer on the new stages

## Goal

Every 68040 operation word is turned into the right micro-operations by D1 to D3: single micro-operations directly, the others through the AP68040's microcode. No MMU sequences.

## Needs

T012

## Reads

- `doc/ARCHITECTURE.md` sections 2, 3 (stall `stall_d3`), 7
- `doc/ISA.md` sections 3, 4
- `tools/isa.py`, `tools/ucode.py`
- AP68040 `rtl/ap68040_useq.sv`, `ap68040_decode.sv` (imported)
- `doc/TRAPS.md` V1-V4

## Files to create or change

- `rtl/ap68080_decode.sv`, `rtl/ap68080_issue.sv` (with the sequencer: T012 put it there, there is no `ap68080_useq.sv`)
- `tools/isa.py`: rows for PFLUSH/PTEST/MOVEC of the MMU registers changed to the behaviour of `doc/ISA.md` section 4
- `tb/tb_decode.sv` pointed at the new decoder

## Tests to write first

- `tb/build_decode.sh` is the test: every operation word against `tools/ucode.py`'s model. Extend it first with a check that the registered attribute output equals the unregistered one of the imported decoder one clock later, for all 65,536 words.
- `tb/unit/tb_useq.sv`: for every microcoded instruction the sequence of micro-operations equals the AP68040's (golden lists dumped once from the imported `ap68040_useq.sv` in its own small bench)

## Acceptance

```
tb/build_decode.sh                  # DECODE PASS
tb/run_unit.sh useq                 # PASS
tb/run_tests.sh t_skel              # still ALL PASSED
tb/lint.sh
```
On the VM: `syn/ooc.sh skel_dec ap68080 <period chosen in T012> PIPES=1` : WNS not more than 0.2 ns below T012's.

## If the gate fails

If the microcode ROM address path sets the clock: the entry address is registered in D3 and the first micro-operation comes one clock later (a bubble per microcoded instruction; they are 5 to 15 % of the instructions).

## Notes from other tasks

From T003:
- Reads of the MMU registers in user mode depend on `X080` (ISA.md section 4 and C10). PFLUSH and PTEST take no exception in supervisor mode, vector 8 in user mode.

From T013:
- Lock step: `tb/run_lock.sh` (VERIFICATION.md 3a, 3b). Without the commit port field `last`, an instruction of several micro-operations that jumps to itself can give a false LOCK FAIL. Whoever adds a field connects it in `tb/lock_tap.sv`.
- `t_sbuf`: a read of $7030 overtakes a buffered store to its mirror $01007030 in the bench memory. Decide with T021 whether that is allowed.

## Plan

### What T012 already built, and what is missing (2026-12-24)

There, and proven by `t_skel` and the lock step: the operation word table and the attribute ROM behind registers; lengths, both
operand addresses with full-format extensions, branch targets, `Bcc.S+` and `DBcc.L`; the microcode ROM and its sequencer (in
`ap68080_issue.sv`: there is no `ap68080_useq.sv`, and none is needed); MOVEM; memory-indirect addresses; FPU, AMMX and MOVE16 short
routines; most exception vectors.

Missing or wrong, from comparing with `ap68040_decode.sv` and `ap68040_useq.sv` and from running every directed program in lock step:

| # | What | Found by |
|---|---|---|
| 1 | Nothing compares the micro-operations with the AP68040's: only `t_skel`'s instructions are proven | - |
| 2 | `X080`: MOVE from SR, ORI #$800,SR, ANDI #$F7FF,SR and MOVEC Rc,Rn in user mode take vector 8 (C8 to C10) | reading |
| 3 | MOVEC Rn,ACC0 (`$4E7B` with `$81C`) passes; only the read exists | reading |
| 4 | `X080`=0: the 68080 rows of the table are still legal; MOVE16 does not ignore address bits 3-0 (C21) | reading |
| 5 | FMOVE(M) of control registers to or from memory moves all three; dynamic FMOVEM does all eight registers instead of stopping the core | `t_fpmove` |
| 6 | The first micro-operation of a MOVEM that copies its address can carry `last` | `t_integer`, lock step |
| 7 | Uop fields never driven: function code, program space, lock, write intent, T0 trace, `first`, `dyn`, MACL's words | reading |
| 8 | PFLUSH, PTEST, BKPT still have the MMU's and the 68040 bus's microcode | reading |
| 9 | Timing: table to attribute ROM (6 LUT levels: alternate word, then "no entry" gives entry 0); I2's unit decode (10 levels) | T012's reports |
| 10 | Four messages of `syn/check_log.sh` | T012 |

### Steps

1. Tests: `tb/unit/tb_useq.sv` runs the imported decoder and sequencer beside the new ones on the same words. The two may split the
   work differently (the AP68040 delays address updates, MOVEM goes through temporaries), so not the lists are compared but what they
   do: both run on a small interpreter; registers, every access in order with its attributes, flags, unit operations in order, branch and
   vector must be equal. Every operation word, random and chosen extension words, both modes, both stacks, random stalls. Live instead of
   a golden file: nothing to keep up to date. `tb/tb_decode.sv`: the new decoder's registered attributes, all words, `X080` 0 and 1.
2. The list above. 3. Planted faults. 4. `syn/gate_t014.sh`. 5. Documents: `ap68080_useq.sv` does not exist.


## Progress

- 2026-12-24: plan written (list above). `tb/unit/tb_useq.sv` fails on T012's RTL: the attributes of every exception routine's accesses, then
  a MOVEM that ends twice.
- 2026-12-24: all points of the list done. Found by the new bench beside them: CAS2.L with 010101 atop its first extension word was
  taken for the 68080's MOVE16 (T012's decoder); a direct branch to an odd address lost bit 0, so nothing could take the address error.
- 2026-12-24: reminder of Paul: what today's core has of the 68080 must not get lost. The bench starts with a list of 237 instructions with
  their vectors by mode and `X080`: every row "have" of ISA.md section 3, section 4.2, FINT and FINTRZ.
- 2026-12-24: differences to the text above. No golden lists: the imported decoder and sequencer run live, and effects are compared, because
  the micro-operations differ on purpose. No `ap68080_useq.sv`. BKPT, ILLEGAL's row and the PFLUSH/PTEST microcode are gone from `tools/isa.py`
  and `tools/ucode.py`; every other routine is the same as before (compared field by field with commit b996c4d).
- 2026-12-24, from T025's first full image: the ten worst paths of the core are the operation word table (block RAM) to the attribute ROM's address,
  7 levels, +0.182 ns. Shortened without a stage and without another table layout for the RAM's rows: behind the RAM there is one multiplexer; the
  words that need another entry are found beside the RAM, from the operation word's flip-flops (yosys: 4 LUTs in a row, before 7 levels behind the
  RAM's 2.1 ns). Still from a block RAM to a block RAM's address, each with no register between: this one (1 level), and the microcode word to the next
  microcode address in `ap68080_issue.sv` (`uw_raw` to `na`, not changed here). Not measured in Vivado yet.
- 2026-12-24, planted faults, each alone, all found:

| Fault | Bench | Result |
|---|---|---|
| The address copy of a MOVEM may carry `last` | useq | FAIL, stuck |
| ORI #$800,SR privileged again | useq | FAIL |
| MOVEC Rn,ACC0 runs | useq | FAIL |
| MOVEC Rc,Rn privileged | useq | FAIL |
| FMOVE(M) of control registers does not leave out what is not in the list | useq | FAIL |
| The load of a pointer keeps the function code of MOVES | useq | FAIL |
| CAS2.L taken for MOVE16 | useq | FAIL |
| T0 mark on FMOVEM from memory instead of to | useq | FAIL |
| Second address: one word off behind a first address of three words | useq | FAIL, 134 |
| Program space although the base is suppressed | useq | FAIL |
| -(A7).B moves by one | useq | FAIL |
| Bit 0 of an odd branch target lost | useq X080=0 | FAIL |
| Absolute MOVE16 not masked | useq X080=0 | FAIL, 94 |
| AMMX legal with X080=0 | useq X080=0, build_decode | FAIL, FAIL (496) |
| The words beside the table not used | build_decode | FAIL, 144 |
| Attribute ROM one entry off | build_decode | FAIL |
| Immediate's length by the wrong size | build_decode | FAIL, 1,208 |

## Result

(2026-12-24, in simulation, commits 5774d82 and 54b4c81; the VM's part below)

| Command | Result |
|---|---|
| `tb/build_decode.sh` | DECODE PASS: 65536 operation words |
| `tb/run_unit.sh useq` | PASS useq: X080=1, 597106 instructions, 223097 of them exceptions, 1907595 uops |
| `tb/run_unit.sh useq X080=0` | PASS useq: X080=0, 597106 instructions, 236412 of them exceptions, 1898027 uops |
| `tb/run_tests.sh t_skel`, the same with `+wrong_cost=15` | ALL PASSED, ALL PASSED |
| `tb/lint.sh` | LINT PASS |
| `tb/run_lock.sh t_skel` | LOCK PASS 4474 instructions, 4656 commits; 22,055 clocks, as before |
| Every kept program in lock step, before and after | `t_integer` and `t_fpmove` no longer fail, `audit_cpusha_raw` passes, five programs get further; none got worse. The other LOCK FAILs are the same as before: exceptions, self-modifying code, cache modes, and the model has no 68080 part (T033) |

68080 programs without lock step: `t_bccsx` runs to its end ($600D, then the STOP that T017 brings); `t_ammx2` to number 422, a bus error;
`t_m16u` to its first interrupt; `t_x080` to its first MACL; `t_ammx` to the first instruction that must trap; `t_ammxi` to a TRAP.

Decodes, but the core cannot run it yet (it stops with `exc` = 4, no effects): bit fields, CAS, CAS2, CHK2, CMP2 (T016),
STOP, RESET, RTE, the interrupt acknowledge (T017); FMOVEM with a list in Dn, FSAVE, FRESTORE (T018); MACL (T030; MOVEC from ACC0 and ACC1 runs but
reads 0). Runs, but with parts ignored: function codes of MOVES, bus lock, write intent, T0 trace mark, program space.
FINT and FINTRZ go to the FPU as its operations 1 and 3 (T036).

Microcode ROM: 836 of 1024 words (804 before; the growth is MOVE16 with `X080`=0). Predecoder table 24 bits wide instead of 32.

**Timing (VM, `syn/gate_t014.sh`, 2026-12-24 23:55): GATE T014 PASS** once two log messages were waived (exception vector bits that
are always 0, `syn/log_waivers.txt`; the script's own run said FAIL for these two only).

| Fit | T012 | T014 | Reaches | Margin at 8.815 ns |
|---|---:|---:|---:|---:|
| Core alone at 8.815 ns | +0.589 | +0.903 | | |
| Core alone at 7.315 ns | -0.074 | +0.261 | 7.05 ns | +1.76 |
| Full device (42,241 LUTs) at 7.815 ns | +0.011 | +0.457 | 7.36 ns | +1.46 |

`decode/q_t` -> `r_a` is no longer among the 400 worst end points of any fit. The worst now: `issue/uw_raw` -> `uw_raw` and `m`, `fetch/a` ->
the queue's write enable (T062 has the remedies), the FPU's adder. Size: 18,285 LUTs (18,336), `decode` 1,466 (1,569), `issue` 1,675 (1,720), 43 block RAM
tiles (45). 
**The real image with it** (2026-12-25, as T025, reports in the superproject worktree's `build/t014`): routes, no clock fails. WNS +0.038 ns
(`clk_148`, HDMI), worst in `clk_114` +0.047 (floppy FIFO to the SDRAM, an old two-cycle path), worst of the core **+0.258 ns** (`issue/uw_raw` ->
`issue/m`; T025: +0.182, `q_t` -> `r_a`, which is gone from the list). Vivado stops when the constraint is met, so these are no reach figures.
37,038 LUTs, 111.5 block RAM tiles (113.5), core 18,295 LUTs. `check_log` on the core's lines and `check_util` clean (attribute ROM now 6 RAMB36).
