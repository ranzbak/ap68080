// SPDX-License-Identifier: GPL-2.0-only
// Bus unit: runs one job at a time on the memory port (handshake: doc/MEMORY.md section 5).  Jobs, in this order when
// several wait: a store, a data read (line fill, or single reads), an instruction line.  So a read that is asked for
// when the store buffer is empty sees every store.
//   store, single read   the lanes of acc_t.be as aligned bytes, words and long words, lowest address first
//   line fill            four 16-byte requests, the one with the wanted double word first; long words one by one
//                        when the answer is no burst
// A bus error ends its beat like an answer; the read's owner sees it with the beat (rd_bad), a write's in w_end's clock.
`default_nettype none
module ap68080_biu
	import ap68080_pkg::acc_t;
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
	output logic              w_end, w_bad,   // a store is done; one of its pieces had an error
	output logic [31:0]       w_addr, w_data, // ... its first byte's address; dw_data
	output logic              dw_rdy,
	output logic              dw_busy,        // ... or a write is on the bus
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
	output logic  [1:0]       mem_size,
	output logic [31:0]       mem_addr, mem_wdata,
	output logic  [2:0]       mem_fc,
	input  wire logic         mem_ack, mem_burst, mem_berr,
	input  wire logic [31:0]  mem_rdata
`ifdef H02_EXP
	// EXPERIMENT (T045, H02 of the superproject), simulation only.  +h02rd: a line fill is one request of 16 beats.  dw_blk: these blocks of
	// 16 bytes of dw.ln are written with one request, a long word a beat; the beats' data goes to the memory model past mem_wdata
	, input  wire logic [3:0]        dw_blk
	, input  wire logic [15:0][31:0] dw_lw
	, input  wire logic [0:15]       dw_gbe
	, input  wire logic              dw_gv        // the gather register holds something
	, output logic [0:15]            mem_gbe
	, output logic      [3:0]        mem_blk      // 0: a request as it is without this
	, output logic      [15:0][31:0] mem_lw
`endif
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
`ifdef H02_EXP
	bit   h02rd;
	initial h02rd = $test$plusargs("h02rd") != 0;
	logic [3:0] blk;                         // of the write that runs
	assign mem_gbe = dw_gbe;
	assign mem_lw = dw_lw;                   // (the data cache has two buffers and does not touch the one in use)
	wire logic        last = !(mem_ack && mem_burst) || (mem_blk != '0 ? left == 4'd0 : beat == 2'd3);
`else
	wire logic        last = !(mem_ack && mem_burst) || beat == 2'd3;
`endif

	logic  [0:7] be_q;                       // lanes of the piece on the port
	assign dw_rdy = st == B_IDLE;
`ifdef H02_EXP
	assign dw_busy = dw_pend || dw_gv || dw_v || (st != B_IDLE && wr);
`else
	assign dw_busy = dw_pend || dw_v || (st != B_IDLE && wr);
`endif
	assign w_end   = st == B_DONE && wr;
	assign w_bad   = err;
	assign w_data  = wd;
	always_ff @(posedge clk) begin
		idle <= quiet && st == B_IDLE && !dw_pend;
		dr_beat <= 1'b0; if_beat <= 1'b0; dr_done <= 1'b0; if_last <= 1'b0;
		if (rst) begin
			st <= B_IDLE; mem_req <= 1'b0;
		end
		else case (st)
			B_IDLE: if (dw_v || (!quiet && ((dr_v && !dr_done) || if_v))) st <= B_PREP;
			B_PREP: begin mem_req <= 1'b1; st <= B_REQ; end
			B_REQ: if (ack) begin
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
		case (st)
			B_IDLE: begin
				wd  <= dw_data; wr <= dw_v;
				a   <= dw_v ? dw : dr;
				ins <= !dw_v && !(dr_v && !dr_done);
				fill <= !dw_v && (!(dr_v && !dr_done) || dr_fill);
				word <= {dr.io[2:1], 2'b00};
				if (!dw_v && !(dr_v && !dr_done)) begin
					a.ln <= if_addr[31:6]; a.cach <= if_cach;
					word <= {if_addr[5:4], 2'b00};
				end
				left <= dw_v || (dr_v && !dr_done) || if_cach ? 4'd15 : 4'd3; one <= 1'b0; err <= 1'b0; fst <= 1'b1;
`ifdef H02_EXP
				blk <= dw_v ? dw_blk : 4'd0;
				if (dw_v && dw_blk != '0) begin a.be <= '0; left <= 4'(4 * $countones(dw_blk) - 1); end
`endif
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
				if (!fill) a.be <= a.be & ~(bank ? {4'd0, pm} : {pm, 4'd0});
`ifdef H02_EXP
				mem_blk <= blk != '0 ? blk : h02rd && fill && !one && left == 4'd15 ? 4'hF : 4'd0;
				if (blk != '0) begin mem_line <= 1'b1; mem_size <= 2'd2; mem_addr <= {a.ln, 6'd0}; w_addr <= {a.ln, 6'd0}; end
`endif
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
		rd_word <= word; rd_be <= be_q; rd_err <= err; rd_bad <= mem_berr;
		if_keep <= a.cach && !err && !mem_berr;
		rd_data <= fill || mem_size == 2'd2 ? mem_rdata : mem_size == 2'd1 ? {2{mem_rdata[15:0]}} : {4{mem_rdata[7:0]}};
	end
endmodule
`default_nettype wire
