#!/bin/bash
# The directed programs of tb/asm/ on the reference model alone (64-bit FPU, as they expect a 68040).
# Usage: ref/run_ref.sh <program> ... | all        all: every program but those of tb/dropped.txt
# TRACE=1 prints every step.  Last line: REF PASS or REF FAIL.
set -e
cd "$(dirname "$0")/.."
[ $# -gt 0 ] || { echo "usage: ref/run_ref.sh <program> ... | all" >&2; exit 2; }
progs=("$@")
[ "$1" = all ] && progs=($(ls tb/asm/*.s | xargs -n1 basename -s .s | grep -vxFf <(sed 's/[ #].*//' tb/dropped.txt | grep .)))
# With the 68080 extensions switched off ($F2E8 bit 3 = 0) these pass without running a test: they wait for T033.
later=" t_ammx t_ammx2 t_ammxi t_ammxirq t_m16u t_x080 "
mkdir -p build/ref
tb/build_asm.sh "${progs[@]}" > build/ref/asm.log 2>&1 || { cat build/ref/asm.log; exit 1; }
make -s -f ref/Makefile
export TRACE
fail=0 pass=0 empty=0
out=$(printf '%s\n' "${progs[@]}" | xargs -P 2 -I{} bash -c '
	[ $1 = t_skel ] && x=x080      # it has one PADDB
	build/ref/ref_main tb/build/$1.hex $x ${TRACE:+trace} > build/ref/$1.log 2>&1
	echo "$1 $(tail -1 build/ref/$1.log)"' _ {} | sort)
[ -n "$TRACE" ] && for p in "${progs[@]}"; do cat "build/ref/$p.log"; done
while read -r p res; do
	case "$later" in *" $p "*) empty=$((empty + 1)); res="$res [tests nothing without the 68080 extensions]";; *)
		case $res in PASS*) pass=$((pass + 1));; esac;; esac
	case $res in PASS*) ;; *) fail=$((fail + 1));; esac
	printf '%-24s %s\n' "$p" "$res"
done <<< "$out"
echo "$pass passed, $empty empty, $fail failed"
if [ $fail = 0 ]; then echo "REF PASS"; else echo "REF FAIL"; exit 1; fi
