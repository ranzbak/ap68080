#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# check_log.sh must fail on each line of bad.txt alone, and pass on good.txt.
cd "$(dirname "$0")" || exit 1
t=$(mktemp); trap 'rm -f "$t"' EXIT
while IFS= read -r l; do
	printf '%s\n' "$l" > "$t"
	../check_log.sh "$t" > /dev/null && { echo "FAIL check_log: passes $l"; exit 1; }
done < bad.txt
../check_log.sh good.txt > /dev/null || { echo "FAIL check_log: good.txt"; exit 1; }
../check_log.sh nosuchfile 2> /dev/null && { echo "FAIL check_log: missing file"; exit 1; }
echo "PASS check_log $(wc -l < bad.txt) messages"
