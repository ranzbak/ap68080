# T051 Vendor neutrality: a second synthesiser

## Goal

The core builds for an Intel device with all vendor switches off.

## Needs

T019

## Reads

- `doc/VERIFICATION.md` section 6
- project rule: vendor neutral, Artix-7 optimisations behind `XC7` (default 0)

## Files to create or change

- `syn/quartus/` or `syn/yosys_intel.sh`

## Tests to write first

- none

## Acceptance

Quartus out-of-context fit for a Cyclone V if Quartus is on the VM (LUT/ALM count and Fmax in Result), else `yosys -p "synth_intel_alm"` elaborates every module without error. `XC7=0` in both.

## If the gate fails

A construct only Vivado accepts is rewritten; no vendor `ifdef` outside the `XC7` switch.

## Plan

1. Quartus Prime Lite 20.1.1 is on the PC (not on the VM), with Cyclone V: `syn/quartus/run.sh`, one command, makes the project
   in `build/quartus/`, runs `quartus_map` (and with `fit` also `quartus_fit` and `quartus_sta`, ports as virtual pins), one processor, no network.
2. `syn/quartus/check.py` reads the reports: a table per module (ALUTs, registers, memory bits, DSP blocks) and one of every
   memory of the RTL with what it became. Exit 1 on an error, on a memory that is not RAM, on latches or a combinational loop.
3. A construct Quartus refuses is first looked at in the script; a change in `rtl/` only if there is no other way.
4. Planted fault: a memory wrapper with an asynchronous read of a block RAM and one with a reset, in a copy; the check must fail.

## Progress

- 2026-12-25: plan. yosys 0.52 (no slang front end) cannot read the packages, and nothing installed converts them;
  `syn/yosys_intel.sh` dropped because Quartus is here.
- 2026-12-25: Quartus Lite does not read `inside`, a second `import` in a header, `input wire <type of ours>`, `wire <type> x = ...`,
  `for (genvar ...)`, a bare `for`/`if` of the module, and it takes the name in `'{ea: ...}` for a signal of that name. All
  are legal: `convert.py` writes them in the older form into `build/`; `rtl/` is not touched. The first `convert.py` run on the
  core ended at two places that are not legal SystemVerilog (below).
- 2026-12-25: first map: `no_rw_check` made the direction table a block RAM that returns anything at a read of the word being written.
- 2026-12-25: faults planted (`syn/test/quartus_test.sh`): `ramstyle = "logic"` on the MLABs, a reset of all words of the block RAM,
  a syntax error. All three caught.

## Result

`syn/quartus/run.sh fit`, core of main 5cb18fd (`rtl/` unchanged), `XC7=0`, 5CEFA5F23C8 (slowest speed grade):

| | |
|---|---|
| quartus_map | 0 errors, no latch, no combinational loop; 3 to 5 minutes, 2.5 GB |
| quartus_fit | 18,642 of 29,080 ALMs (64 %), 14,719 registers, 183 of 446 M10K, 234 LABs as MLAB, 19 of 150 DSP; 12.5 minutes |
| quartus_sta | Fmax 83.9 MHz (85 C), 80.9 MHz (0 C) for a wish of 100 MHz; worst path in `units`, `u.op` to `u_res` |

| Module | ALUTs | Registers | Block RAM bits | DSP |
|---|---:|---:|---:|---:|
| `ap68080` | 23,397 | 14,939 | 1,313,779 | 19 |
| &nbsp;&nbsp;`backend` | 16,263 | 9,896 | 547,315 | 19 |
| &nbsp;&nbsp;&nbsp;&nbsp;`agen` | 1,067 | 921 | 172 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`biu` | 161 | 258 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`wb` | 591 | 515 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`dcache` | 1,852 | 1,496 | 545,748 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`exec` | 1,070 | 568 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`g_slot[0].alu` | 356 | 0 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`low` | 158 | 72 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`g_units.units` | 11,195 | 6,048 | 1,395 | 19 |
| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`g_fpu.fpif` | 5,853 | 3,739 | 1,104 | 9 |
| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`fpu` | 4,537 | 3,261 | 1,104 | 9 |
| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`rf` | 2 | 152 | 1,104 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`md` | 515 | 333 | 0 | 3 |
| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`ammx` | 2,288 | 685 | 0 | 4 |
| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`bf` | 569 | 179 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`slow` | 783 | 99 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`werr` | 87 | 16 | 0 | 0 |
| &nbsp;&nbsp;`decode` | 1,893 | 1,122 | 221,696 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`g_x.x80` | 169 | 0 | 0 | 0 |
| &nbsp;&nbsp;`fetch` | 3,336 | 2,825 | 412,672 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`u_len0` | 38 | 0 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`u_len1` | 40 | 0 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`u_pd0` | 512 | 41 | 0 | 0 |
| &nbsp;&nbsp;&nbsp;&nbsp;`u_pd1` | 513 | 41 | 0 | 0 |
| &nbsp;&nbsp;`issue` | 1,670 | 956 | 121,856 | 0 |
| &nbsp;&nbsp;`snoop` | 101 | 100 | 10,240 | 0 |

