# Traps we already fell into

Each one cost days on the AP68040. Sources: the superproject's project notes and `findings/`, the AP68040's
`doc/XILINX.md` and `doc/STATUS.md`. Read this before the first line of RTL. A task that meets a new trap adds it here.

## Vivado builds something else than the simulators

| # | Trap | How it showed | Rule here | Check |
|---|---|---|---|---|
| V1 | A plain name used in a port list inside a `generate` block (`.we(we)`) and declared only behind that block becomes an undriven wire in Vivado (INFO Synth 8-11241, WARNING 8-3848). Verilator connects it. (Measured in T050: declared later in the same block, or outside of any block, Vivado connects it too, with 8-11241 and 8-8895; a select `.we(we[g])` and the short form `.we` make no implicit net.) | 515/515 tests passed; four images had an AMMX unit that never wrote a register. | Declare every signal above its first use. No implicit nets: every file starts with `` `default_nettype none `` and ends with `` `default_nettype wire ``. | `syn/check_log.sh` fails on 8-3848, 8-11241, 8-3331 or 8-7129 (unconnected port), 8-3332/3333 (register removed, constant) for core signals. |
| V2 | A comparison with a genvar inside a port connection (`.we(wr && way == 2'(g))`) was evaluated wrongly; Vivado then merged the "identical" cache ways (Synth 8-223 decloning, 8-7257). | Board crashes after way 0 was full. | Build one-hot enable vectors outside the generate block and index them. | `check_log.sh` fails on `decloning instance` and `inactive write enable` for any RAM of the core; the netlist bench (V5) fills all ways. |
| V3 | A member of a function result (`f(x).field`) became constant 0 (Synth 8-3333); in a sum of two such members the whole result has no driver (Synth 8-3848, T050). | Dual issue never ran on the board; found by counters only. | Assign the function result to a named variable first. | Performance counters in the image (pairs issued > 0), and V5. |
| V4 | Memory templates: a RAM with reset, with a read of two addresses, or with a write in a second `always` does not become block RAM. | +1,654 LUTs for one table. | All RAMs go through the three wrappers in `rtl/ap68080_ram.sv` (LUT RAM, simple dual port block RAM, true dual port block RAM); nothing else infers memory. Clearing is a sweep, never a reset. | Utilisation gate per task: RAMB and LUT RAM counts are acceptance numbers. |
| V5 | Simulation of the RTL proves nothing about V1-V3. | - | A post-synthesis netlist of the core (`write_verilog -mode funcsim`) runs the directed programs under Verilator with the unisim models (or under iverilog), on the VM, before every image. | `syn/netlist_regress.sh`, task T050. |
| V6 | xsim starts unreset core registers and RAMs at X and reported two bugs that did not exist (`sim-ddr3-cpu-bench-traps`, items 19-20). | Days of chasing. | Verilator is the simulator; iverilog is the X reference for small benches. Every register that matters after reset has a reset; every RAM is swept or its valid bits are. | - |
| V7 | Whole-design area synthesis broke timing (WNS -1.756); area synthesis per block worked (-1,803 LUTs). | lutsave branch. | Area directives per block through `area_blocks.xdc`, never globally; none on the modules of the CPU's critical loops. | - |
| V8 | Filler for a full-device fit disappeared without a message: a block whose output reduces to a constant (`m[0] ^ r` with `m[0] = r`) is removed, and with it every block in front of it; without `dont_touch` the rest went too. The "full" fits were the core alone. | T012, `syn/filler.sv`. | Filler must not reduce to a constant and has `dont_touch`; look at `hier.rpt` block by block, not only at the total. | `syn/gate_t012.sh` fails when the device is not full |
| V9 | Verilator takes the short form `#(.NAME)` for a parameter, Vivado 2023.2 refuses it. | T012, `FPU_ON`. | Parameters by name and value: `#(.NAME(NAME))`. | - |
| V10 | A size cast keeps the sign of what it casts (IEEE 1800-2017, 6.24.1): with `int i`, `2'(i)` for 2 is -2. As an index of `[3:0]` it lies outside; Quartus refuses it, Verilator takes the bits, **Vivado warns (Synth 8-324) and reads a 0**: 22 of the 64 cases of this logic were wrong in its netlist, on the board two overlapping stores would have been forwarded as the OR of both (images b1 to b3, never loaded). | T051, `ap68080_dcache`, `sa[SW'(i+j)]`. | Index with the `int` itself (`(i+j) % N`), or cast with `N'(unsigned'(i))`. | `syn/check_log.sh` (8-324); `t_sbyoung` on the netlist (`syn/test/netlist_test.sh v10`); `syn/quartus/run.sh map` |
| V11 | On Intel an MLAB (asynchronous read) exists only with `ramstyle = "no_rw_check"`; without it `ap68080_lutram` becomes flip-flops, or a block RAM with a bypass where its read address comes from a register. With it `quartus_sta` has no path from a written cell to the output (measured). For block RAM the attribute gives away the old word that the data cache needs. | T051. | `no_rw_check` on the MLABs only. An image for Intel needs a look at every MLAB that is read in the clock after its write. | `syn/quartus/check.py`, last column |

