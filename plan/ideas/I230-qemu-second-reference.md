# I230 QEMU as a second reference for random programs

`run_rand.sh` compares the core with our own model, so an instruction that both understand wrongly passes. Run the same random programs on `qemu-system-m68k` (`-cpu m68040`, `m68060`) and compare the address,
registers and SR behind every instruction. Not for AMMX, 68080 additions, FPU precision (D6) or MMU. QEMU has faults of its own: each difference needs the manual as judge, and a list of the known ones.
