#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# T062f on the VM: fits of the fetch unit alone (syn/fetch_fit.sv: a register at every port) at 8.815 ns.  Needs 14 cores and 32 GB.
#   before   the RTL of main before T062f (syn/gate_t062f/before.patch takes the changes out again)
#   items12  only T062's items 1 and 2: queue written with r_v, a copy of the read pointer (items12.patch)
#   now      with the end of a pair worked out for all places at once, too
# PIPES=1 before and now; PIPES=2 all three, and before and now squeezed into a region that is 85 % full.
# Exit 1 if a fit fails, if `now` has less than T010's +0.3 ns with two pipes or loses more than 0.2 ns with one, or if a log is not clean.
# Results in build/syn/<name>/ and build/gate_t062f.txt.
cd "$(dirname "$0")/.." || exit 1
mkdir -p build
main() {
	rc=0
	for v in before items12; do             # copies of the sources, their results beside the others
		d=build/t062f/$v; mkdir -p $d build/syn && cp -r rtl syn tools $d/ && mkdir -p $d/build && ln -sfn "$PWD/build/syn" $d/build/syn &&
			patch -s -d $d -p1 < syn/gate_t062f/$v.patch || { echo "the patch $v does not fit"; echo "GATE T062f FAIL"; return 1; }
	done
	build/t062f/before/syn/ooc.sh  f_p1_before     fetch_fit 8.815 PIPES=1 &
	syn/ooc.sh                     f_p1_now        fetch_fit 8.815 PIPES=1 &
	build/t062f/before/syn/ooc.sh  f_p2_before     fetch_fit 8.815 PIPES=2 &
	build/t062f/items12/syn/ooc.sh f_p2_items12    fetch_fit 8.815 PIPES=2 &
	syn/ooc.sh                     f_p2_now        fetch_fit 8.815 PIPES=2 &
	DENSE=0.85 build/t062f/before/syn/ooc.sh f_p2_before_d85 fetch_fit 8.815 PIPES=2 &
	DENSE=0.85 syn/ooc.sh          f_p2_now_d85    fetch_fit 8.815 PIPES=2 &
	wait
	wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
	awk -v b="$(wns f_p1_before)" -v n="$(wns f_p1_now)" 'BEGIN {ok = b != "" && n != "" && n >= b - 0.2
		printf "one pipe: WNS %s, before %s (T010: 1.394): %s\n", n, b, ok ? "OK" : "WORSE"; exit !ok}' || rc=1
	awk -v b="$(wns f_p2_before)" -v i="$(wns f_p2_items12)" -v n="$(wns f_p2_now)" 'BEGIN {ok = b != "" && i != "" && n != "" && n >= 0.3
		printf "two pipes: WNS %s, with items 1 and 2 only %s, before %s (T010: 0.200), 0.3 wanted: %s\n", n, i, b, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	for t in f_p1_now f_p2_now; do syn/check_log.sh build/syn/$t/vivado.log || rc=1; done
	for t in f_p1_before f_p1_now f_p2_before f_p2_items12 f_p2_now f_p2_before_d85 f_p2_now_d85; do
		echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
		[ -s build/syn/$t/paths.txt ] || { rc=1; continue; }
		echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
		head -10 build/syn/$t/paths.txt
		echo "-- 400 end points by register: worst slack, how many, from, to"
		sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
			awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -15
	done
	[ $rc = 0 ] && echo "GATE T062f PASS" || echo "GATE T062f FAIL"
	return $rc
}
main 2>&1 | tee build/gate_t062f.txt
exit "${PIPESTATUS[0]}"
