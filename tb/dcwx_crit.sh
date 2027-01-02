#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# The critic's bench of T087 (tb/unit/tb_dcwx.sv) in all its forms.  tb/dcwx_crit.sh [seeds (10)] [faults];  J=<n> at a time (2).
# "faults": planted ones in place of that, each must be found.  Last line: CRIT PASS or CRIT FAIL.
cd "$(dirname "$0")/.." || exit 1
n=${1:-10}
one() {
	d=$1; shift
	r=$("$d/tb/run_unit.sh" dcwx $* 2>&1 | grep -a "^FAIL\|^PASS\|must be" | head -1 | cut -c1-170); echo "$*: ${r:-no result}"
}
fault() {
	IFS='|' read -r name args sedx <<< "$1"
	d=build/dcwx/$name; rm -rf "$d"; mkdir -p "$d"; cp -r rtl tb tools "$d/"; f=$d/rtl/ap68080_dcache.sv
	sed -i "$sedx" "$f"; ! cmp -s "$f" rtl/ap68080_dcache.sv || { echo "$name: NO PLACE for the fault"; return; }
	for s in 1 2 3 4 5 6; do r=$(one "$d" $args +n=40000 +seed=$s); [[ $r == *PASS* ]] || break; r=NOT\ FOUND; done; echo "$name: $r"; rm -rf "$d"      # (200 MB each)
}
export -f one fault
if [ "$2" = faults ]; then
	tr '\n' '\0' <<'L' | sed -z '/^$/d' | xargs -0 -P "${J:-2}" -I{} bash -c 'fault "$1"' _ {} | tee build/dcwx.log
drop_copy2||s/tag2 (.clk, .we(twe\[g\])/tag2 (.clk, .we(twe[g] \&\& !dp_go)/
drop_copy2_cm||s/tag2 (.clk, .we(twe\[g\])/tag2 (.clk, .we(twe[g] \&\& !k_tag)/
no_fl_kill||s/fl_kill <= !f_go .*/fl_kill <= 1'b0;/
shut_store||s/wire logic st_wr  = dw_pend \&\& !shut/wire logic st_wr  = dw_pend/
shut_send||s/(dw_pend \&\& !shut \&\& !sb\[sr\].loc \&\& hd_ok/(dw_pend \&\& !sb[sr].loc \&\& hd_ok/
regs_unseen||s/wire logic wreg = W16/wire logic wreg = 1'b0/
regs_names||s/bad <= '1; tw <= 1'b1; sw_ <= 1'b1; acc\[8\] <= 1'b1;//
snd_own||s/sl\[i\] <= EXT_SOUND \&\& sbv\[i\]/sl[i] <= EXT_SOUND \&\& sbv[i] \&\& !sb[i].wide/
second_cb|+copper|s/if (EXT_MAP \&\& xrun) hcb <= 1'b0;//
ports_ks||s/raa\[l\] = ld1 || !he.dbl || !dw_pend || shut ?/raa[l] = ld1 || !he.dbl ?/
L
else
	for a in "" "TWO_LN=0" "MAP=0" "SND=0" "PIPES=1" "LWB=0 B2B=0 LONG=0" "LSW=4"; do for m in "+wait=0" "+wait=rand +lno=3" "+slowack=12 +wrack=7 +gap16=5" "+wait=rand +noburst" "+wait=rand +err" "+wait=rand +copper"; do for s in $(seq "$n"); do
		printf '%s\0' "$a $m +n=30000 +seed=$s"; done; done; done | xargs -0 -P "${J:-2}" -I{} bash -c 'one . $1' _ {} | tee build/dcwx.log
fi
if grep -q "FAIL\|NOT FOUND\|NO PLACE\|no result" build/dcwx.log && [ "$2" != faults ] || grep -q "NOT FOUND\|NO PLACE\|no result" build/dcwx.log; then echo "CRIT FAIL"; exit 1; fi
echo "CRIT PASS: $(wc -l < build/dcwx.log) runs"
