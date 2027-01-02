#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# verilator --lint-only -Wall on every top in syn/tops.txt; exit 1 on any warning not waived in tb/lint_waivers.vlt.
# A top is a module of rtl/, or the module of syn/<top>.sv, tb/<top>.sv or tb/unit/<top>.sv.
cd "$(dirname "$0")/.."
rc=0
while read -r top gen; do
	[[ -z $top || $top == \#* ]] && continue
	verilator --lint-only -Wall --timing -Irtl -Irtl/fpu -y syn -y tb -y tb/unit --top-module "$top" \
		$([ -n "$gen" ] && printf -- '-G%s ' $gen) tb/lint_waivers.vlt \
		$(tools/rtl_files.sh; ls {syn,tb,tb/unit}/"$top".sv 2>/dev/null) || { echo "LINT FAIL: $top $gen"; rc=1; }
done < syn/tops.txt
[ $rc = 0 ] && echo "LINT PASS"
exit $rc
