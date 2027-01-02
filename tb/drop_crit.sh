#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# drop_crit.sh [PLANT=1] [SEEDS=<n>] "<B2B> <LINE_WB> <SCREEN>" ..: a unit's write drops a line of the data cache in the clock in which a CPUSHP or CPUSHA looks at its set (H02 step C, the critic's).
# tb_extw with a unit that aims its writes, on a copy (build/drop).  Counted for each configuration:
#   page       the bench's "a CPUSH goes on as another": a CPUSHP went on in another page
#   address    a dirty line is pushed to an address that is not the one it was filled from: wrong data in memory.  PLANT=1 plants that (behind a drop in its set a push takes the last fill's tag): it must be found
#   dropped    a dirty line is dropped
#   missing    a CPUSHP or CPUSHA has ended, not cut, and a byte that the CPU had stored before (in the page, or anywhere) is not in memory; left: lines of the page that are still valid, and those of them with dirty blocks
#              PLANT=2: a store into a marked block stays in the cache; then a push in the wrong page must leave some behind
# "- - <SCREEN>": a core before STORE_B2B and LINE_WB
# Environment: P, runs at a time (4); VJ
cd "$(dirname "$0")/.." || exit 1
PLANT=0 SEEDS=120; while [[ $1 == *=* ]]; do declare "$1"; shift; done
D=build/drop$PLANT; mkdir -p $D; cp -r rtl tb tools $D/; cd $D || exit 1
PLANT=$PLANT python3 - <<'P' || exit 1
import os
def sub(p, l):
	t = open(p).read()
	for a, b in l:
		assert a in t, (p, a)
		t = t.replace(a, b, 1)
	open(p, 'w').write(t)
c = [("	assign k_tag = k_end", """	// the critic: what each way was filled from
	logic [31:6] cr_ln [1 << IW][WAYS]; int cr_n = 0, cr_m = 0, cr_k = 0, cr_ka = 0, cr_kv = 0; logic [3:0] cr_q = '0;
	always_ff @(posedge clk) begin
		cr_q <= {cr_q[2:0], dp_go && dp_set == kln[IW+5:6]};
		if (!k_end && !dp_go && filling && dr_done && !dr_err && !fl_kill) for (int w = 0; w < WAYS; w++) if (vic[w]) cr_ln[fl_ln[IW+5:6]][w] <= fl_ln;
		if (ks == K_SEL && kq != '0 && !rst) begin
			if (kop.page && !kop.all && !kop.vic && ks_t != kln[31:IW+6]) cr_m <= cr_m + 1;
			if (ks_d != '0) begin cr_n <= cr_n + 1; if (cr_q != '0) begin if (kop.vic) cr_kv <= cr_kv + 1; else if (kop.all) cr_ka <= cr_ka + 1; else cr_k <= cr_k + 1; end end
		end
		if (ks == K_RD && kn == '0 && !rst) for (int w = 0; w < WAYS; w++) if (kc[w] && cr_ln[kln[IW+5:6]][w] != kln)
			$display("FAIL CRIT %0t: way %0d of set %h was filled from %h and is pushed to %h", $time, w, kln[IW+5:6], {cr_ln[kln[IW+5:6]][w], 6'd0}, {kln, 6'd0});
	end
	final $display("CRIT %0d dirty ways pushed, %0d beside a drop (all %0d, victim %0d); a page's push met a changed tag %0d times", cr_n, cr_k + cr_ka + cr_kv, cr_ka, cr_kv, cr_m);
	assign k_tag = k_end""")]
if os.environ['PLANT'] == '1': c += [("	assign k_tag = k_end", "	logic [2:0] cr_dp = '0; always_ff @(posedge clk) cr_dp <= {cr_dp[1:0], dp_go && dp_set == kln[IW+5:6]};\n	assign k_tag = k_end"), ("kln[31:IW+6] <= ks_t;", "kln[31:IW+6] <= cr_dp != '0 ? fl_ln[31:IW+6] : ks_t;")]
if os.environ['PLANT'] == '2':
	c += [("cb = d1_cb && !mark;", "cb = d1_cb;")]
	import re; f = 'rtl/ap68080_dcache.sv'; x = open(f).read(); x = re.sub(r'\$display\("FAIL: dcache: a copyback store[^;]*; \$finish;', ';', x); open(f, 'w').write(x)
	f = 'tb/unit/tb_extw.sv'; x = open(f).read(); x, n = re.subn(r'begin errors\+\+; (\$display\("FAIL extw seed %0d clock %0d: %08x is dirty in a marked block")', r'if (0) begin \1', x); assert n == 1; open(f, 'w').write(x)
