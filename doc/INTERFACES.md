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
| `fq_t` | F4 to D1 | `word[16]`, `pd[16]` (length 3 bits, branch 1 bit), `pc`, `valid[16]`, `pred_taken`, `pred_target` |
| `dslot_t` | D1 to D2 | `opw`, `ext[4]`, `pc`, `len`, `pred` |
| `attr_t` | D2 to D3 | the attribute word of `tools/isa.py` (kept from the AP68040, with new bits `bank`, `sz64`, `fused`) |
| `uop_t` | D3 to RR | `u`: the AP68040's `uop_t` (field list: `ap68040_pkg.sv`), beside it `rb_hi` (reads the wide file), `fuse_kind`, `slot`, and for the commit port `opw`. The back end does not build `upd2_*`, `dmv`/`dma` and `dyn` yet (T015, T016) |
| `ex_t` | AG to WB | per slot: the fields of `uop_t` that operand read, ALU, branch and write back use |
| `ag_t` | AG to DC1 | `ea`, `size`, `rd`, `wr`, `upd_reg`, `upd_val`, and how the pass was issued (`part`, `hold`) |
| `acc_t` | DC1 to the bus unit | one access inside a line: line, double words, byte lanes |

Load data (32 bits; T032 widens it to 64) and results are plain registers in `ap68080_exec.sv`.

Stall and flush wires: `stall_d3`, `flush_f2`, `flush_d2`, each driven by a register (`ARCHITECTURE.md` section 3).

D3 to the back end (`ap68080_backend.sv`): `in_v[slot]`, `in_uop[slot]`, taken at the clock edge where `in_rdy` (a register)
is high; slot 0 is always filled first. `redir` with `target`, both registers: the front end continues at `target`; uops
offered in the clock of `redir` are dropped, so from the next clock on only the right path may be offered.
`dc_addr` is the data address in DC1; the region logic answers one clock later with `dc_cach`.

## 3. Commit port (bench only)

`cmt[1:0]`, one `commit_t` (`ap68080_pkg.sv`) per slot: `valid`, `pc`, `opw`, `fused`, `reg_we`, `rnum`, `val[63:0]`, `sr`,
`store` with `st_addr`, `st_size` and `st_data`, `exc` with `vec`, and `upd_we`, `upd_reg`, `upd_val`: a uop with (An)+ or
-(An) changes a second register. Register numbers have 6 bits; bit 5 is the wide file. `val` is the whole register.
The reference model compares against exactly these (`VERIFICATION.md` section 3). The port is under
`` `ifndef SYNTHESIS `` so that it costs nothing in an image.

## 4. Units with a start/done hand-over

| Unit | Start | Done | Clocks |
|---|---|---|---|
| `ap68040_muldiv` | `md_start`, operands | `md_done`, result, flags | multiply 3; divide up to 38 |
| `ap68040_alu_slow` (bit fields, BCD, PACK/UNPK) | with the uop | 1 extra | 2 to 3 |
| FPU (`ap68080_fpu`) through `ap68040_fpif` | `fp_start` (on a clock where the FPU enable is high, if `FPU_DIV` = 2) | `fp_done` | FADD/FSUB/FCMP/FMUL at most 6, one accepted per clock; FDIV/FSQRT about 56 |
| `ap68080_ammx` | with the uop | same clock, or `am_done` | 1 or 2 |
| `ap68080_biu`, instruction line | `fill_req` (level), `fill_addr[31:4]`, `fill_cach` | `fill_v` with `fill_data` per long word: the 16 bytes at `fill_addr` first, then on, round the line; `fill_last` with the 16th, or the 4th without `fill_cach`; `fill_keep`: the line may be kept | by the memory |
| `ap68080_biu`, data | `dw_v` (store, taken when `dw_rdy`), `dr_v` (level until `dr_done`) | `dr_beat`, `dr_done` | by the memory |
