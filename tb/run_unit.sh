#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Build and run one unit bench: tb/run_unit.sh <unit> [+plusarg ...] [NAME=value ...]
#   tb/unit/tb_<unit>.sv    the bench is the top; NAME=value sets its parameters
#   tb/unit/tb_<unit>.cpp   a C++ main; its line "// top: <module>" names the top (class V<module>), a module
#                           of rtl/ or tb/unit/<module>.sv; NAME=value sets its parameters; "// with: <file> ..."
#                           names more C++ files, from the repository's root
# Other modules in tb/unit/ and tb/ are found by file name, and in the folder LIB if it is set.
# Prints the bench's last PASS or FAIL line; exit 1 on FAIL, on no such line, or if the program fails.
# The whole output is in run.log of the build directory. VJ=<n>: compile jobs (2).
set -e
cd "$(dirname "$0")/.."
[ $# -ge 1 ] || { sed -n 3,4p "$0"; exit 1; }
u=$1; shift
gen=() args=()
for a; do case $a in
	+*)  args+=("$a");;
	*=*) gen+=("-G$a");;
	*)   echo "run_unit.sh: $a is neither +plusarg nor NAME=value" >&2; exit 1;;
esac; done
if [ -f "tb/unit/tb_$u.cpp" ]; then
	top=$(sed -n 's|^// top: *\([A-Za-z0-9_]*\).*|\1|p' "tb/unit/tb_$u.cpp" | head -1)
	[ -n "$top" ] || { echo "run_unit.sh: tb/unit/tb_$u.cpp has no line '// top: <module>'" >&2; exit 1; }
	mode=(--cc --exe --build --timing); src="$PWD/tb/unit/tb_$u.cpp"
	[ -f "tb/unit/$top.sv" ] && src="tb/unit/$top.sv $src"
	for f in $(sed -n 's|^// with: *||p' "tb/unit/tb_$u.cpp"); do src="$src $PWD/$f"; mode+=(-CFLAGS -std=c++20); done
else
	top=tb_$u; mode=(--binary --timing); src=tb/unit/tb_$u.sv
fi
# one directory per host: the VM's build/ is copied back here, and its programs need not run on this machine
g=${gen[*]}; g=${g//-G/_}; g=${g//[^A-Za-z0-9_=]/}
d=build/unit/$(hostname)/$u$g
mkdir -p "$d"
(	flock 9     # parallel runs of one bench share the build
	verilator "${mode[@]}" --assert -j "${VJ:-2}" --build-jobs "${VJ:-2}" -O3 -CFLAGS -O2 \
		-Wno-fatal -Werror-PINMISSING -Werror-IMPLICIT -Werror-ALWCOMBORDER \
		--top-module "$top" --Mdir "$d" "${gen[@]}" -Irtl -Irtl/fpu -y tb/unit -y tb ${LIB:+-y "$LIB"} \
		$(tools/rtl_files.sh) $src > "$d/build.log" 2>&1 || { tail -30 "$d/build.log"; echo "FAIL $u: does not build"; exit 1; }
) 9> "$d/lock"
rc=0
log=$(mktemp "$d/run.XXXXXX")
"$d/V$top" "${args[@]}" > "$log" 2>&1 || rc=$?
r=$(grep -aE '^(PASS|FAIL)' "$log" | tail -1) || true
if [ "$rc" != 0 ] || [[ $r != PASS* ]]; then
	tail -30 "$log"
	case $r in FAIL*) echo "$r";; *) echo "FAIL $u: exit code $rc, last result line: ${r:-none}";; esac
	mv "$log" "$d/run.log"; exit 1
fi
mv "$log" "$d/run.log"
echo "$r"