sub('rtl/ap68080_dcache.sv', c)
k = "dut.backend.dcache."
sub('tb/unit/tb_extw.sv', [
("begin errors++; $display(\"FAIL extw seed %0d clock %0d: a CPUSH goes on as another\"", "begin $display(\"PAGE seed %0d clock %0d: a CPUSH goes on as another\""),      # counted, and the run goes on: the dirty lines are the question
("			else if (!run && j.n == 5 && aim < 2)", f"""			else if (!aimed && !run && j.n == 6 && {k}kcm && {k}ks != 0 && {k}kop.page && ({k}kop.all ? (j.d[13:6] - {k}kln[13:6]) inside {{[1:128]}} : {k}kln[31:12] == 20'(j.d >> 12) && {k}kln[11:6] < 6'(j.d >> 6))) begin
				if (({k}kln[13:6] + 8'd1) == 8'(j.d >> 6)) begin aimed <= 1'b1; n_aim <= n_aim + 1; jgap <= $urandom_range(7); end end
			else if (!aimed && !run && j.n == 6 && aim < 1500) aim <= aim + 1;
			else if (!run && j.n == 5 && aim < 2)"""),
("				run <= 1'b1;\n				ext_stb <= 1'b1;", "				aimed <= 1'b0;\n				run <= 1'b1;\n				ext_stb <= 1'b1;"),
("	logic [7:0] sh [1 << AW];", f"""	logic [31:0] rec [$]; typedef struct {{ logic [31:0] a; logic [7:0] v; int t; }} late_t; late_t lat [$]; logic [3:0] lv, ld; int n_end = 0, n_lc = 0, n_ld = 0, n_by = 0; logic pgq = 1'b0; logic [31:12] pg = '0; int ut [int], st_ [int];      // (the last set is cleaned in the clock of pgend); when the unit wrote 16 bytes, when the CPU stored a byte
	generate for (genvar w = 0; w < 4; w++) begin : g_left
		always_ff @(posedge clk) begin
			lv[w] = 1'b0; ld[w] = 1'b0;
			if (pgq) for (int i = 0; i < 64; i++) begin logic [7:0] st; st = {{pg[13:12], 6'(i)}};
				if ({k}g_way[w].tag.mem[st] == {{1'b1, pg[31:14]}}) begin n_lc <= n_lc + 1; lv[w] = 1'b1; if ({k}g_way[w].g_dirty[0].d.mem[st] || {k}g_way[w].g_dirty[1].d.mem[st] || {k}g_way[w].g_dirty[2].d.mem[st] || {k}g_way[w].g_dirty[3].d.mem[st]) n_ld <= n_ld + 1; end
			end
		end
	end endgenerate
	wire pend_ = rst_n && {k}kcm && {k}ks == 5 && !{k}ins && {k}kop.page && {k}kop.push && {k}klast && !{k}kcut, pgend = pend_ && !{k}kop.all;
	always_ff @(posedge clk) begin
		pgq <= pgend; if (pgend) pg <= {k}cm_addr[31:12];
		if (ext_stb) ut[int'(ext_addr[31:4])] = now;
		if (!rst_n) begin rec.delete(); lat.delete(); ut.delete(); st_.delete(); end
		else if ({k}push) for (int l = 0; l < 8; l++) if ({k}push_e.a.be[l] && {k}push_e.a.ln[31:24] == 8'h11) begin rec.push_back({{{k}push_e.a.ln, l < 4 ? {k}push_e.a.ie : {k}push_e.a.io, 3'(l)}}); st_[int'(rec[rec.size() - 1])] = now; if (rec.size() > 400) void'(rec.pop_front()); end
		if (pend_) begin n_end <= n_end + 1; foreach (rec[i]) if ({k}kop.all || rec[i][31:12] == {k}cm_addr[31:12]) lat.push_back('{{rec[i], sh[ph(rec[i])], now + 80}}); end
		while (lat.size() != 0 && lat[0].t <= now) begin
			n_by <= n_by + 1;
			if (!(ut[int'(lat[0].a[31:4])] != 0 && ut[int'(lat[0].a[31:4])] + 60 > st_[int'(lat[0].a)]) && sh[ph(lat[0].a)] == lat[0].v && m[ph(lat[0].a)] != lat[0].v) $display("MISSING seed %0d clock %0d: %08x is %02x in memory, stored was %02x", seed, now, lat[0].a, m[ph(lat[0].a)], lat[0].v);
			void'(lat.pop_front());
		end
	end
	final $display("CRIT %0d pushes ended, %0d bytes looked at; left in the page %0d lines, %0d dirty", n_end, n_by, n_lc, n_ld);
"""
"	logic aimed = 1'b0; int n_aim = 0; final $display(\"CRIT %0d writes aimed\", n_aim);\n	logic [7:0] sh [1 << AW];"),
("		// a job that begins after 2**EXT_IDLE clocks;", """		// the critic: the CPU stores into a page and into other lines of the sets, before and behind the start of a job that writes into the page; the page or the whole cache is pushed meanwhile
		if (!nojob) for (int i = 0; i < 24; i++) begin
			int dir, jr, x, ts;
			dir = a[1][11:0] == 12'hFC0 ? -64 : 64; jr = $urandom_range(40, 4); ts = (int'(a[1]) + dir * jr) >> 6 & 255;
			s = '{k: 1, sz: 2, n: i % 6, m: 0, a: 1, off: 0, d: 0, doff: 0, len: 0};
			repeat (2) begin s.off = dir * $urandom_range(46, 42) + 4 * $urandom_range(15); p.push_back(s); encode(s); end
			s = '{k: 0, sz: 2, n: 5, m: 0, a: 1, off: dir * jr + 8, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s = '{k: 8, sz: 2, n: 0, m: 0, a: 0, off: 64, d: 1, doff: dir * jr + 8, len: 6}; p.push_back(s); encode(s);
			s = '{k: 1, sz: 2, n: i % 6, m: 0, a: 1, off: 0, d: 0, doff: 0, len: 0};
			repeat (4) begin do x = $urandom_range(50, 1); while (x == jr); s.off = dir * x + 4 * $urandom_range(15); p.push_back(s); encode(s); end
			s.a = 5; s.off = ((ts - (int'(a[5]) >> 6)) & 255) * 64 + 16 * $urandom_range(3); p.push_back(s); encode(s);
			s = '{k: 7, sz: 2, n: 0, m: i % 3 == 2 ? 2 : 4, a: 1, off: 0, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s.k = 9; p.push_back(s); encode(s);
			s = '{k: 0, sz: 2, n: i % 6, m: 0, a: 1, off: dir * jr + 8, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
		end
		// a job that begins after 2**EXT_IDLE clocks;""")])
