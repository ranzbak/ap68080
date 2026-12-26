# I218 The way of the next line

Found in T074. `vic` in `rtl/ap68080_dcache.sv` moves on by one with every fill, whatever the set. Lines n and n + 256 have the same set, and 256 is a multiple of 4: a stream of fills in sequence puts both
into the same way. So sequential data uses 16 of the 64 KB, and a loop over 17 to 64 KB misses on every line, every time round.

- Measured: `bench_cpusha` stored to 60 KB in sequence and found 256 lines dirty, not 960. One fill more every 16 KB (now in the bench) makes it 960.
- Idea: turn one step more when a fill ends in set 255, or keep the way of each set (2 bits x 256: LUT RAM, about 8 LUTs). The second is what one expects of round robin.
- First: `bench_miss` with a loop over 32 and 48 KB, then mpega, Ink and AIBB on the bench. `vic` is an input of the write enables of the tag and data RAMs: watch that path.
- CPUSHA then has more to write; T074 has made its length harmless for interrupts.