## Timing

| # | Trap | Rule here |
|---|---|---|
| T1 | A global stall that travels back through every stage in one clock was the AP68040's limit (83 % of the worst path was routing). | No combinational stall across more than one stage. Stages hand over through registered `valid` and a registered free-slot count (skid buffers). |
| T2 | An out-of-context fit of one module says little: the AP68040 has +2.0 to +2.4 ns out of context and +0.06 ns in the image; unit fits are more optimistic still (`study/README.md`, calibration). | Gates are stated in context where possible. A unit must have the margin given in `BUDGET.md` before it is accepted. |
| T3 | Slices, not LUTs, fill first: 56,349 LUTs was 99.7 % of the slices and still routed, but with no timing margin left. | The image gate is LUTs **and** slices. |
| T4 | A path between clock domains with a hidden two-cycle rule (clk7_en to sdram_state) was placed too slowly in some builds. | Every multicycle or false path of the CPU is written in the core's own XDC with the reason; none by wildcard. The half-rate FPU island is the only multicycle group. |
| T5 | Block RAM without output register has 2.1 ns clock-to-out on this part; with it 0.7 ns. | Every block RAM on a 114 MHz path has its output register on or feeds at most two LUT levels. |
| T6 | Synthesis made copies of the SDRAM input registers (`sdata_reg`) when the ILA was in the design; the copies were not placed in the pad cells and input timing failed by 0.5 ns, seed after seed. | Images p2e, p2f (T040). | `(* IOB = "TRUE", DONT_TOUCH = "true" *)` on such a register in an image with an ILA; look at the pad registers first when input timing fails. |
| T7 | Vivado can hang in `route_design` (all threads wait, 0 % CPU, the log stands still); a fit of T069 did for 84 minutes. | T069. | When the log of one fit stands still long after its neighbours are done, look at its CPU time, stop it and start it again. |

## Benches that lied

