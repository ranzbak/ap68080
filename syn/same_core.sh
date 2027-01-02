#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# A new switch is off: is the core what it was?  The core of another checkout and this one side by side on the programs of tb/asm/, every output compared at every clock (syn/sim/ap68080_pair.sv).
# Usage: OLD=<folder with the older rtl/> [XDEFS=<+define+EXT_WRITER=1 ...>] [JOBS=<n>] syn/same_core.sh [program or pattern ...] [+plusarg ...]
#   FAULT='s/...'   sed for rtl/ap68080_dcache.sv of this one, a planted fault: must FAIL
# Verilator only; an old core without a parameter or port of this one gets none.  Last lines: how many clocks were compared, SAME or DIFFERENT.
R=$(cd "$(dirname "$0")/.." && pwd); cd "$R" || exit 1
d=$R/build/same${FAULT:+_fault}; rm -rf "$d"; mkdir -p "$d/new"
cp -r rtl "$d/new/"; [ -z "$FAULT" ] || { sed -i "$FAULT" "$d/new/rtl/ap68080_dcache.sv"; ! cmp -s rtl/ap68080_dcache.sv "$d/new/rtl/ap68080_dcache.sv" || { echo "DIFFERENT: the planted fault has no place"; exit 1; }; }
for f in $(cd "$OLD" && find rtl -name '*.sv' -o -name '*.svh' -o -name '*.v'); do
	b=${f#rtl/}; b=$d/old/$(dirname "$b")/n_$(basename "$b"); mkdir -p "$(dirname "$b")"; sed 's/\bap0\?\(40\|68040\|68080\)/n_&/g' "$OLD/$f" > "$b"
done
o() { for f in $(cd "$OLD" && tools/rtl_files.sh); do f=${f#rtl/}; echo "$d/old/$(dirname "$f")/n_$(basename "$f")"; done; }
n() { for f in $(tools/rtl_files.sh); do echo "$d/new/$f"; done; }
# the pair, with parameters for the old core and without the ports that it does not have
par=$(grep -oE '\.[A-Z0-9_]+\([A-Z0-9_]+\)' syn/sim/ap68080_pair.sv | sort -u | while read -r p; do q=${p#.}; q=${q%%(*}; grep -qE "\b$q\b *=" "$OLD/rtl/ap68080.sv" && echo -n "$p, "; done)
sed "s/n_ap68080 net (/n_ap68080 #(${par%, }) net (/" syn/sim/ap68080_pair.sv > "$d/pair.sv"
grep -q "\bsnd_ok\b" "$OLD/rtl/ap68080.sv" || sed -i '/n_ap68080 #/,/);/s/\.snd_ok(n\.snd_ok), //; s/^\tint bad = 0/\tassign n.snd_ok = 1'"'b0;\n&/" "$d/pair.sv"
grep -q "\bmem_blk\b" "$OLD/rtl/ap68080.sv" || sed -i 's/\.mem_blk(n\.mem_blk), //; s/^\tint bad = 0/\tassign n.mem_blk = 4'"'d0;\n&/" "$d/pair.sv"
grep -q "\bmem_lreq\b" "$OLD/rtl/ap68080.sv" || sed -i 's/\.mem_lreq(n\.mem_lreq), \.mem_wv(n\.mem_wv), //; s/^\tint bad = 0/\tassign n.mem_lreq = 1'"'b0; assign n.mem_wv = 1'b0;\n&/" "$d/pair.sv"
SIM=$(DEFS="+define+NETLIST=same +define+PIPES=${PIPES:-2} $XDEFS ${FAULT:+-DFAULT=1} -Wno-IMPLICIT -Wno-ASCRANGE" INCS="-I$d/new/rtl -I$d/new/rtl/fpu -I$d/old -I$d/old/fpu" VJ=${JOBS:-6} SRCS="$(o) $(n) $d/pair.sv" tb/build_sim.sh) || { echo "DIFFERENT: no simulator"; exit 1; }
SIM=$SIM JOBS=${JOBS:-6} tb/run_tests.sh "$@" > "$d/out.txt"
grep -v " PASS " "$d/out.txt"
awk '{for (i = 1; i <= NF; i++) if ($i ~ /^compared=/) {n++; c += substr($i, 10)}} END {printf "%d runs, %d clocks compared, all outputs at each\n", n, c}' "$d/out.txt"
grep -q "netlist differs\| FAIL " "$d/out.txt" && { echo DIFFERENT; exit 1; }
grep -q " compared=[1-9]" "$d/out.txt" || { echo "DIFFERENT: nothing was compared"; exit 1; }
echo SAME
