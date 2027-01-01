#!/bin/bash
# The directed programs of tb/asm/ on the core, each in every mode of the memory port; last line ALL PASSED or FAILURES.
# Usage: tb/run_tests.sh [program or pattern ...] [+plusarg ...]
# No program: all but those of dropped.txt.  A pattern (t_ammx*) skips them too; an exact name runs always.
# A program of sets/int_wait.txt is red until the task named there: its runs say WAITS and do not count, unless they pass.
# A plusarg goes to every run.  MODE="<plusargs>": this mode of the memory port only.  JOBS=<n> simulations in parallel (2).  DEFS: see build_sim.sh.  SIM=<simulator>: no build.
set -e
cd "$(dirname "$0")"
plus=() pats=() progs=()
for a; do case $a in +*) plus+=("$a");; *) pats+=("$a");; esac; done
[ ${#pats[@]} = 0 ] && pats=('*')
for p in "${pats[@]}"; do
	n=0
	for f in asm/$p.s; do
		[ -f "$f" ] || continue
		f=$(basename "$f" .s); n=1
		[ "$f" = "$p" ] || ! grep -q "^$f " dropped.txt && progs+=("$f")
	done
	[ $n = 1 ] || { echo "run_tests.sh: no program tb/asm/$p.s" >&2; exit 1; }
done
./build_asm.sh "${progs[@]}"
if [ -z "$SIM" ]; then
	./build_decode.sh | grep -q "DECODE PASS" || { echo "DECODE FAIL"; exit 1; }    # (also runs tools/ucode.py)
	SIM=$(./build_sim.sh)
fi
# t_map and t_screen wait 2**EXT_IDLE clocks some hundred times: always with 12, in a simulator of their own
SIM12=$SIM
[[ $DEFS != *EXT_IDLE=* || $DEFS == *EXT_IDLE=12* || " ${progs[*]} " != *\ t_@(map|screen)\ * ]] || SIM12=$(DEFS=$(sed 's/EXT_IDLE=[0-9]*/EXT_IDLE=12/' <<< "$DEFS") ./build_sim.sh)
export SIM SIM12
MODES=("+wait=0" "+wait=rand" "+wait=rand +noburst +slowack=6" "+wait=1 +snoop=40")
[ -z "$MODE" ] || MODES=("$MODE")
out=$(for p in "${progs[@]}"; do for m in "${MODES[@]}"; do
		[ "$p" = audit_irq_slowlo ] && m="$m +slowlo=40"
		[ "$p" = t_overlap ] && m=${m/ +snoop=40}          # (it counts clocks: a write into its loop costs a fill and a fetch)
		[ "$p" = t_cpushirq ] && m=${m/+wait=rand +noburst +slowack=6/+slowack=15}   # (its limit is for lines that come in one burst)
		echo "$p|$m ${plus[*]}"
	done; done | awk '!seen[$0]++' | xargs -d '\n' -P "${JOBS:-2}" -I{} bash -c '
		p=${1%%|*}; m=${1#*|}
		[[ $p != t_map && $p != t_screen ]] || SIM=$SIM12
		r=$($SIM +prog=build/$p.hex +timeout=20000000 $m 2>&1 | grep -aE "^(PASS|FAIL)" | tail -1)
		printf "%-28s %-34s %s\n" "$p" "$m" "${r:-FAIL (no result)}"' _ {})
out=$(awk 'NR == FNR {if ($1 !~ /^#/) w[$1] = $2; next} $1 in w {if (!sub(/ FAIL /, " WAITS (" w[$1] ") &")) sub(/ PASS /, " FAIL: take it off sets/int_wait.txt:&")} 1' sets/int_wait.txt - <<< "$out")
sort <<< "$out"
if grep -qv " PASS \| WAITS " <<< "$out"; then echo "FAILURES"; exit 1; fi
echo "ALL PASSED"
