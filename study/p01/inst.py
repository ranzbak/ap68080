import sys
p=sys.argv[1]; s=open(p).read()
def r(a,b):
    global s; assert s.count(a)==1,a; s=s.replace(a,b)
r('nrd = 0; nwr = 0; end\n\tif (a == 22\'(32\'hF100','''nrd = 0; nwr = 0; count(); end
	if (a == 22'(32'hF100''')
r("int result = 0, nline = 0","""`define C dut.g_ap040_g_080_cpu
int scandiv = 1; initial void'($value$plusargs("scandiv=%d", scandiv));
int cl = 0, cf = 0, ce = 0, cw = 0, cwt = 0, ccard = 0, clw = 0, clt = 0, cidle = 0, cc = 0, h [5], other = 0, ot = 0, code = 0; bit rq = 0, lrq = 0, got = 0, card = 0, lrun = 0; int lt = 0, lwtail = 0, lleft = 0, n4 = 0;
always @(posedge clk) begin
	rq <= `C.mem_req && !`C.mem_ack; lrq <= `C.mem_lreq;
	if (!`C.mem_req && !`C.mem_lreq && !lrun) cidle++;
	if (`C.mem_req && !`C.mem_write && `C.mem_line) begin
		if (!rq && !got) begin cl++; if (`C.mem_instr) code++; end
		ce++; if (!got) cf++; if (`C.mem_ack) got <= 1;
	end else begin got <= 0; if (`C.mem_req && !`C.mem_write) begin ot++; if (`C.mem_ack) other++; end end
	if (`C.mem_req && `C.mem_write) begin cwt++; if (`C.mem_ack) begin cw++; if (`C.mem_addr[31:24] == 8'h56) ccard++; end end
	if (`C.mem_lreq && !lrq) begin clw++; lleft = 0; n4 = 0; lrun <= 1; end
	if (`C.mem_lroom) begin n4 = n4 + 1; lleft = lleft + 4; end
	if (`C.mem_lreq || lrun) clt++;
	if (`C.mem_wv) lleft = lleft - 1;
	if (lrun && !`C.mem_lreq && lrq == 0 && lleft == 0 && n4 != 0) begin h[n4 > 4 ? 0 : n4]++; n4 = 0; lrun <= 0; end
end
task count();
	$display("   lines read %0d (code %0d), first word after %0d.%0d, all %0d.%0d | other reads %0d, %0d clocks | stores %0d (card %0d), %0d clocks | line writes %0d of 1/2/3/4 blocks %0d %0d %0d %0d, %0d clocks | bus idle %0d",
		cl, code, cf / (cl|1), cf * 10 / (cl|1) % 10, ce / (cl|1), ce * 10 / (cl|1) % 10, other, ot, cw, ccard, cwt, clw, h[1], h[2], h[3], h[4], clt, cidle);
	cl = 0; code = 0; cf = 0; ce = 0; cw = 0; ccard = 0; cwt = 0; clw = 0; clt = 0; cidle = 0; other = 0; ot = 0; foreach (h[i]) h[i] = 0;
endtask
int result = 0, nline = 0""")
r("hc % 8 == 7 && lvl","hc % (8 * scandiv) == 7 && lvl")
open(p,'w').write(s)
