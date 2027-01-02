#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# FDIV and FSQRT against the FPU before T067 (one bit a clock), both at once: tb/run_fdiv_old.sh [+n=<operations>] [+seed=<n>]
# OLD=<revision> (31f9f2e).  Without git (the VM) tb/unit/fpu53_sh_old.sv must be there already: PREP=1 only makes it.
cd "$(dirname "$0")/.." || exit 1
o=tb/unit/fpu53_sh_old.sv r=${OLD:-31f9f2e}
if git rev-parse -q --verify "$r" > /dev/null 2>&1; then
	{ git show "$r:rtl/ap68080_fpu.sv"; git show "$r:syn/fpu53_sh.sv"; } |
		sed -E 's/\b(ap68080_fpu_rf|ap68080_fpu|fpu53_sh)\b( *#| *$|$)/\1_old\2/' > $o.new && { cmp -s $o.new $o && rm $o.new || mv $o.new $o; }
fi
[ -s $o ] || { echo "run_fdiv_old.sh: no $o" >&2; exit 1; }
[ -n "$PREP" ] || { python3 tools/fdiv.py check && tb/run_unit.sh fdiv_pair "$@"; }