P
export VJ=${VJ:-3}
for c; do set -- $c; M="LONG=1 MAP=1 SCREEN=$3 SOUND=1"; [ "$1" = - ] || M="$M LWB=$2 B2B=$1"
	tb/run_unit.sh extw $M +first=1 +seeds=1 > one.txt 2>&1; V=$(ls build/unit/"$(hostname)"/extw_${M// /_}/Vtb_extw) || { tail -5 one.txt; exit 1; }
	o=out.$1$2$3; mkdir -p $o
	seq 0 $((SEEDS / 10 - 1)) | xargs -P ${P:-4} -I{} sh -c "$V +first=\$((90001 + 10 * {})) +seeds=10 > $o/{}.txt 2>&1; true"
	f=$(seq -f "$o/%g.txt" 0 $((SEEDS / 10 - 1)))
	n() { cat $f | grep -ac "$1"; }; s() { cat $f | grep -ao "$1" | grep -o '[0-9]*' | awk '{s += $1} END {print s + 0}'; }
	echo "B2B=$1 LINE_WB=$2 SCREEN=$3: PASS $(n '^PASS extw') of $((SEEDS / 10)) runs of 10 seeds; $(s 'CRIT [0-9]* writes') writes aimed, $(s 'CRIT [0-9]* dirty') dirty ways pushed, $(s 'pushed, [0-9]* beside') of them up to four clocks behind a drop in their set ($(s '(all [0-9]*') in a CPUSHA, $(s 'victim [0-9]*') victims), $(s 'tag [0-9]* times') met; page $(cat $f | grep -a 'goes on as another' | cut -d' ' -f3 | sort -u | wc -l) seeds, address $(n 'FAIL CRIT'), dropped $(n 'a dirty line is dropped'), missing $(n '^MISSING') of $(s 'ended, [0-9]* bytes') bytes behind $(s 'CRIT [0-9]* pushes') pushes, left $(s 'page [0-9]* lines') lines, $(s 'lines, [0-9]* dirty') dirty; first: $(cat $f | grep -a -m1 '^FAIL' | cut -c1-170) $(cat $f | grep -a -m1 '^PAGE') $(cat $f | grep -a -m2 '^MISSING')"
done
