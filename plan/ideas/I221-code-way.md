# I221 The way of the next line of code

Found in T075. `fl_rr` in `rtl/ap68080_fetch.sv` is one 2-bit counter for all 128 sets of the instruction cache and moves on with every fill, as `vic` of the data cache did (I219). Lines n and n + 128
have the same set and the same way: code in sequence uses 8 of the 32 KB, and a loop body over 8 KB misses on every line.

- On the traces (study E2d): mpega 0.364 misses per 1000 instructions, 0.282 with a turn for each set, which is all it can be: every miss is then a line's first. Ink and Dhrystone: no difference.
- Idea: the same as T075, 2 bits x 128 in LUT RAM (about 8 LUTs), read at `fl_a`'s set and written when a fill starts. `f3_vv` reads the tag of the way `fl_rr` (line 405): look at that path.
- First: a program with a loop of 12 to 32 KB of straight code, second round without a fill.
