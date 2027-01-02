#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Planted faults of the media unit with the 128-bit form (T087): tb/unit/tb_ammx128.sv must find each.  Works on copies (build/ammxv).
# J=<n>: so many at a time (2).  Last line: FAULTS PASS or FAULTS FAIL.
cd "$(dirname "$0")/.." || exit 1
one() {
	IFS='|' read -r name sedx <<< "$1"
	d=build/ammxv/$name; rm -rf "$d"; mkdir -p "$d"; cp -r rtl tb tools "$d/"; f=$d/rtl/ap68080_ammxv.sv
	sed -i "$sedx" "$f"; ! cmp -s "$f" rtl/ap68080_ammxv.sv || { echo "$name: NO PLACE for the fault"; return; }
	r=$("$d/tb/run_unit.sh" ammx128 2>&1 | grep -a "FAIL" | head -1 | cut -c1-170)
	case $r in *"does not build"*) r="NOT FOUND (does not build)";; esac
	echo "$name: ${r:-NOT FOUND}"
}
export -f one
mkdir -p build
tr '\n' '\0' <<'L' | sed -z '/^$/d' | xargs -0 -P "${J:-2}" -I{} bash -c 'n=${1%%|*}; (one "$1"); rm -rf "build/ammxv/${n:?}"' _ {} | tee build/ammxv_faults.log
carry_between_bytes|s/x\[15:8\], !lnk \&\& cin, x/x[15:8], 1'b1, x/
carry_cut_in_word|s/y\[15:8\], lnk || cin, y/y[15:8], cin, y/
limit_sum|s/k\[2\] || (lm \&\& k\[0\])/k[2]/
limit_difference|s/k\[1\] \&\& !lm/k[1]/
lsr1_between_halves|s/up = !shr ? c\[i\] : i == 15 ? 1'b0 : /up = !shr ? c[i] : i % 8 == 7 ? 1'b0 : /
lsl1_between_halves|s/dn = i == 0 ? /dn = i % 8 == 0 ? /
avg_carry_out|s/up = !shr ? c\[i\] :/up = !shr ? 1'b0 :/
v_is_e|s/d2  <= {1'b1, str/d2  <= {1'b0, str/
forward_v_for_e|s/ha = v2 \&\& d2 == ra_n;/ha = v2 \&\& d2[4:0] == ra_n[4:0];/
forward_b_v_for_e|s/hb = v2 \&\& d2 == rb_n;/hb = v2 \&\& d2[4:0] == rb_n[4:0];/
forward_store_v_for_e|s/st_r = v3 \&\& d3 == st_ra/st_r = v3 \&\& d3[4:0] == st_ra[4:0]/
no_forward_low|s/sa_v <= {1'b0, ha \&\& we2\[0\]};/sa_v <= 2'd0;/
sec_takes_operands|s/if (ex_v \&\& !sec) begin/if (ex_v) begin/
odd_d_or_1|s/rd + 5'(sec)/rd | 5'(sec)/
bytes_on_from_late|s/st_be\[i\] = (a\[64 + i\]/st_be[i] = (av[i]/
bytes_on_always|s/mski <= v \&\& sub == AM_MSK \&\& opw\[15\];/mski <= 1'b0;/
bytes_on_any_step|s/mski <= v \&\& sub == AM_MSK \&\& opw\[15\];/mski <= v;/
mula_alpha_kept|s/!sumn || mula ? A_0/!sumn ? A_0/
mula_255|s/a\[32\*k + 24 +: 8\] == 8'hFF;/1'b0;/
packpix_order|s/dn565(b\[127:96\]), dn565(b\[95:64\]), dn565(a\[63:32\]), dn565(a\[31:0\])/dn565(a[63:32]), dn565(a[31:0]), dn565(b[127:96]), dn565(b[95:64])/
pack64_from_a|s/lim(pkq ? b\[64/lim(1'b0 ? b[64/
pack_after_store|s/ \&\& s2 != AM_STL \&\& s2 != AM_MSK) r <=/) r <=/
pack_late|s/st_n = st_pk \&\& v2 \&\& pk2/st_n = 1'b0/
b_reg_as_d_reg|s/wl3 <= wl2 || (we2\[1\] \&\& d2\[5:3\] != 3'd0)/wl3 <= wl2 || we2[1]/
bsel_low_half|s/L_SEL:   lg\[i\] = b\[i\] ? ql\[i\]/L_SEL:   lg[i] = b[i] ? q[i]/
unpackpix_second|s/ual = sec2 ? a\[31:0\]/ual = sec2 ? a[63:32]/
merge_second|s/hsel <= sec \&\& v;/hsel <= 1'b0;/
c2p_halves|s/a\[127 - (8\*(i%16) + i\/16)\]/a[127 - (8*(i%16 ^ 8) + i\/16)]/
p2c_order|s/a\[127 - (16\*(i%8) + i\/8)\]/a[127 - (16*(7 - i%8) + i\/8)]/
mul_sign|s/my\[k\] = !mpa ? 18'(\$signed(a\[16\*k +: 16\]))/my[k] = !mpa ? {2'd0, a[16*k +: 16]}/
mul_word|s/p\[k\]\[31:16\] : pm/p[k][30:15] : pm/
imm_first_half|s/: {q\[63:32\], av};/: {av, av};/
splat_word|s/N_SW:    nib\[k\] <= {3'd3, j\[0\]}/N_SW:    nib[k] <= 4'd7/
splat_memory_from_file|s/opw_n\[5:4\] != 2'd0) sa_l <= 2'd3;/1'b0) sa_l <= 2'd3;/
load_keeps_b|s/zb = v \&\& u.op inside {VO_LD, /zb = v \&\& u.op inside {/
wide_from_memory|s/2'd2: a\[i\] <= ldw\[i\];/2'd2: a[i] <= ldw[i % 64 + 64];/
L
n=$(wc -l < build/ammxv_faults.log); bad=$(grep -c "NOT FOUND\|NO PLACE" build/ammxv_faults.log)
[ "$bad" = 0 ] && [ "$n" -gt 0 ] && echo "FAULTS PASS: $n planted, $n found" || { echo "FAULTS FAIL: $bad of $n"; exit 1; }