| # | Trap | Rule here |
|---|---|---|
| B1 | The bench's default parameters were not the board's. | One file `tb/board.f` holds the board's parameters; `BOARD=1` runs use it; every gate runs both. |
| B2 | A benchmark ran in write-through mode by default and looked three times slower. | Benchmarks print the CACR and DTT values they ran with. |
| B3 | Simulated memory was faster than the board's (cold line: 26 clocks at 56.7 MHz on the board). | Performance gates use the bridge bench (`sim/ap040_bridge` successor) with the board's latencies, not the zero-wait bench. |
| B4 | A test that cannot fail: "80 clean rounds" proved nothing because the fault needed another address pattern. | Every new checker is shown to fail on a mutant before its result counts (`VERIFICATION.md`, mutants). |
| B5 | A uop cancelled in execute had already changed the data cache (MOVE16 invalidated a dirty line). | No stage before commit changes architectural or cache state, except a cache fill. Stores, invalidations and CACR effects happen at commit. |
| B6 | Speculative loads must never reach a device: a read of a chipset or CIA register has side effects. | A load that misses the cache waits until it is the oldest instruction before it goes to the bus. Noncachable regions are never read speculatively. |
| B7 | Suspect images damaged a real hard-disk partition. | New images boot first from a copy of the HDF. |
| B8 | The instruction-cache invalidation queue overflowed under a stream of chipset writes and stopped the CPU. | T022: only writes into lines that are cached or under way go into the queue; the bench has a write at every clock (`tb_snoop`, `SNGAP=1`). `MEMORY.md` section 4. |
| B9 | Two runs of `hzsim.sh run` on one directory: the second wipes the first. | One run per directory; parallel legs inside one script. |
| B10 | Verilator 5.032 frees a process that runs into a `fork` in the same clock in which its last `join` ended (a `fork ... join` in a loop): the bench dies with "Illegal instruction", or by luck runs on. The imported FPU bench did. | Wait for a clock edge between a `join` and the next `fork` of the same process. |
| B11 | Verilator turns `<=` in an `initial` block (and in tasks called from it) into `=`: a bench that drives inputs that way after `@(posedge clk)` is seen by the design one clock early, or not, by luck. | Drive from `always_ff`, or read right after `@(posedge clk)`, then `#1`, then assign with `=` (the `tick` task of `tb/unit/tb_mem_port_model.sv`). |
| B12 | `tb/run_tests.sh` writes `rtl/gen/` again (through `tools/ucode.py`). Vivado started on the same checkout at the same time read a half-written table: "Net pd_rom does not have driver", 5.5 block RAMs fewer, a fit that is worth nothing. | Synthesis and tests at the same time only from two checkouts, or one after the other; `syn/check_log.sh` on every log. |
| B13 | An image of core 5ae450e (`PIPES=2`) passed directed, random and lock-step tests, the netlist run, the Kickstart simulation and timing, and did not boot on the board. The cause is not known. The same core with an ILA (p2g) boots. | T062, images p2b, p2d (one synthesis result, two placements, both dead at every load), p2g (27 December). | Every image is booted on the board, and the boot is seen on the serial port, before anything is said about it. Excluded: slow paths under loosened timing rules (all crossings of p2b, p2d against p2g, p3a, p5a). Not excluded: the synthesis result, see B14. |
| B14 | `syn/netlist_regress.sh` does not simulate the circuit of the image: it synthesises the core alone. In the image Vivado moves logic across the border of the core (1,074 pins in p2b, most of them not ports of the RTL), and `opt_design` and `phys_opt_design` come after. | T062, looking for B13. | T078: the core keeps its border in the image, and its netlist is cut out of the image's checkpoint for the comparison. |

## Software facts that surprised us

| # | Fact |
|---|---|
| S1 | vasm with `-m68080` and optimisation rewrites instructions into 68080-only forms (SUB #n into ADDIW #-n, which inverts C and X). Assemble tests with `-no-opt`. vasm 2.0f encodes PCMPGE wrongly; use 2.0g or `dc.w`. |
| S2 | `tools/ucode.py` regenerates `rtl/gen/*` on every `tb/build_decode.sh` and `tb/run_tests.sh`: check `git status rtl/gen` is clean before a commit. `tb/run_unit.sh`, `tb/run_lock.sh` and `tb/lint.sh` do not: after a change of `tools/isa.py` or `tools/ucode.py` run it by hand, or they test the old tables. Do not start another build in the same tree beside those two: it reads half-written files (`pla_t` unknown, T015). |
| S3 | Verilator 5.020 lost a testbench variable written by non-blocking assignment; the bench marks it `public_flat_rw`. Use Verilator 5.032 (the VM's and the PC's). |
| S4 | AmigaOS does not save E0-E23 or the upper halves of D0-D7 on a task switch. Tests on the Amiga run under Forbid() or alone. |
| S5 | No emulator implements the 68080, and no real 68080 has been run against our tests. Every 68080 behaviour here comes from documents. |
