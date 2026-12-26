#!/bin/bash
# The directed programs of tb/asm/ on the reference model alone.
# Usage: ref/run_ref.sh <program> ... | all        all: every program but those of tb/dropped.txt
# TRACE=1 prints every step.  Last line: REF PASS or REF FAIL.  "name+x080": with the 68080 extensions.
set -e
cd "$(dirname "$0")/.."
[ $# -gt 0 ] || { echo "usage: ref/run_ref.sh <program> ... | all" >&2; exit 2; }
progs=("$@")
[ "$1" = all ] && progs=($(ls tb/asm/*.s | xargs -n1 basename -s .s | grep -vxFf <(sed 's/[ #].*//' tb/dropped.txt | grep .)))
# These use the 68080 extensions: they run with them ("name+x080"), then without ($F2E8 bit 3 = 0), where most test nothing.
rows="t_x080_have t_x080_moviw t_x080_perm t_x080_movex t_x080_moveh t_x080_move2 t_x080_clr8 t_x080_touch t_x080_breg t_x080_mac t_accst t_x080_bank t_x080_rnd t_x080_ammx t_x080_ammx2 t_x080_ammx3 t_x080_ammx_trap t_ammx_ops t_ammx_rand "
ext=" t_conf_c7 t_conf_c8 t_conf_c9 t_conf_c10 t_conf_c15 t_conf_c21 t_pcr t_ammx t_ammx2 t_ammxi t_ammxirq t_bccsx t_dbccl t_m16u t_x080 t_fint t_fmove_dn t_fmoverz t_fdbcc_l t_skel t_berr_sweep $rows"
empty=" t_ammx t_ammx2 t_ammxi t_ammxirq t_dbccl t_m16u t_x080 t_fint t_fmove_dn t_fmoverz t_fdbcc_l $rows"
# With them four stop at the first thing the AP68040 has otherwise (doc/VERIFICATION.md 3a), after this many steps.
# Six measure what the model does not have: t_icway the beats of code, t_cache2 and t_cmodes the beats of 64-byte lines, t_dcway a 64 KB data cache, t_region (72) those of a
# device's 16-byte blocks of code, t_overlap clocks.
stops=" t_ammxi+x080:2274023 t_ammxirq+x080:45729 t_m16u+x080:3557 t_x080+x080:3698 t_cache2:42 t_cmodes:32 t_region:16510 t_overlap:1116 t_dcway:24406 t_icway:8388 "
mkdir -p build/ref
tb/build_asm.sh "${progs[@]}" > build/ref/asm.log 2>&1 || { cat build/ref/asm.log; exit 1; }
make -s -f ref/Makefile
export TRACE
fail=0 pass=0 none=0 stop=0
runs=()
for p in "${progs[@]}"; do case "$ext" in *" $p "*) runs+=("$p+x080");; esac; runs+=("$p"); done
out=$(printf '%s\n' "${runs[@]}" | xargs -P 2 -I{} bash -c '
	case $1 in t_fint+x080) x="x080 fint";; *+x080) x=x080;; esac
	build/ref/ref_main tb/build/${1%+x080}.hex $x ${TRACE:+trace} > build/ref/$1.log 2>&1
	echo "$1 $(tail -1 build/ref/$1.log)"' _ {} | sort)
[ -n "$TRACE" ] && for p in "${runs[@]}"; do cat "build/ref/$p.log"; done
while read -r p res; do
	n=${res#*steps=}
	case "$stops" in *" $p:${n%% *} "*) stop=$((stop + 1)); printf '%-24s %s\n' "$p" "stops at a known difference: $res"; continue;; esac
	case "$empty" in *" $p "*) none=$((none + 1)); res="$res [tests nothing without the 68080 extensions]";; *)
		case $res in PASS*) pass=$((pass + 1));; esac;; esac
	case $res in PASS*) ;; *) fail=$((fail + 1));; esac
	printf '%-24s %s\n' "$p" "$res"
done <<< "$out"
echo "$pass passed, $none empty, $stop stop at a known difference, $fail failed"
if [ $fail = 0 ]; then echo "REF PASS"; else echo "REF FAIL"; exit 1; fi
