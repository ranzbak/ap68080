#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# The cputest corpus as a long run on the VM (T019), in pieces that a later run, also on another VM, continues.
#
#   mkdir -p obj/fpu && cp -r <superproject>/findings/ap040-pipelined/tests/cputest/fpu/F* obj/fpu/      (once: the FPU groups)
#   mkdir -p obj/corpus && cp -r build/corpus/. obj/corpus/                                              (the results so far)
#   hzsim.sh run $PWD . -- env VASM=/root/tools/vasmm68k_mot JOBS=14 MIN=400 SAMPLE=full bash tb/vm_corpus.sh
#
# JOBS   simulations at a time (6).  MIN  minutes until it stops by itself (60); hzsim.sh brings the results back only then.
# SAMPLE 300:24, or full: every round.  X080, FINT_HW, PIPES, FPU_BANK  the core's options (0, 0, 2, 0).
# SETS   corpus directories (/root/tools/data040 and obj/fpu/*).  ONLY  more options of run_cputest.py ("--group AE").
# Results: build/corpus/<sample>-<options>-<hash of the core, bench and model>/<set>.<piece>.txt, one line for each slice; a slice
# with a line is not run again, and other sources start from the beginning.  Logs of failed slices: logs/ in there, 200 KB of each.
# Last line: CORPUS PASS, CORPUS FAIL, or CORPUS INCOMPLETE <slices left>.  RUN=0: only the summary of what is there.
cd "$(dirname "$0")/.." || exit 1
SAMPLE=${SAMPLE:-300:24} X080=${X080:-0} FINT_HW=${FINT_HW:-0} PIPES=${PIPES:-2} N=${N:-1000}
export DEFS="+define+X080=$X080 +define+FINT_HW=$FINT_HW +define+PIPES=$PIPES +define+FPU_BANK=${FPU_BANK:-0}"
shopt -s nullglob
read -ra only <<< "$ONLY"
sets=(${SETS:-/root/tools/data040 obj/fpu/*})
tag=${SAMPLE/:/_}-x$X080-f$FINT_HW-p$PIPES${FPU_BANK:+-b$FPU_BANK}-$(cat $(tools/rtl_files.sh) rtl/gen/* rtl/*.svh tb/tb_cputest.sv tb/mem_port_model.sv tb/asm/cputest_mon.s \
	ref/*.cpp ref/*.h tools/cputest/*.py | sha1sum | cut -c1-10)
export R=$PWD/build/corpus/$tag W=/var/tmp/corpus-$(basename "$PWD")-$tag ONLY N
export S="--sample $SAMPLE"; [ "$SAMPLE" = full ] && S=
mkdir -p "$R/logs" "$W"
[ -d "obj/corpus/$tag" ] && cp -rn "obj/corpus/$tag/." "$R/"
echo "$tag"
if [ "${RUN:-1}" != 0 ]; then
	tb/build_asm.sh cputest_mon || exit 1
	CPUTEST_SIM=$(VJ=${JOBS:-6} tb/build_sim.sh tb_cputest) || exit 1
	export CPUTEST_SIM
	make -s -j4 -f ref/Makefile build/ref/ref_cputest || exit 1
	export VASM=true                     # every piece "builds" the monitor again: it must not be written while others read it
	# unpack once, for the pieces share the directory; and the names of all slices, to know what is missing
	for s in "${sets[@]}"; do
		n=$(basename "$s"); mkdir -p "$W/$n"
		python3 - "$s" "$W/$n" "${only[@]}" > "$R/$n.slices" <<-'PY' || exit 1
			import argparse, pathlib, sys
			sys.path.insert(0, "tb")
			import run_cputest as r
			ap = argparse.ArgumentParser()
			for o in ("group", "instruction", "slice"): ap.add_argument("--" + o, action="append", default=[])
			a = ap.parse_args(sys.argv[3:]); a.work = pathlib.Path(sys.argv[2]); a.full = True
			print("\n".join("%s--%s--%s" % (i["group"], i["instr"].replace("/", "_"), i["slice"]) for i in r.discover(r.corpus_root(pathlib.Path(sys.argv[1]), a.work), a)))
		PY
	done
	for k in $(seq 0 $((N - 1))); do for s in "${sets[@]}"; do [ "$k" -lt "$(wc -l < "$R/$(basename "$s").slices")" ] && echo "$s $k"; done; done |
	timeout $((${MIN:-60} * 60)) xargs -P "${JOBS:-6}" -L1 bash -O nullglob -c '
		n=$(basename "$0") skip=(); read -ra only <<< "$ONLY"
		for f in "$R/$n".*.txt; do skip+=(--skip-log "$f"); done
		nice -n 19 python3 tb/run_cputest.py "$0" --work "$W/$n" --full $S --shard "$1/$N" --jobs 1 --timeout 20000 "${only[@]}" "${skip[@]}" >> "$R/$n.$1.txt" 2>&1
		for l in $(awk "/^(FAIL|ERROR|TIMEOU)/ && \$2 ~ /--/ {print \$2}" "$R/$n.$1.txt"); do head -c 200000 "$W/$n/logs/$l.log" > "$R/logs/$n--$l.log"; done
		true'
fi
# the last line of a slice counts
left=0 bad=0
for f in "$R"/*.slices; do
	n=$(basename "$f" .slices)
	t=$(cat "$R/$n".*.txt /dev/null | awk '$2 ~ /--/ && $1 ~ /^(PASS|XFAIL|XPASS|EMPTY|FAIL|ERROR|TIMEOU)/ {s[$2] = $0} END {for (i in s) print s[i]}' | grep -Fwf "$f")
	awk -v n="$n" -v all="$(wc -l < "$f")" '{c[$1]++; for (i = 3; i < NF; i++) if ($(i + 1) ~ /^rounds/) r += $i}
		END {printf "%-10s %5d of %5d slices, %d rounds:", n, NR, all, r; for (i in c) printf " %s %d", i, c[i]; print ""}' <<< "$t"
	left=$((left + $(wc -l < "$f") - $(grep -c . <<< "$t")))
	grep -E '^(FAIL|ERROR|TIMEOU)' <<< "$t" > "$W/bad" && { bad=1; cut -c1-300 "$W/bad"; }
	cat "$R/$n".*.txt /dev/null | awk '/^FP rounds/ {c += $3; m += $8; d += $13} END {if (c + m) print "           FP rounds: " c + 0 " by the corpus, " m + 0 " by the model, " d + 0 " mismatches between them (finished pieces)"
		if (m && !c) {print "FAIL: the corpus decided no FP round"; exit 1}}' || bad=1
done
[ $bad = 1 ] && { echo "CORPUS FAIL"; exit 1; }
[ $left = 0 ] || { echo "CORPUS INCOMPLETE $left"; exit 1; }
echo "CORPUS PASS"
