#!/bin/bash
# run_blk.sh [legs: rate rnd limit]: the whole core with 16-byte stores in the port bench.  In sim/ap080_port of the MinimigAGA_TC64 tree; its lib/AP68080 needs AMMX128 (a merge of cc-v01b), and lib/AP68080_0 is
# the same with BLOCK_ST=0.  Both with LSW=16, AMMX128=1 in ap68080_pkg.sv (sw.sh).  Here: mkrnd.py, t_blk.s, t_endless.s.  J=<n>: runs at a time (3)
n=$(grep -n '^leg() {' run.sh | cut -d: -f1); head -n $((n - 1)) run.sh > build_p.sh; . ./build_p.sh; set +e
W=$R/rtl/soc/ap68080_minimig.sv; export POST=1 LINE64=1 LINEW=1 B2B=1 LC_ALL=C
synth "$R/rtl/soc/TG68K.vhd" build/tg68k_p7.v "-gz3ram3_size_log2=27 -gddr3_extra_boards=3 -ghonig=1 -gddr_post=1 -gddr_line64=1 -gddr_linew=1"
C0=$C; one_() { C=$1; CORE=$(cd "$C" && for f in $(bash tools/rtl_files.sh); do echo "$C/$f"; done); build $2 build/tg68k_p7.v "$W" && echo "built $2"; }
(one_ $C0 b1) & (one_ ${C0}_0 b0) & wait
asm() { "$VASM" -quiet -Fbin -m68040 -no-opt -I"$C0/tb/asm" -o build/$1.bin $2 && python3 "$C0/tb/bin2hex.py" build/$1.bin build/$1.hex; }
asm t_blk t_blk.s; asm t_endless t_endless.s; asm t_push asm/t_push.s
python3 mkrnd.py rnd_store.py > rnd_blk.py
for s in $(seq ${SEEDS:-12}); do python3 rnd_blk.py $s 6000 $([ $((s % 3)) = 0 ] && echo far) > build/w$s.s; asm w$s build/w$s.s; done
run() { r=$(build/obj_$1/tb +prog=build/$2.hex +turbo=1 "${@:3}" 2>&1); g=FAIL; grep -q "^AP080 PORT: PASS" <<< "$r" && g=PASS
	echo "$* | $g $(grep "^mark\|ERROR\|RULE\|^test\|FAIL" <<< "$r" | head -40 | sed 's/^mark \([0-9]*\): \([0-9]*\) clocks.*/\2/' | paste -sd' ') $(grep 'FIFO\|fences\|blocks written\|held up' <<< "$r" | paste -sd';')"; }; export -f run
many() { xargs -P "${J:-3}" -I{} bash -c 'run {}' | sort; }
for l in ${*:-rate rnd limit}; do echo "== $l"; case $l in
rate) for b in b0 b1; do for a in "" "+scan" "+scan +eng"; do echo "$b t_blk $a"; done; done | many;;
rnd) for s in $(seq ${SEEDS:-12}); do for a in "" "+scan +eng" "+eng +stall +resets=200" "+scan +fence"; do echo "b1 w$s $a +verilator+seed+$s"; done; done | many;;
limit) for b in b0 b1; do for p in t_endless t_push; do for a in "+fence" "+fence +scan" "+fence +scan +eng" "+fence +scan +eng +engfull" "+scan +eng +engfull"; do echo "$b $p $a"; done; done; done | many;;
esac; done
