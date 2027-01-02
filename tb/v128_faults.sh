#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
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
tex_upper_bits_of_an_e_register|x080|t_v128_tex|s/q.ren\[F1\] = q.rd\[1\]; q.rny/q.ren[F1] = 1'b0; q.rny/
tex_result_lost|x080|t_v128_tex|s/q.wr\[1\] = q.rd\[1\] \&\& !x\[0\];/q.wr[1] = 1'b0;/
tex_y_for_x|dlane|t_v128_tex|s/r.ea1.r = s.w\[2\]\[2:0\]/r.ea1.r = s.w[2][14:12]/
rex_as_tex|v128|t_v128_texflt|s/VO_LD ? C_TEX : C_REX/VO_LD ? C_TEX : C_TEX/
low_half_not_kept_for_a_store|ammxv|t_v128_late|s/v4 <= v3 \&\& wl3/v4 <= 1'b0 \&\& wl3/
bank_in_front_of_a_move|dlane|t_v128_bank|s/ \&\& !r_pre) ;/) ;/
count_over_15|ammxv|t_v128_move|s/a\[95:68\] != 28'd0 || a\[67:64\]/a[67:64]/
count_one_too_many|ammxv|t_v128_move|s/a\[67:64\] > 4'(15 - i)/a[67:64] >= 4'(15 - i)/
zero_bytes_left_out_of_all|ammxv|t_v128_move|s/: opw\[9\] \&\& r\[8/: r[8/
move_writes_a_register|ammxv|t_v128_move|s/{AM_EX1, AM_EXM} \&\& opw\[15\] || sec/{AM_EX1, AM_EXM} || sec/
register_moves_twice|v128|t_v128_move|s/ \&\& op\[2:0\] == w\[2:0\];/ \&\& 1'b0;/
sound_passes_a_wide_store|dcache|t_v128_stw+sndq=1 t_v128_stc+sndq=1|s/sl\[i\] <= EXT_SOUND \&\& sbv\[i\]/& \&\& !sb[i].wide/
second_line_without_its_mark|dcache|t_v128_unit t_path_unit|s/hcb <= m3.cb;/hcb <= 1'b1;/
mask_of_storem_not_waited_for|agen|t_v128_two0 t_v128_two1 t_v128_two2|s/ \&\& (rr.a.wb.r >> 3) == '0 \&\& hv/ \&\& hv/
second_operand_not_waited_for|agen|t_path_two0 t_path_two1|s/bx\[{rr.x\[p\].b_reg\[4\], rr.x\[p\].b_reg\[2:0\]}\])/bx[{rr.x[p].b_reg[4], rr.x[p].b_reg[2:0]}] \&\& !(hv[1] \&\& hr[1] == 6'(rr.x[p].a_reg)))/
pair_of_a_fill_lost|dcache|t_v128_ld t_v128_fill|s/fp_v \&\& ((fbeat \&\& dr_word\[0\]) || /fp_v \&\& (/
list_loads_what_addresses|vlist|t_v128_lflt|s/hold   = ld ? at \& {2'b11, !step_an} : 3'd0;/hold   = 3'd0;/
list_loads_its_base|vlist|t_v128_lflt|s/hold   = ld ? at \& {2'b11, !step_an} : 3'd0;/hold   = ld ? at \& 3'b110 : 3'd0;/
list_loads_its_index|vlist|t_v128_lflt|s/hold   = ld ? at \& {2'b11, !step_an} : 3'd0;/hold   = ld ? at \& {2'b10, !step_an} : 3'd0;/
list_loads_a7|vlist|t_v128_lflt|s/hold   = ld ? at \& {2'b11, !step_an} : 3'd0;/hold   = ld ? at \& {2'b01, !step_an} : 3'd0;/
list_loads_moving_base|vlist|t_v128_lists t_v128_lflt|s/q.drop = t \&\& ld \&\& at\[0\] \&\& step_an;/q.drop = 1'b0;/
list_moves_base_first|iuop|t_v128_lflt|s/m.vl.lt \&\& (pd || pi)/m.vl.off == 8'd0 \&\& (pd || pi)/
list_old_address_copy|issue|t_v128_lists t_v128_lflt t_v128_mix|s/mv_t11: mv_t11 \&\& (mv_act || !AMMX128)/mv_t11: mv_t11/
list_amount_8_bits|agen|t_v128_lists|s/{{21{rr.a.amt_h\[2\]}}, rr.a.amt_h}/{24{rr.a.amt[7]}}/
list_store_not_read_first|iuop|t_v128_lists|s/if (sq.vl.rs) mn.od = t5;/if (sq.vl.rs) mn.od.v = 1'b0;/
splat_reads_v|iuop|t_v128_haz t_v128_ops t_v128_mix|s/assign v_spl = t.kind == VK_SPLAT;/assign v_spl = 1'b0;/
step_opw6_of_form|iuop|t_v128_regs t_v128_ops t_v128_mix|s/mn.opw\[6\] = h.opw\[7\]; //
wide_store_is_8|iuop|t_v128_stc t_v128_ea|s/amt = m.vx \&\& m.msz == 2'd3 ? 8'd16 : /amt = /
list_ends_at_its_base|issue|t_v128_lflt|s/post = uw.last \&\& h.po \&\& !(uw.loop \&\& !mv_one);/post = uw.last \&\& h.po;/
move_one_register_twice|dlane|t_v128_mvflt|s/if (s.mv.one) begin/if (1'b0) begin/
move_source_goes_first|iuop|t_v128_mvflt|s/nu.upd_v = 1'b1; nu.upd_reg = m.rw;$/nu.upd_v = 1'b1; nu.upd_reg = m.opw[15:12] == 4'h1 ? m.bre : m.rw;/
move8_steps_16|iuop|t_v128_mvflt|s/fsz = m.ext1\[1\] ? 8'd16 : 8'd8;/fsz = 8'd16;/
move_bm_as_plain|ammxv|t_v128_move|s/opw\[9\] \&\& r\[8\*i +: 8\] == 8'd0/1'b0/
move_wm_first_byte|ammxv|t_v128_move|s/r\[16\*(i\/2) +: 16\] == 16'hF81F/r[16*(i\/2) +: 8] == 8'h1F/
move_count_bits_31_4|ammxv|t_v128_move|s/a\[95:68\] != 28'd0/a[68]/
move_from_v_is_one_word|predec|t_v128_move|s,_predec_v,_predec,
move_half_register|v128|t_v128_move t_v128_cas|s/(t2.bytes\[3\] \&\& (sm == 3'd0 || dm == 3'd0))/1'b0/
move_count_from_e_as_d|dlane|t_v128_move|s/r.opw\[6\] = s.mv.k\[2\] \&\& w1\[11\];/r.opw[6] = 1'b0;/
move_line_of_masked|iuop|t_v128_mvflt|s/ \&\& !(AMMX128 \&\& m.vx \&\& m.opw\[11:9\] != 3'd0)//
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
