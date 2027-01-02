#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Random programs (tools/rand/gen.py) on the core in lock step with the reference model; at the end memory is compared too.
# Usage: tb/run_rand.sh [first seed] [count] [+plusarg ...] [NAME=value ...], NAME an option of the core (PIPES=1)
# Every seed has its own program, options of the core (X080, FINT_HW) and mode of the memory port, see opts below; a plusarg
# goes to every run, in front of the seed's.  JOBS=<n> (2) at a time.  DEFS="+define+PIPES=1 ...": for every build.
# X=<X080><FINT_HW>: all seeds with these options ("11").  CORE=<directory>: another checkout's rtl/.  GEN="--drop 3,7-9": to gen.py.
# SIM11=<simulator>, SIM00, SIM10, SIM01: no build; if one is given, every one that is needed must be there (or X=).
# COV=1: what every run covered, in build/rand/cov/ (tb/cov_check.py); t_berr too, for a push that fails needs the bench's help.  KEEP=1: the .hex files of passed seeds stay.
# Last line: RAND PASS or RAND FAIL.  build/rand/summary.txt has a line for each seed, build/rand/<seed>.log the end of a failure.
set -e
cd "$(dirname "$0")/.."
first=1 count=200 n=0 plus=()
for a; do case $a in +*) plus+=("$a");; *=*) DEFS="$DEFS +define+$a";; *) if [ $n = 0 ]; then first=$a; else count=$a; fi; n=$((n + 1));; esac; done
export VASM=${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot} GEN COV KEEP X
export D=${D:-build/rand}
mkdir -p "$D/cov"
[ -z "$CORE" ] || export SRCS="$("$CORE/tools/rtl_files.sh" | tr '\n' ' ' | sed "s#rtl/#$CORE/rtl/#g")" INCS="-I$CORE/rtl -I$CORE/rtl/fpu"
given=$SIM11$SIM00$SIM10$SIM01
for x in ${X:-11 00 10 01} ${COV:+11}; do
	v=SIM$x
	[ -n "${!v}$given" ] || printf -v "$v" %s "$(LOCK=1 DEFS="$DEFS +define+X080=${x:0:1} +define+FINT_HW=${x:1}" tb/build_sim.sh)"
	[ -x "${!v}" ] || { echo "RAND FAIL: no simulator $v ${!v}"; exit 1; }
	export "$v"
done
# the seed's options: bits of a hash
opts() {
	local h=$(($1 * 2654435761 >> 8 & 0xFFFFFF))
	x=${X:-$(case $((h % 8)) in 5|6) echo 00;; 7) [ $((h >> 3 & 1)) = 0 ] && echo 10 || echo 01;; *) echo 11;; esac)}
	case $((h >> 4 & 7)) in
		0|1|2) o="+wait=0";; 3|4) o="+wait=rand";; 5) o="+wait=rand +noburst +slowack=6";; 6) o="+wait=1 +snoop=40";; 7) o="+wait=rand +slowack=20 +snoop=15";;
	esac
	[ $((h >> 7 & 1)) = 0 ] || o="$o +irq=rand"
	[ $((h >> 8 & 7)) != 0 ] || o="$o +amiga"
}
one() {
	s=$1; shift
	opts "$s"
	python3 tools/rand/gen.py "$s" 1 "$D" $GEN || { echo "seed $s FAIL: gen.py"; return; }
	sim=SIM$x
	r=$("${!sim}" "+prog=$D/r$s.hex" "$@" $o "+seed=$s" +memcmp ${COV:+"+cov=$D/cov/$s.txt"} +timeout=20000000 2>&1) || true
	if grep -q '^LOCK PASS' <<< "$r" && grep -q '^PASS' <<< "$r"; then
		echo "seed $s X$x $o: $(grep '^LOCK PASS' <<< "$r") $(grep -o 'cycles=.*' <<< "$r")"
		[ -n "$KEEP" ] || rm "$D/r$s.hex"
	else
		tail -60 <<< "$r" > "$D/$s.log"
		echo "seed $s X$x $o: FAIL $(grep -a '^LOCK FAIL\|^FAIL' <<< "$r" | head -1) | $(grep -a -A2 '^LOCK FAIL' <<< "$r" | tail -1 | tr -s ' ')"
	fi
}
export -f opts one
if [ -n "$COV" ]; then
	rm -f "$D"/cov/*.txt
	tb/build_asm.sh t_berr
	"$SIM11" +prog=tb/build/t_berr.hex "+cov=$D/cov/t_berr.txt" | grep -q '^LOCK PASS' || { echo "RAND FAIL: t_berr"; exit 1; }
fi
seq "$first" $((first + count - 1)) | xargs -P "${JOBS:-2}" -I{} bash -c 'one "$@"' _ {} "${plus[@]}" > "$D/summary.txt"
sort -n -k2 -o "$D/summary.txt" "$D/summary.txt"
[ "$count" -gt 20 ] || cat "$D/summary.txt"
grep ' FAIL' "$D/summary.txt" | head -40 || true
awk '/LOCK PASS/ {n++; for (i = 1; i < NF; i++) if ($i == "PASS") k += $(i + 1); split($NF, c, "="); y += c[2]} / FAIL/ {f++}
	END {printf "%d seeds in step, %d failed, %d instructions, %d clocks\n%s\n", n, f, k, y, n && !f && n == '"$count"' ? "RAND PASS" : "RAND FAIL"; exit !(n && !f && n == '"$count"')}' "$D/summary.txt"
