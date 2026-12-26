# I222 An MMU without translation

Asked by Paul, 26 December 2026. For after the FPU work and SAGA.

- What needs one: WHDLoad's memory protection and its cache modes for each region (T076; today it needs NoMMU and then runs programs with both caches off), Enforcer and MuForce.
- Full MMU: about 2,000 LUTs in the AP68040. Risks here: the clock (p5a has 0.09 ns left), perhaps one more clock for each load, and 16 KB cache ways against 4 or 8 KB pages.
- Light: walk the tables, use only the valid, write protect and cache mode bits, never change an address. Virtual memory and MuFastROM's remapping would not work. Its size is not worked out.
- First: which programs need the real translation, from the list in `doc/ISA.md` section 4.
