// SPDX-License-Identifier: GPL-2.0-or-later
// run_unit.sh must return 0 on this; +fatal: 1 (a program that dies after its PASS line).
module tb_selftest #(parameter int N = 1);
	initial begin
		$display("PASS selftest N=%0d", N);
		if ($test$plusargs("fatal")) $fatal(1, "asked to die");
		$finish;
	end
endmodule
