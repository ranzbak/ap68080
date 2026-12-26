# I223 Data from chip RAM in the data cache

Asked by Paul, 26 December 2026. Today code from chip RAM is cached, data never (`doc/MEMORY.md` sections 1 and 5): the chipset changes chip RAM by DMA and the data cache does not see it.

- Today's cost, board (older core, xSysInfo): 3.1 MB/s with standard chip slots, 4.4 with fast ones, 16.9 with Turbo chip RAM: about 146, 103 and 27 clocks for a long word (calculated). A hit takes one.
  With Turbo the second-level cache of `sdram_ctrl` answers some reads; `sim/kick/l2.sh` (superproject) measures what they cost with and without it.
- Gain: only for data that is read again while it is in the cache. Writes go through and gain nothing; what the blitter has just made has to be fetched.
- What it takes: chip RAM write-through whatever DTT says; the snoop of `ap68080_snoop.sv` also drops data lines (one chipset write in 16 clocks at most); a fill the chipset writes into is thrown away.
  The data cache's tags need another read port or a copy: 1.5 block RAM for the instruction cache (T022). LUTs not worked out. The risk is the path of the tags, and any chipset write the snoop misses: wrong data, not only slow.
- CIA, custom and autoconfig space stay out. Programs that wait on a chip RAM word for DMA (disk, audio) must see it: test it.
- It would do the job of the SDRAM's second-level cache for chip RAM, which could then lose its storage (I205).
- Needs a switch, default off, and the memory test of the whole machine (`memtest.sh`) with a tooth: the snoop of the data side tied off must fail.
