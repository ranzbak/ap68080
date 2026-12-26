#!/bin/bash
# The table of study/README.md E15: this core's clocks a round beside those of a Vampire V4 and a 68060.
# Usage: tb/run_yardstick.sh [test...]      no test: all of tb/tools/aibb.py, SysInfo, xSysInfo (about 6 minutes on 3 cores)
# The programs are not in this repository.  obj/in/ (or IN=<dir>) holds the images, made once with VASM set:
#   tb/tools/aibb.py <AIBB 6.5 executable> obj/in/aibb;  tb/tools/sysinfo.py <SysInfo 4.4 executable> obj/in/sysinfo.hex
#   obj/in/dhry.bin: tb/tools/xsysinfo.py
# DEFS: the core's options (two pipes, fusing).  J=<n>: runs at once (3).
set -e
cd "$(dirname "$0")/.."
in=${IN:-obj/in}
export DEFS=${DEFS:-+define+PIPES=2 +define+FUSE=1}
sim=${SIM:-$(VJ=${J:-3} tb/build_sim.sh)}
echo "| Test | this core | V4 | core / V4 | 68060/50 | core / 68060 | this core at 113.44 MHz |"
echo "|---|---:|---:|---:|---:|---:|---:|"
tests=("$@")
[ $# -gt 0 ] || mapfile -t tests < <(cd "$in/aibb" && printf '%s\n' *.hex | sed 's/_[0-9]*\.hex$//' | sort -u)
rc=0
printf '%s\n' "${tests[@]}" | xargs -P "${J:-3}" -n 1 python3 tb/tools/aibb.py run "$in/aibb" "$sim" || rc=1
if [ $# -eq 0 ]; then
	python3 tb/tools/sysinfo.py run "$in/sysinfo.hex" "$sim" || rc=1
	python3 tb/tools/xsysinfo.py "$in/dhry.bin" "$sim" || rc=1
fi
exit $rc