| Memory | Words x bits | Became |
|---|---|---|
| D-cache data, 8 | 2048 x 32 | 64 M10K (four byte lanes each) |
| D-cache tags, 4 | 256 x 19 | 4 M10K |
| dirty bits, 16 | 256 x 1 | MLAB |
| I-cache data, 4; predecode bits | 512 x 144; 512 x 72 | 32; 8 M10K |
| I-cache tags, the stores' copy, the snoop unit's copy | 128 x 108 | 4 M10K each |
| BTC, 4 | 256 x 51 | 8 M10K |
| direction table (`ap68080_tdp`) | 512 x 16 | 2 M10K: two copies with one read port each, no true dual port |
| predecode ROM, attribute ROM | 8192 x 24, 512 x 90 | 27 M10K, with contents |
| microcode ROM | 1024 x 121 | 12 M10K, with contents |
| FPU registers, 2 copies | 8 x 69 | 4 M10K and a bypass: they have no `ramstyle`, Quartus takes the address register into the RAM |
| low register file 8, base registers 2, AMMX registers 6 | 32 x 32 | MLAB |
| wide register file, 3 | 32 x 64 | nothing: `w_we` is 0 in `ap68080` |
| queues: `agen` win, side; `issue` q, t; fetch q; FPU; snoop; return stacks 2; `werr`; page epochs 2 | 4 to 64 words | MLAB |
| not meant as RAM: store buffer; delay lines in `agen` and `units` | 4 x 501; 4 x 43, 3 x 97 | 13; 5 M10K, Quartus's own choice |

No memory became flip-flops. Initial values: the ROMs and MLABs get theirs (`.mif` made by Quartus); block RAM starts at 0. Multipliers: 19 DSP blocks from plain
`*`; `use_dsp`, `ram_style`, `rom_style` are ignored with warning 10335. `ifdef`s outside of `XC7`: only `SYNTHESIS`, which `run.sh` defines.

**`rtl/` to correct, not done here because the corpus run tests it as it is** (`FIXES` in `convert.py` does it in the copy; each entry has to
go when `rtl/` is right, `convert.py` stops otherwise):

1. `ap68080_fetch.sv`: `assign fe_pc = ... {a.pc, rp} ...` stands 63 lines above the declaration of `a`, `a_v`, `exh`, `rp` (trap V1).
2. `ap68080_dcache.sv`: `sa[SW'(i+j)]` is an index of -2 and -1 for 2 and 3 (trap V10): `sa[(i+j) % SB_N]`.
3. `ap68080_ram.sv`: `no_rw_check` on `ap68080_bram` and `ap68080_tdp` allows what their comment rules out (trap V11, and T011's note for this
   task). Vivado ignores the attribute.

`syn/quartus/same.sh` on the VM: `SAME PASS: 624 runs, 18 files rewritten`: all programs in all modes on the core and on the copy for Quartus, every clock
count equal (`t_fpmove_clk` waits for T068 in both). `syn/test/quartus_test.sh`: `PASS quartus: 3 faults`. Commit: the last one of branch t051.

Not part of the core and not built: the units of the AP68040 that only the unit benches use. `ap68040_decode.sv` would not build: it uses `a0`
before its declaration (known, `syn/log_waivers.txt`).

Before an image for Intel: `quartus_sta` has no path from a written MLAB cell to its output (trap V11), so every MLAB read in the clock after its write
needs a look.
