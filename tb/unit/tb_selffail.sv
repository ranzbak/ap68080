// SPDX-License-Identifier: GPL-2.0-or-later
// run_unit.sh must return 1 on this.
module tb_selffail;
	initial begin
		$display("PASS part one");
		$display("FAIL selffail");
		$finish;
	end
endmodule
