#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# mask_crit.sh <folder> [<fault 1..6>]: a copy of rtl/, tb/ and tools/ in which the data cache watches its own pushes (T086c: a way without a valid tag has nothing to write).  The critic's.
# Any bench runs in the copy then.  At the end "CRIT mask: ..."; FAIL and the end if
#   lost   a push clears the dirty bit of a block of a valid line that it has not written since the look at the set
#   skip   (not with +unsafe) a way with dirty blocks is passed over, for its tag is not valid
#   stale  a push chooses a way by a tag or by dirty bits that are not what the RAMs hold for this set now
# Faults, which must be found: 1 the look at the tags a clock early; 2 a push does not wait for a fill; 3 a drop in the same set in the same clock hides a dirty way; 4 (+unsafe) the dirty bits of a way passed over stay;
# 5 a copyback store may go into a line on its way; 6 a reset leaves the dirty bits
cd "$(dirname "$0")/.." || exit 1
D=$1; mkdir -p "$D"; cp -r rtl tb tools "$D/"
PLANT=${2:-0} python3 -I - "$D/rtl/ap68080_dcache.sv" <<'P'
import os, sys
f = sys.argv[1]; t = open(f).read()
def s(a, b):
	global t
	assert t.count(a) == 1, (a, t.count(a)); t = t.replace(a, b)
p = os.environ['PLANT']
if p == '1': s("else if (kn == 3'd3) begin                    // the tags", "else if (kn == 3'd2) begin                    // the tags")
if p == '2': s("else if (filling || (EXT_SOUND && ins && sl != '0))", "else if (EXT_SOUND && ins && sl != '0)")
if p == '3': s("{4{tq[w][TW]}}; ks_t", "{4{tq[w][TW] && !(dp_go && dp_set == kln[IW+5:6])}}; ks_t")
if p == '4': s("kq <= kq & ~ks_w; kc <= ks_w; kd <= ks_d;", "kq <= kq & ~ks_w; kc <= ks_w; kd <= ks_d; for (int w = 0; w < WAYS; w++) if (ks_w[w] && dirty_q[w] != '0 && !tq[w][TW]) kw[w] <= 1'b0;")
if p == '5': s("&& !(fok && d1_cach && !(m2.wr && cb))", "&& !(fok && d1_cach)")
if p == '6': s("else if (kset) begin kw <= '1;", "else if (kset) begin kw <= kop.push ? '1 : '0;")
s("	assign k_tag = k_end", """	logic [WAYS-1:0][3:0] cr_w = '0; logic [WAYS-1:0][TW:0] cr_t; int cr_n = 0, cr_sk = 0, cr_dr = 0, cr_cut = 0, cr_pt = 0, cr_vi = 0, cr_li = 0;
	generate for (genvar cw = 0; cw < WAYS; cw++) begin : g_cr assign cr_t[cw] = g_way[cw].tag.mem[kln[IW+5:6]]; end endgenerate
	logic cr_uns; initial cr_uns = $test$plusargs("unsafe") != 0;
	always @(posedge clk) if (!rst) begin
		if (ks == K_LOOK) cr_w <= '0;
		if (ks == K_WR && kl == 2'd3 && ((dw_ln || kon) ? l_v : dw_rdy)) for (int w = 0; w < WAYS; w++) if (kc[w]) cr_w[w][kb] <= 1'b1;
		if (pop && sb[sr].loc && sb[sr].a.ln[IW+5:6] == kln[IW+5:6]) for (int w = 0; w < WAYS; w++) if (sb[sr].way[w]) begin if (sb[sr].a.be[0:3] != '0) cr_w[w][sb[sr].a.ie[2:1]] <= 1'b0; if (sb[sr].a.be[4:7] != '0) cr_w[w][sb[sr].a.io[2:1]] <= 1'b0; end
		if (ks == K_SEL && kop.push) for (int w = 0; w < WAYS; w++) if (ks_w[w] && dirty_q[w] != '0) begin
			cr_n++; if (kop.vic) cr_vi++; if (!kop.all && !kop.vic) cr_li++;
			if (dp_go && dp_set == kln[IW+5:6]) cr_dr++;
			if (!tq[w][TW]) begin cr_sk++; if (!cr_uns) begin $display("FAIL: crit: skip: set %h way %0d has dirty blocks %b and no valid tag", kln[IW+5:6], w, dirty_q[w]); $finish; end end
			if (!cr_uns && (tq[w] != cr_t[w] || dirty_q[w] != dirty[w])) begin $display("FAIL: crit: stale: set %h way %0d tag %h is %h, dirty %b is %b", kln[IW+5:6], w, tq[w], cr_t[w], dirty_q[w], dirty[w]); $finish; end
		end
		if (k_end && kcut) cr_cut++;
		if (ks == K_PART) cr_pt++;
		if (k_end && kop.push) for (int w = 0; w < WAYS; w++) for (int b = 0; b < 4; b++) if (dirty[w][b] && (kw[w] || (kcut && kc[w] && !kd[b])) && !cr_w[w][b] && cr_t[w][TW]) begin
			$display("FAIL: crit: lost: set %h way %0d block %0d of %h is clean and was not written (ks %0d kw %b kc %b kcut %b)", kln[IW+5:6], w, b, cr_t[w][TW-1:0], ks, kw, kc, kcut); $finish; end
	end
	final $display("CRIT mask: %0d chosen %0d victims %0d line_or_page %0d beside_a_drop %0d skipped %0d cut %0d parts", cr_n, cr_vi, cr_li, cr_dr, cr_sk, cr_cut, cr_pt);
	assign k_tag = k_end""")
open(f, 'w').write(t)
P
