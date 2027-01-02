#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Planted faults: every one must be found by the one test that it names (doc/VERIFICATION.md section 4).
# Usage: tools/mutants/run.sh [patch file ...]      no file: all of tools/mutants/.  JOBS=<n> (2) builds and simulations at a time
# A patch file: "fault: <what is wrong>", "test: <command>", then the output of diff -U0.  The command is one of tb/, or
# prog <program> [+plusarg ...]: the program and its own checks, without the lock step.  Each goes into a fresh copy of the tree, on
# the core as it ships (DEFS below), and only its test runs there: it must stop at a check.  The same tests must pass without a fault.
# CAUGHT: both.  SURVIVED: a test is missing.  ERROR: the patch does not fit any more, or the test does not build, gave no result, or fails anyway.
# Last line: MUTANTS PASS or MUTANTS FAIL.  Logs: build/mutants/; the table is table.txt there.
cd "$(dirname "$0")/../.." || exit 1
export VASM=${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot} DEFS="+define+PIPES=2 +define+FUSE=1 $DEFS" VJ=1 JOBS=${JOBS:-2}
unset CORE SRCS INCS SIM MODE
[ $# -gt 0 ] || set -- tools/mutants/*.patch
rm -rf obj/mutants build/mutants
mkdir -p obj/mutants build/mutants

tree() {     # a copy to work in
	mkdir "obj/mutants/$1" && tar c --exclude=build --exclude=__pycache__ rtl tb tools ref sw | tar x -C "obj/mutants/$1"
}
prog() {
	tb/build_asm.sh "$1" && s=$(tb/build_sim.sh) || return
	"$s" "+prog=tb/build/$1.hex" "${@:2}" | grep -v '^- ' | tee "tb/build/$1.out"
	! grep -aq '^FAIL' "tb/build/$1.out" && grep -aq '^PASS' "tb/build/$1.out"
}
field() { sed -n "s/^$1: //p" "$2" | head -1; }
plant() {    # <patch> <copy>: a line that is taken away must be there once, for without context patch looks for it anywhere
	local f l n=0
	f=$(sed -n 's/^--- a\/\([^[:space:]]*\).*/\1/p' "$1")
	[ -f "$2/$f" ] || { echo "no file $f"; return 1; }
	while IFS= read -r l; do
		n=$((n + 1))
		[ "$(grep -cxF -- "$l" "$2/$f")" = 1 ] || { echo "not there once: $l"; return 1; }
	done < <(sed -n '/^@@/,$ s/^-//p' "$1")
	[ $n -gt 0 ] || { echo "takes no line away"; return 1; }
	patch -d "$2" -p1 -F0 -s < "$1"
}
# the first check that failed; nothing if it was no check
check() {
	grep -aE '^LOCK FAIL at|^FAIL|^[a-z0-9_]+ .* FAIL|^  [a-z].* [0-9a-f]+ +[0-9a-f]+( .*)?$' "$1" | grep -avE 'does not build|no result|exit code|WAITS' |
		awk '/^  / {if (d == "") d = $0; next} f == "" {f = $0} END {if (f != "") print f (f ~ /^LOCK/ && d != "" ? ":" d : "")}' | tr -s ' '
}
one() {      # <patch>, or "base": all the tests without a fault, one after the other
	local n log c i=0
	if [ "$1" = base ]; then
		tree base
		sort -u build/mutants/tests.txt | while IFS= read -r t; do
			i=$((i + 1)) log=build/mutants/base_$i.log; echo "$t" > "$log"
			(cd obj/mutants/base && bash -c "$t") >> "$log" 2>&1 < /dev/null && grep -aq '^\(LOCK \)*PASS' "$log" && echo "$t" >> build/mutants/passed.txt
		done
		return
	fi
	n=$(basename "$1" .patch) log=build/mutants/$(basename "$1" .patch).log
	tree "$n"
	if ! plant "$1" "obj/mutants/$n" > "$log" 2>&1; then echo "ERROR the patch does not fit: $(tail -1 "$log")"
	elif (cd "obj/mutants/$n" && bash -c "$(field test "$1")") >> "$log" 2>&1 < /dev/null; then echo "SURVIVED"
	else
		c=$(check "$log")
		[ -n "$c" ] && echo "CAUGHT $c" || echo "ERROR no check failed: $(tail -1 "$log")"
	fi > "build/mutants/$n.res"
	echo "$n: $(cat "build/mutants/$n.res")" >&2
}
export -f tree prog field plant check one
for p; do field test "$p"; done > build/mutants/tests.txt
touch build/mutants/passed.txt
printf '%s\n' base "$@" | xargs -d '\n' -P "$JOBS" -I{} bash -c 'one "$1"' _ {}

ok=0
for p; do
	n=$(basename "$p" .patch) t=$(field test "$p")
	r=$(cat "build/mutants/$n.res")
	grep -qxF -- "$t" build/mutants/passed.txt || r="ERROR the test does not pass without the fault (build/mutants/base_*.log); with it: $r"
	[[ $r == CAUGHT* ]] && ok=$((ok + 1))
	echo "| $n | \`$t\` | $r |"
done > build/mutants/table.txt
cat build/mutants/table.txt
echo "$ok of $# caught"
[ $ok = $# ] && echo "MUTANTS PASS" || { echo "MUTANTS FAIL"; exit 1; }
