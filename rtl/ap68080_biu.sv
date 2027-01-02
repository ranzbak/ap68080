// SPDX-License-Identifier: GPL-2.0-or-later
// Bus unit: runs one job at a time on the memory port (handshake: doc/MEMORY.md section 5).  Jobs, in this order when
// several wait: a store, a data read (line fill, or single reads), an instruction line.  So a read that is asked for
// when the store buffer is empty sees every store.
//   store, single read   the lanes of acc_t.be as aligned bytes, words and long words, lowest address first
//                        STORE_B2B: the next store is taken in the clock in which one ends (else a clock later), but not behind a bus error
//   line fill            four 16-byte requests, the one with the wanted double word first; long words one by one
//                        when the answer is no burst.  LONG_LINE: a line that is cached is one request, mem_blk = 1111 (doc/MEMORY.md section 5)
//   dirty blocks of a line (LINE_WB, dw_ln)   mem_lreq: the memory says for each block when it has room (mem_lroom), the data cache reads the long words then, one a clock (l_v, l_a), and they
//                        leave here with mem_wv, seven clocks behind their address.  mem_lno: the memory does not do that, nothing has been written
// A bus error ends its beat like an answer; the read's owner sees it with the beat (rd_bad), a write's in w_end's clock.
`default_nettype none
module ap68080_biu
	import ap68080_pkg::acc_t;
#(parameter bit LONG_LINE = ap68080_pkg::LONG_LINE, STORE_B2B = ap68080_pkg::STORE_B2B, LINE_WB = ap68080_pkg::LINE_WB)
(
	input  wire logic         clk, rst,
	input  wire logic         sup,            // supervisor, for the FC of an instruction fetch
	input  wire logic         quiet,          // RESET: start nothing but the stores that wait ...
	output logic              idle,           // ... and nothing is under way
	// data: store
	input  wire logic         dw_pend,        // the data cache still has a store, for the bus or not
	input  wire logic         dw_v,
	input  wire acc_t         dw,
	input  wire logic [31:0]  dw_data,        // lanes 0-3, the same on lanes 4-7
	input  wire logic         dw_ln,          // LINE_WB: with dw_v: the dirty blocks of the line, not this store
	input  wire logic         l_1, l_v, l_e,  // ... one block is left; the address of a long word goes into the data cache; the last one's
	input  wire logic  [3:0]  l_a,            // ... ... that long word of the line
	output logic              w_end, w_bad,   // a store is done; one of its pieces had an error
	output logic [31:0]       w_addr, w_data, // ... its first byte's address; dw_data
	output logic              dw_rdy,
	output logic              dw_busy,        // ... or a write is on the bus
	output logic              dw_bus,         // a write is on the bus
	// data: read, a level until dr_done
	input  wire logic         dr_v, dr_fill,
	input  wire acc_t         dr,
	// instruction line (16 bytes if it may not be cached), a level until if_last
	input  wire logic         if_v,
	input  wire logic [31:4]  if_addr,
	input  wire logic         if_cach,
	output logic              if_last, if_keep, // with if_beat: the last long word; the line is whole and may be kept
	// answers
	output logic              dr_beat, if_beat,
	output logic  [3:0]       rd_word,        // fill: long word of the line
	output logic  [0:7]       rd_be,          // single read: lanes
	output logic [31:0]       rd_data,        // fill: long word; single read: on every lane of its size
	output logic              dr_done, rd_err,
	output logic              rd_bad,         // with dr_beat, if_beat: this one had an error
	// memory port
	output logic              mem_req, mem_write, mem_instr, mem_line, mem_cach,
	output logic  [3:0]       mem_blk,
	output logic  [1:0]       mem_size,
	output logic [31:0]       mem_addr, mem_wdata,
	output logic  [2:0]       mem_fc,
	input  wire logic         mem_ack, mem_burst, mem_berr,
	output logic              mem_lreq, mem_wv,
	input  wire logic         mem_lroom, mem_lno,
	input  wire logic [31:0]  mem_rdata
);
	typedef enum logic [1:0] {B_IDLE, B_PREP, B_REQ, B_DONE} st_t;
	st_t         st;
	acc_t        a;
	logic [31:0] wd;
	logic        wr, fill, ins;
	logic  [3:0] left;                       // fill: long words still to come, less one
	logic  [3:0] word;                       // ... the next one
	logic        one;                        // ... the answer was no burst: ask for one at a time
	logic  [1:0] beat;
	logic        err, fst;                   // fst: a store's first piece

	// the next piece of a.be: from the lowest byte the largest that is aligned and wholly wanted
	logic        bank;
	logic  [0:3] n, pm;
	logic  [1:0] off, psz;
	always_comb begin
		bank = a.be[0:3] == '0 || (a.ie != a.io && a.be[4:7] != '0);     // lanes 4-7 first when 0-3 lie behind them
		n    = bank ? a.be[4:7] : a.be[0:3];
		off  = n[0] ? 2'd0 : n[1] ? 2'd1 : n[2] ? 2'd2 : 2'd3;
		psz  = n == 4'b1111 ? 2'd2 : (!off[0] && n[off | 2'd1]) ? 2'd1 : 2'd0;
		pm   = psz == 2'd2 ? 4'b1111 : psz == 2'd1 ? 4'b1100 >> off : 4'b1000 >> off;
	end
	wire logic [31:0] ww = off == 2'd0 && psz == 2'd1 ? {16'd0, wd[31:16]} : psz != 2'd0 ? wd : {24'd0, wd[{~off, 3'd0} +: 8]};
	wire logic        ack  = mem_req && (mem_ack || mem_berr);
	logic             l64, end_q;            // the request is for the whole line; its next beat is the last (a register: mem_ack comes late)
	assign mem_blk = {4{l64}};
	wire logic        last = !(mem_ack && mem_burst) || (LONG_LINE ? end_q : beat == 2'd3);
	always_ff @(posedge clk)
		if (!LONG_LINE) {l64, end_q} <= '0;
		else if (st == B_PREP) begin l64 <= fill && left == 4'd15; end_q <= 1'b0; end
		else if (ack) end_q <= beat == 2'd2 && (!l64 || left[3:2] == 2'd0);

	logic        wl;                         // this store is the dirty blocks of a line
	logic  [5:0][5:0] ld;                    // its long words between DC1 and here (no reset: it empties while rst is up)
	logic        l_end;
	always_ff @(posedge clk) begin
		ld     <= LINE_WB ? {ld[4:0], {l_v, l_e, l_a}} : '0;
		mem_wv <= LINE_WB && ld[5][5];
		l_end  <= LINE_WB && ld[5][5] && ld[5][4];
		if (rst || !LINE_WB)                                    mem_lreq <= 1'b0;
		else if (st == B_PREP && wl)                            mem_lreq <= 1'b1;
		else if (mem_lno || (mem_lroom && l_1))                 mem_lreq <= 1'b0;
	end

	logic  [0:7] be_q;                       // lanes of the piece on the port
	st_t         now;                        // what `st` does in this clock
	assign dw_rdy = st == B_IDLE || (STORE_B2B && st == B_DONE && wr && !err);
	assign now    = STORE_B2B && dw_v && dw_rdy ? B_IDLE : st;
	assign dw_bus  = st != B_IDLE && wr;
	assign dw_busy = dw_pend || dw_v || dw_bus;
	assign w_end   = st == B_DONE && wr;
	assign w_bad   = err;
	assign w_data  = wd;
	always_ff @(posedge clk) begin
		idle <= quiet && st == B_IDLE && !dw_pend;
		dr_beat <= 1'b0; if_beat <= 1'b0; dr_done <= 1'b0; if_last <= 1'b0;
		if (rst) begin
			st <= B_IDLE; mem_req <= 1'b0;
		end
		else case (now)
			B_IDLE: if (dw_v || (!quiet && ((dr_v && !dr_done) || if_v))) st <= B_PREP;
			B_PREP: begin mem_req <= !(LINE_WB && wl); st <= B_REQ; end
			B_REQ: if (LINE_WB && wl) begin if (mem_lno || l_end) st <= B_DONE; end
			else if (ack) begin
				if (!wr) begin dr_beat <= !ins; if_beat <= ins; if_last <= ins && left == 4'd0; end
				if (last) begin
					mem_req <= 1'b0;
					st <= (fill ? left == 4'd0 : a.be == '0) ? B_DONE : B_PREP;
				end
			end
			B_DONE: begin
				st <= B_IDLE;
				dr_done <= !wr && !ins;
			end
		endcase
		case (now)
			B_IDLE: begin
				wd  <= dw_data; wr <= dw_v; wl <= LINE_WB && dw_v && dw_ln;
				a   <= dw_v ? dw : dr;
				ins <= !dw_v && !(dr_v && !dr_done);
				fill <= !dw_v && (!(dr_v && !dr_done) || dr_fill);
				word <= {dr.io[2:1], 2'b00};
				if (!dw_v && !(dr_v && !dr_done)) begin
					a.ln <= if_addr[31:6]; a.cach <= if_cach;
					word <= {if_addr[5:4], 2'b00};
				end
				left <= dw_v || (dr_v && !dr_done) || if_cach ? 4'd15 : 4'd3; one <= 1'b0; err <= 1'b0; fst <= 1'b1;
			end
			B_PREP: begin
				beat      <= 2'd0;
				mem_write <= wr; mem_instr <= ins; mem_cach <= a.cach;
				mem_fc    <= {ins ? sup : a.su, ins, !ins};
				mem_line  <= fill && !one;
				mem_size  <= fill ? 2'd2 : psz;
				mem_addr  <= fill ? {a.ln, word, 2'b00} : {a.ln, bank ? a.io : a.ie, bank, off};
				mem_wdata <= ww;
				if (fst) w_addr <= {a.ln, bank ? a.io : a.ie, bank, off};
				fst       <= 1'b0;
				be_q      <= bank ? {4'd0, pm} : {pm, 4'd0};
				if (!fill && !(LINE_WB && wl)) a.be <= a.be & ~(bank ? {4'd0, pm} : {pm, 4'd0});
			end
			B_REQ: if (ack) begin
				beat <= beat + 1'b1;
				left <= left - 1'b1;
				word <= word + 1'b1;
				one  <= word[1:0] != 2'd3 && !(mem_ack && mem_burst);
				err  <= err || mem_berr;
			end
			default: ;
		endcase
		if (LINE_WB && wl && st == B_REQ) begin wd <= dw_data; mem_wdata <= ww; mem_addr[5:2] <= ld[5][3:0]; end
		rd_word <= word; rd_be <= be_q; rd_err <= err; rd_bad <= mem_berr;
		if_keep <= a.cach && !err && !mem_berr;
		rd_data <= fill || mem_size == 2'd2 ? mem_rdata : mem_size == 2'd1 ? {2{mem_rdata[15:0]}} : {4{mem_rdata[7:0]}};
	end
endmodule
`default_nettype wire
