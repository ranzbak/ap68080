#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# T010 on the VM: fits of the fetch unit (syn/fetch_fit.sv: ap68080_fetch with a register at every port), then the
# long seed runs.  Results in build/syn/<name>/ and build/gate_t010.txt.
cd "$(dirname "$0")/.." || exit 1
mkdir -p build
{
	syn/ooc.sh fetch_p1 fetch_fit 8.815 PIPES=1 &
	syn/ooc.sh fetch_p2 fetch_fit 8.815 PIPES=2 &
	syn/ooc.sh fetch_p1_73 fetch_fit 7.315 PIPES=1 &               # does it close with the 1.5 ns taken away
	DENSE=0.85 syn/ooc.sh fetch_p1_d85 fetch_fit 8.815 PIPES=1 &
	DENSE=0.85 syn/ooc.sh fetch_p2_d85 fetch_fit 8.815 PIPES=2 &
	wait
	for n in fetch_p1 fetch_p2; do
		syn/check_log.sh build/syn/$n/vivado.log
		grep -E "Slack|Source:|Destination:|Logic Levels|Data Path Delay" build/syn/$n/top20.rpt | head -60
	done
	grep -E "^\|" build/syn/fetch_p1/hier.rpt | cut -c1-140
	export VJ=8
	for g in "PIPES=1" "PIPES=2" "PIPES=2 IC_KB=8 BTC_N=64" "PIPES=1 IC_KB=8 BTC_N=64"; do
		tb/run_unit.sh fetch $g +seeds=2 | tail -1
		for k in 0 1 2 3; do tb/run_unit.sh fetch $g +seeds=100 +seed0=$((1000 + 100 * k)) | tail -1 & done; wait
	done
} 2>&1 | tee build/gate_t010.txt
