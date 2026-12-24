# Interfaces

## 1. Top level `ap68080`

Parameters (defaults in brackets): `PIPES` (1), `FUSE` (0), `X080` (1), `FINT_HW` (1), `DC_KB` (64), `IC_KB` (32),
`FPU_DIV` (1), `FPU` (1; 0 removes the FPU for trial fits only, never for a shipped image), `BTC_N` (1024),
`BTC_WAYS` (4), `BHT_N` (4096), `RAS_N` (16), `SB_N` (4), `XC7` (0).

Ports. The memory port is the one today's wrapper already has; the full list with widths is in `MEMORY.md`,
section 5, and at the top of the superproject's `rtl/soc/ap68040_minimig.sv`.

| Group | Signals | Notes |
|---|---|---|
| Clock, reset | `clk`, `rst_n` | one clock. Synchronous reset, held 16 clocks at least. |
| Memory request (out) | `mem_req`, `mem_write`, `mem_instr`, `mem_size[1:0]`, `mem_line`, `mem_addr[31:0]`, `mem_wdata[31:0]`, `mem_fc[2:0]`, `mem_cach` | `mem_req` is a level until the last `mem_ack`; `mem_line` asks for a 16-byte burst |
| Memory answer (in) | `mem_ack`, `mem_burst`, `mem_rdata[31:0]`, `mem_berr` | `mem_ack` is one clock per beat |
| Regions (in) | `z2ram_ena`, `z3ram_*`, `ichip_ena`, `slow_cfg`, `z3ram_rtg` | which addresses are cachable, device or RTG: `MEMORY.md` section 1 |
| External writes (in) | `snoop_stb`, `snoop_addr[31:0]` | a write by the chipset to chip RAM: `MEMORY.md` section 4 |
| Interrupts (in) | `ipl_n[2:0]` | level, synchronised in the wrapper; autovectors only, as today |
| State (out) | `cacr_out`, `vbr_out`, `nresetout`, `cache_maint` | as today |
| Debug (out) | `debug_*` | as today; the lock-step bench uses the commit port of section 3 |

The 68040 pin bus (TS, TA, TBI, TCI, bus arbitration) does not exist in this core.

## 2. Between the stages

One packed struct per boundary, declared in `ap68080_pkg.sv`. Names are fixed here so that task files can refer
to them.

