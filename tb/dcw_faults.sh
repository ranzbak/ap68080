#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Planted faults of the 16-byte path of the data cache (T087, LSW=16), and of CPUSH, CINV, resets and the unit's writes beside it: tb/unit/tb_dcw.sv must find each.  Works on copies (build/dcw), each gone with its verdict.  J=<n>: so many at a time (2).
# Last line: FAULTS PASS or FAULTS FAIL.
cd "$(dirname "$0")/.." || exit 1
one() {
	IFS='|' read -r name args sedx <<< "$1"
	d=build/dcw/$name; rm -rf "$d"; mkdir -p "$d"; cp -r rtl tb tools "$d/"; f=$d/rtl/ap68080_dcache.sv
	sed -i "$sedx" "$f"; ! cmp -s "$f" rtl/ap68080_dcache.sv || { echo "$name: NO PLACE for the fault"; return; }
	r=$("$d/tb/run_unit.sh" dcw $args 2>&1 | grep -a "^FAIL" | head -1 | cut -c1-150)
	echo "$name: ${r:-NOT FOUND}"; rm -rf "$d"      # (200 MB each)
}
export -f one
tr '\n' '\0' <<'L' | sed -z '/^$/d' | xargs -0 -P "${J:-2}" -I{} bash -c 'one "$1"' _ {} | tee build/dcw_faults.log
tag_first||s/|| (filling \&\& dr_done));$/);/
pair_lost||s/fp_v \&\& ((fbeat \&\& dr_word\[0\]) || /fp_v \&\& (/
got_early||s/if (W16 \&\& fp_w \&\& fp_a\[0\] \&\& fp_ok) got\[fp_a\[2:1\]\]/if (W16 \&\& fbeat \&\& dr_word[1:0] == 2'd3) got[dr_word[3:2]]/
sent_before_ram||s/assign hd_ok   = .*/assign hd_ok   = !wait_d;/
data_late||s/wire logic wait_d = .*/wire logic wait_d = 1'b0;/
forward_late|+n=150000|s/late \&\& late_i == SW'(i) ? hole : shol\[i\]/shol[i]/
forward_hole||s/hole : shol\[i\]/hole : 1'b0/
forward_hole1||s/? hole : shol/? 1'b0 : shol/
send_hole||s/h_be | {16{!dw_pend}}/'1/
write_hole||s/ \& (one_ || two_ ? be_r : '1);/;/
read_piece||s/dw_pend ? hk : rk/hk/
send_empty||s/assign hd_none = .*/assign hd_none = 1'b0;/
port_lost||s/lost  <= ldw \&\& fp_must;/lost  <= 1'b0;/
second_store||s/ || (x \&\& s.ln == {l.ln\[31:IW+6\], set} \&\& sf <= {2'd0, t2})//
border||s/ \&\& set1 != '0;/;/
drop_one_copy||s/tag2 (.clk, .we(twe\[g\])/tag2 (.clk, .we(twe[g] \&\& !k_tag)/
dirty_one||s/sbk\[i\] <= 4'd1 << push_e.a.t\[5:4\] |/sbk[i] <=/
dirty_hole||s/if (one_ || two_) sbk\[i\] <= bk_r\[two_\]; else //
wide_same_clock||s/ow.all \&\& !push_e.wide)/ow.all)/
two_slots||s/h_a = sr + SW'(sx\[sr\])/h_a = sr/
forward_slot||s/f_a = fi + SW'(sx\[fi\])/f_a = fi/
half_sent||s/assign hd_last = .*/assign hd_last = 1'b1;/
sent_twice||s/pdone <= pdone | (hm/pdone <= (hm/
forward_16||s/ow.all \&\& !push_e.wide) \&\& !m1.w\[1\]/ow.all \&\& !push_e.wide)/
forward_pipe||s/oe.all \&\& me.w == 2'd0/oe.all/
forward_dc3||s/ \&\& m3.w == 2'd0, / , /
read_wrong_half||s/rk\[1\] == 1'(k)/rk[1] != 1'(k)/
held_twice||s/(s2\[s\] \&\& !held\[s\] \&\& raw2\[w\])/(s2[s] \&\& raw2[w])/
cross_unseen||s/cr3 \&\& !h23 ? C_CROSS/1'b0 ? C_CROSS/
rmw_one_pass||s/h23 <= m2.rd \&\& !m2.wr/h23 <= m2.rd/
frame||s/wire logic \[1:0\] fk = .*/wire logic [1:0] fk = 2'd0;/
frame_bus|+err|s/ek <= rk; end/ek <= 2'd0; end/
frame_ma||s/ \&\& !(mw.w != 2'd0 \&\& mw.ea\[1:0\] == 2'd0), !berr/, !berr/
port_a_taken||s/(he.dbl ? ld1 : ldw)/(he.dbl ? 1'b0 : ldw)/
row_wraps||s/2'(h_f\[5:4\] + 2'(h_lt\[l\])), 1'b0}/h_f[5:4], 1'b0}/
regs_unseen|EXT=1|s/wire logic wreg = W16/wire logic wreg = 1'b0/
regs_names|EXT=1|s/bad <= '1; tw <= 1'b1; sw_ <= 1'b1; acc\[8\] <= 1'b1;//
regs_screen|EXT=1|s/(EXT_SCREEN \&\& m2.wr \&\& !m2.part/(1'b0/
cinv_neighbours||s/: ~(4'd1 << knm)/: 4'd0/
cinv_writes||s/if (!kop.push) ks_d \&= .*//
cinv_page_writes||s/ks_d \&= kop.page || kop.all ? 4'd0/ks_d \&= kop.page || kop.all ? 4'hF/
cpush_line_stays||s/assign k_tag = .*/assign k_tag = k_end \&\& kop.all;/
cpush_in_fill||s/else if (filling || (EXT_SOUND/else if (1'b0 || (EXT_SOUND/
cpush_one_block||s/ks <= kl == 2'd3 \&\& ((kd \& (kd - 4'd1)) == '0 || kint) ? K_SEL : K_RD;/ks <= kl == 2'd3 ? K_SEL : K_RD;/;s/if (!kref) begin ks <= K_SEL;/if (!kref) begin kd <= '0; ks <= K_SEL;/;s/if (kq == '0) begin$/if (kq == '0 || (kcm \&\& kc == 4'd8)) begin/
reset_rdone||s/if (rst) begin fp_v <= 1'b0; rdone <= 1'b0; end/if (rst) fp_v <= 1'b0;/
reset_pdone||s/if (rst || pop) pdone/if (pop) pdone/
reset_writes||s/kop <= '{all: 1'b1, page: 1'b1, push: 1'b0, vic: 1'b0, keep: 1'b0}; kln <= '0;/kop <= '{all: 1'b1, page: 1'b1, push: 1'b1, vic: 1'b0, keep: 1'b0}; kln <= '0;/
cut_part||s/if (!mw.hold) begin hold_be <= '0; part_ok <= 1'b0;/if (!mw.hold) begin hold_be <= '0;/
cut_lanes||s/hold_be <= (mw.hold ? hold_be : '0) | mw_s;/hold_be <= hold_be | mw_s;/;s/if (!mw.hold) begin hold_be <= '0;/if (!mw.hold) begin/
half_wrong||s/fdh = qh4 ? push_d : sbd\[fh\]/fdh = qh4 ? push_d : sbd[fl_]/
half_older||s/if (ch\[SW'(int'(sw2) - k)\]) fh /if (ch[SW'(int'(sw2) - k)] \&\& fh == sw2) fh /
half_wb_older||s/fdl = ql4 ? push_d/fdl = ql4 \&\& cl == '0 ? push_d/
half_line_end||s/ \&\& !m1.xline \&\& !m1.part \&\& l4}}/ \&\& l4}}/
half_part||s/\&\& (sa \& ~(ch ^ cl)) == '0;/;/
half_wide_too||s/(sa \& ~(ch ^ cl)) == '0;/(sa \& ~(ch | cl)) == '0;/
half_from_ram||s/if (ql\[l\] ? fwlo : fwh) n1\[l\] = 1'b0;/if (fwlo) n1[l] = 1'b0;/
half_not_here||s/assign fw_all = .*/assign fw_all = fwh;/
cross_way||s/hway <= xs3 ? xway : way3/hway <= way3/
cross_next_one||s/wire logic              xk3 = .*/wire logic xk3 = xs3;/
cross_load_behind||s/px  <= W16 \&\& .*/px <= 1'b0;/
cross_in_fill|+wait=rand +n=200000|s/(!cb \&\& !flx)/!cb/
cross_fill_end|+wait=rand +n=1000000 +seed=1|s/(!cb \&\& !flx)/(!cb \&\& !filling)/
cross_old_mark||s/part_ok <= 1'b0; hx <= 1'b0; part_next/part_ok <= 1'b0; part_next/
cross_half_lost||s/push2 <= st_push \&\& mw.xline;/push2 <= st_push \&\& mw.xline \&\& !filling;/
cross_half_twice||s/ha.sec <= 1'b1; //
cross_code||s/if (v3 \&\& (m3.part || xk3)) hcode/if (v3 \&\& m3.part) hcode/
cross_old_prot||s/else if (replay \&\& xsw) hwp <= 1'b0;//
unit_in_fill|EXT=1|s/fl_kill <= !f_go \&\& (fl_kill || fhit);/fl_kill <= 1'b0;/
unit_line|EXT=1|s/dp\[w\] <= (x1 \&\& cq\[w\] == rc) || /dp[w] <= /
block_serialized||s/m3.blk <= BLOCK_ST \&\& d1_blk/m3.blk <= BLOCK_ST/
block_line||s/mw.a.ln == e_ln \&\& //
block_place||s/ \&\& {1'b0, mw.a.o\[5:3\]} == e_n;/;/
block_offset||s/ \&\& mw.a.o\[2:0\] == 3'd0//
block_half||s/bh\[i\] \&\& !sb\[i\].a.o\[3\]/bh[i]/
block_narrow||s/\&\& mw.w != 2'd0 \&\& mw.blk/\&\& mw.blk/
block_second||s/bk\[sw\] <= !push2 \&\& /bk[sw] <= /
block_in_ram|+n=1000000|s/== 3'd0 \&\& wayw == '0;/== 3'd0;/
block_hole||s/bk\[i\] \&\& !shol\[i\]/bk[i]/
block_hole2||s/!sb\[k\].dbl \&\& !shol\[k\]/!sb[k].dbl/
block_late|+n=1000000|s/ \&\& !(late \&\& late_i == SW'(i));\( *\)$/;/
block_late2||s/ \&\& !(late \&\& late_i == k)));/));/
block_next_any||s/more <= be_\[nx\] \&\& cn\[nx\]/more <= be_[nx]/
block_next_stale|+lgap=4|s/cn\[nx\] \&\& !pop;/cn[nx];/
block_freed_early||s/assign j_pop = jr \&\& hd_last;/assign j_pop = jr \&\& (hm \& (hm - 4'd1) \& ((hm \& (hm - 4'd1)) - 4'd1)) == '0;/
block_pipe||s/assign j_d   = jd\[4\];/assign j_d   = jd[3];/
block_last||s/if (mem_lroom) jl <= j_1;/jl <= j_1;/
block_job_lost||s/if (dw_v \&\& !kv \&\& dw_ln \&\& dw_rdy) jon/if (dw_v \&\& !kv \&\& dw_ln \&\& dw_rdy \&\& !w_end) jon/
block_over_job||s/assign dw_v    = !jon \&\& /assign dw_v    = /
block_refused|+lno=1|s/if (jon \&\& mem_lno) jref <= 1'b1;//
block_begun||s/assign jb    = be_\[sr\] \&\& pdone == '0/assign jb    = be_[sr]/
L
if grep -q "NOT FOUND\|NO PLACE" build/dcw_faults.log; then echo "FAULTS FAIL"; exit 1; fi
echo "FAULTS PASS: $(wc -l < build/dcw_faults.log) found"
