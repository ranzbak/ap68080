# I219 Dirty blocks go out as one write of 16 bytes

Found in T074. A dirty block goes to memory as four long words, each with its own request, and `ks` waits 6 clocks for each of them from the data RAMs. Reads of a line have been bursts since T024.

| 16 dirty bytes, clocks | +slowack=0 | 7 | 15 |
|---|---:|---:|---:|
| today (bench_cpusha, 110,080, 184,957 and 307,399 clocks for 960 lines) | 29 | 48 | 80 |
| as one request, estimate | 15 | 22 | 30 |

- The port: `mem_line` is for reads only (MEMORY.md section 5). It needs `mem_line && mem_write` with four beats of data and one answer.
- The wrapper (`rtl/soc/TG68K.vhd` in the superproject): the line port to the DDR3 (`ddr_line_*`) has read data only; writes are units of two words. Behind it `rtl/ddr3/ddr3_fastram.v` asks its controller
  for 128 bits with a byte enable each, writes too: one long word uses 4 of the 16. So the DDR3 can take it: a line write port beside `ddr_line_rdat`, in order with the posted long words (`wbusy`) and
  known to the L2 (`cpu_cache_new`, written through) and to the read-ahead line (`rl_ok`). The SDRAM path would keep long words.
- In the core: `ks` reads the four long words in sequence (they are pipelined through DC1 to DC3) into a buffer of 128 bits.
- Estimate, nothing built: 130 to 200 LUTs and 130 flip-flops in the core, about the same in the wrapper. Gain: evictions of dirty lines and CPUSHA two to three times faster.