| Struct | Boundary | Main fields |
|---|---|---|
| `fq_t` | F4 to D1, one row of the window | `w[8]` (an aligned block of 16 bytes), `pd[8]` (length 3 bits, branch 1 bit), `pc` of the block, `start` (first word used), `pred_taken` with `stop` (the branch's last word is `stop`-1), `pred_target`, `way`, `known` |
| `dslot_t` | D1 to D2 | `opw`, `ext[4]`, `pc`, `len`, `more`, `cont`, `pred` (`taken`, `target`, `known`, `way`) |
| `bres_t` | EX to fetch | a resolved branch: `v`, `kind`, `taken`, `known` and `way` from `pred`, `retarget`, `last`, `target` |
| `attr_t` | D2 to D3 | the attribute word of `tools/isa.py` (kept from the AP68040, with new bits `bank`, `sz64`, `fused`) |
| `uop_t` | D3 to WB | the AP68040's `uop_t` plus `rb_hi` (reads the wide file), `fuse_kind`, `slot`. Field list: `ap68040_pkg.sv` of the imported tree |
| `ag_t` | AG to DC1 | `ea`, `size`, `rd`, `wr`, `wdata_sel`, `upd_reg`, `upd_val` |
| `ld_t` | DC3 to EX | `data[63:0]`, `fault`, `fault_kind` |
| `res_t` | EX to WB | per slot: `val[63:0]`, `we_lo`, `we_hi`, `reg`, `ccr`, `ccr_we`, `exc`, `redirect`, `target` |

Stall and flush wires: `stall_rr`, `stall_dc`, `stall_ex`, `stall_d3`, `flush_f2`, `flush_d2`, `flush_wb`, each
driven by a register (`ARCHITECTURE.md` section 3).

### Fetch unit: rules of its ports (`ap68080_fetch`)

- **D1 to D2.** `d1_v`, `d1[]` are registers; D2 takes them in every clock in which `stall` (a register of D3) is 0
  and neither `ex_v` nor `dec_v` is 1. With two pipes slot 1 is the next instruction in program order; it is never
  behind a taken branch, has at most 4 words, and the pair at most 9.
- **Long instructions.** A slot holds 5 words. A longer instruction (up to 11: full-format index extensions, FPU
  immediates) comes in parts, alone in slot 0: every part but the last has `more`, every part but the first `cont`; a
  later part's words are `opw`, `ext[0]`, ...; `pc` is always the instruction's own; `pred` belongs to the last part. A
  slot without `cont` replaces an unfinished instruction (D1 found a wrong prediction and fetched it again).
- **Lengths** are the AP68040 decoder's: an illegal operation word has one word, FPm to FPn no EA words. A 68080
  form gets its length with its row in `tools/isa.py` (T030).
- **`pred.taken`** is only ever set on something that looks like a branch (`pd.br`) and at its last word; a stale entry
  elsewhere is removed inside the unit. The target must still be checked in EX.
- **EX to fetch.** `res` reports each branch of the right path once, in program order, with `known` and `way` as
  delivered; `last` is the address of its last word. `ex_v` with `ex_pc` (a register) redirects; if a branch causes it,
  `res` comes in the same clock. A redirect reaches D1's output 6 clocks later. A fused or killed branch must not be reported
  twice.
- **D2 to fetch.** `dec_v` for a branch that is always taken, has a target D2 can compute, and came without `pred.taken`:
  `dec_kind`, `dec_last`, `dec_target`. A return goes to `ras_top` (valid in the clock of `dec_v`), which D2 keeps as the
  predicted target. EX still reports the branch.
- **Line fill** (bus unit). `fill_req` holds until `fill_last`; `fill_addr` is the 16-byte block that missed. Long
  words come with `fill_v`, gaps allowed, that block first, then on round the 64-byte line: 16 of them with
  `fill_keep` = 1 on the last, or, if the address may not be cached (region, ITT, CACR.IE), only the first 4 with
  `fill_keep` = 0: they are used once.
- **Invalidation.** `inv_v` with `inv_addr` (a line) or `inv_all`, taken when `inv_rdy`; `inv_done` ends it, `inv_hit`
  says whether the line was there. What was fetched before stays in the pipeline: for self-modifying code the back end
  redirects after `inv_done`.

## 3. Commit port (bench only)

`commit_valid[1:0]`, and per slot: `commit_pc`, `commit_opw`, `commit_fused`, `commit_reg_we`, `commit_reg`,
`commit_val[63:0]`, `commit_sr`, `commit_store` with address, size and data, `commit_exc` with the vector.
The reference model compares against exactly these (`VERIFICATION.md` section 3). The port is under
`` `ifndef SYNTHESIS `` so that it costs nothing in an image.

## 4. Units with a start/done hand-over

| Unit | Start | Done | Clocks |
|---|---|---|---|
| `ap68040_muldiv` | `md_start`, operands | `md_done`, result, flags | multiply 3; divide up to 38 |
| `ap68040_alu_slow` (bit fields, BCD, PACK/UNPK) | with the uop | 1 extra | 2 to 3 |
| FPU (`ap68080_fpu`) through `ap68040_fpif` | `fp_start` (on a clock where the FPU enable is high, if `FPU_DIV` = 2) | `fp_done` | FADD/FSUB/FCMP/FMUL at most 6, one accepted per clock; FDIV/FSQRT about 56 |
| `ap68080_ammx` | with the uop | same clock, or `am_done` | 1 or 2 |
| `ap68080_biu` | `fill_req`, `fill_addr`, `fill_ic` | `fill_beat`, `fill_done` | by the memory |
