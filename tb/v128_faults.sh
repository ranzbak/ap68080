#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Planted faults of the 128-bit AMMX and its 16-byte path in the whole core (T087, design section 8.9, path section 11.9): the programs named must find each.
# (Those inside the unit and the cache alone: ammxv_faults.sh, dcw_faults.sh.)  Works on copies (build/v128f).
# Usage: tb/v128_faults.sh [name ...]     DEFS: the core's switches, LSW=16 and AMMX128=1 among them.  J=<n>: so many at a time (2).  PLACES=1: only whether each still has its place.
# Last line: FAULTS PASS or FAULTS FAIL.
cd "$(dirname "$0")/.." || exit 1
export VASM=${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot} PLACES
one() {
	IFS='|' read -r name f progs sedx <<< "$1"
	d=build/v128f/$name; rm -rf "$d"; mkdir -p "$d/tb"; cp -r rtl "$d/"; f=$d/rtl/ap68080_$f.sv
	sed -i "$sedx" "$f"; ! cmp -s "$f" "rtl/${f##*/}" || { echo "$name: NO PLACE for the fault"; return; }
	[ -z "$PLACES" ] || { echo "$name: has its place"; return; }
	cp tb/*.sv tb/*.cpp tb/*.sh tb/*.vlt tb/*.py "$d/tb/" 2> /dev/null; cp -r ref tools "$d/"
	s=$(cd "$d" && tb/build_sim.sh 2> build.log) || { echo "$name: NOT FOUND (does not build)"; return; }
	for p in $progs; do r=$(run "$s" $p); [ -z "$r" ] || { echo "$name: $r"; rm -rf "$d"; return; }; done
	echo "$name: NOT FOUND"
}
# the first failure of a program (program+plusarg), nothing if it passes in both memory modes
run() {
	local p=${2%%+*}
	for m in "+wait=0" "+wait=rand +noburst +slowack=6"; do
		r=$(timeout 300 "$1" +prog=tb/build/$p.hex +timeout=20000000 $m ${2#$p} 2>&1 | grep -aE "^(PASS|FAIL)" | head -1 | cut -c1-120)
		[[ $r == PASS* ]] || { echo "$2 $m: ${r:-no end}"; return; }
	done
}
export -f one run
list=$(grep -v "^$" <<'L'
carry_between_lanes|ammxv|t_v128_ops t_v128_add32|s/x\[15:8\], !lnk \&\& cin, x/x[15:8], 1'b1, x/
lsr1_between_halves|ammxv|t_v128_ops|s/up = !shr ? c\[i\] : i == 15 ? 1'b0 : /up = !shr ? c[i] : i % 8 == 7 ? 1'b0 : /
v_forwarded_for_e|ammxv|t_v128_haz t_v128_mix|s/ha = v2 \&\& d2 == ra_n; hb = v2 \&\& d2 == rb_n;/ha = v2 \&\& d2[4:0] == ra_n[4:0]; hb = v2 \&\& d2[4:0] == rb_n[4:0];/
v_stored_for_e|ammxv|t_v128_haz t_v128_mix|s/st_r = v3 \&\& d3 == st_ra/st_r = v3 \&\& d3[4:0] == st_ra[4:0]/
v_waits_as_e|iuop|t_v128_haz|s/\(am_d = .{v: m.cnd inside {AM_EX1, AM_EXM, AM_BS2, AM_STR, AM_SEC}, r: {\)1'b1/\11'b0/
second_not_waited_for|iuop|t_v128_haz|s/rd + 5'(m.cnd == AM_SEC)/rd/
mask_not_waited_for|iuop|t_v128_haz|s/am_a = '{v: m.cnd inside {AM_BS2, AM_MSK, AM_STH, AM_STR}/am_a = '{v: m.cnd inside {AM_BS2, AM_STH, AM_STR}/
mask_turned|ammxv|t_v128_regs|s/(a\[64 + i\] || !mski)/(a[79 - i] || !mski)/
mula_alpha_kept|ammxv|t_v128_ops|s/!sumn || mula ? A_0/!sumn ? A_0/
list_without_b|vlist|t_v128_lists|s/{f.opw\[7\] \&\& !f.ext1\[7\], /{1'b0, /
packpix_order|ammxv|t_v128_ops t_v128_add32|s/dn565(b\[127:96\]), dn565(b\[95:64\]), dn565(a\[63:32\]), dn565(a\[31:0\])/dn565(a[63:32]), dn565(a[31:0]), dn565(b[127:96]), dn565(b[95:64])/
load_row|dcache|t_v128_ld|s/(lt ? row\[2\] : row\[1\])/row[1]/
second_line_in_first_set|dcache|t_v128_ld|s/assign     set1   = d1.row2\[IW+5:6\]/assign     set1   = d1.ea[IW+5:6]/
second_line_in_first_way|dcache|t_v128_ld|s/(s2\[s\] \&\& !held\[s\] \&\& raw2\[w\])/(s2[s] \&\& !held[s] \&\& raw[w])/
border_of_the_sets|dcache|t_v128_ld|s/m1.xline \&\& set1 != '0;/m1.xline;/
store_through_one_port|dcache|t_v128_stc|s/wea\[w\]\[l\] = st_wr/wea[w][l] = 1'b0/
last_byte_of_store|dcache|t_path_fw t_v128_fw t_path_dist|s/lf <= s.t/lf < s.t/
last_byte_of_load|dcache|t_path_fw t_v128_fw t_path_dist|s/ln \&\& lf <= s.t \&\& sf <= l.t/ln \&\& lf <= s.t \&\& sf < l.t/
data_of_store_late|dcache|t_path_fw t_v128_fw|s/(late \&\& late_i == SW'(i) ? hole : shol\[i\])/shol[i]/
store_before_its_data|dcache|t_v128_stc t_v128_stw|s/wire logic wait_d = .*/wire logic wait_d = 1'b0;/
store_of_wrong_path|commit|t_v128_dist t_v128_irq t_v128_flt|s/st    <= done \&\& ex_st/st    <= (done || lmis || (kill \&\& redir)) \&\& ex_st/
both_lines_at_once|dcache|t_path_rmw|s/h23 <= m2.rd \&\& !m2.wr/h23 <= m2.rd/
chip_register_swapped|dcache|t_v128_io t_path_io|s/h_d\[{2'(hs_\[3:2\] + /h_d[{2'(~hs_[3:2] + /
fault_address|dcache|t_v128_flt t_path_flt|s/wire logic \[1:0\] fk = .*/wire logic [1:0] fk = 2'd0;/
block_before_its_pair|dcache|t_path_fill t_v128_ld|s/if (W16 \&\& fp_w \&\& fp_a\[0\] \&\& fp_ok) got\[fp_a\[2:1\]\]/if (W16 \&\& fbeat \&\& dr_word[1:0] == 2'd3) got[dr_word[3:2]]/
list_of_bn_ends_early|issue|t_v128_lists|s/ \&\& !(uw.loop \&\& !mv_one)//
count_over_15|ammxv|t_v128_move|s/a\[95:68\] != 28'd0 || a\[67:64\]/a[67:64]/
count_one_too_many|ammxv|t_v128_move|s/a\[67:64\] > 4'(15 - i)/a[67:64] >= 4'(15 - i)/
zero_bytes_left_out_of_all|ammxv|t_v128_move|s/: opw\[9\] \&\& r\[8/: r[8/
move_writes_a_register|ammxv|t_v128_move|s/{AM_EX1, AM_EXM} \&\& opw\[15\] || sec/{AM_EX1, AM_EXM} || sec/
register_moves_twice|v128|t_v128_move|s/ \&\& op\[2:0\] == w\[2:0\];/ \&\& 1'b0;/
sound_passes_a_wide_store|dcache|t_v128_stw+sndq=1 t_v128_stc+sndq=1|s/sl\[i\] <= EXT_SOUND \&\& sbv\[i\]/& \&\& !sb[i].wide/
second_line_without_its_mark|dcache|t_v128_unit t_path_unit|s/hway <= way3; hcb <= m3.cb;/hway <= way3; hcb <= 1'b1;/
mask_of_storem_not_waited_for|agen|t_v128_two0 t_v128_two1 t_v128_two2|s/ \&\& (rr.a.wb.r >> 3) == '0 \&\& hv/ \&\& hv/
mask_of_storem64_not_waited_for|agen|t_path_two0 t_path_two1|s/bx\[{rr.x\[p\].b_reg\[4\], rr.x\[p\].b_reg\[2:0\]}\])/& \&\& !(p == 0 \&\& own_am))/; s/(rr.x\[p\].b_src == OS_REG \&\& !rr.x\[p\].b_reg\[3\]/((rr.x[p].b_src == OS_REG \&\& !rr.x[p].b_reg[3]/
pair_of_a_fill_lost|dcache|t_v128_ld t_v128_fill|s/fp_v \&\& ((fbeat \&\& dr_word\[0\]) || /fp_v \&\& (/
L
)
[ $# = 0 ] || list=$(for n; do grep "^$n|" <<< "$list"; done)
mkdir -p build/v128f
if [ -z "$PLACES" ]; then                # without a fault all of them pass
	P=$(cut -d'|' -f3 <<< "$list" | tr ' ' '\n' | sort -u)
	tb/build_asm.sh $(sed "s/+.*//" <<< "$P" | sort -u) && S=$(tb/build_sim.sh) || exit 1
	r=$(xargs -P "${J:-2}" -I{} bash -c 'run "$0" {}' "$S" <<< "$P")
	[ -z "$r" ] || { echo "$r"; echo "FAULTS FAIL: without a fault"; exit 1; }
fi
tr '\n' '\0' <<< "$list" | sed -z '/^$/d' | xargs -0 -P "${J:-2}" -I{} bash -c 'one "$1"' _ {} | tee build/v128f/log
if grep -q "NOT FOUND\|NO PLACE" build/v128f/log; then echo "FAULTS FAIL"; exit 1; fi
echo "FAULTS PASS: $(wc -l < build/v128f/log) faults"
