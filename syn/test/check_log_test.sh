#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# check_log.sh must fail on each line of bad.txt alone, and pass on good.txt.
cd "$(dirname "$0")" || exit 1
t=$(mktemp); trap 'rm -f "$t"' EXIT
while IFS= read -r l; do
	printf '%s\n' "$l" > "$t"
	../check_log.sh "$t" > /dev/null && { echo "FAIL check_log: passes $l"; exit 1; }
done < bad.txt
../check_log.sh good.txt > /dev/null || { echo "FAIL check_log: good.txt"; exit 1; }
# what is waived for one pipe only: clean behind PIPES=1, a fault behind PIPES=2, behind both and behind neither
l1="INFO: [Synth 8-3333] propagating constant 0 across sequential element (exec/\\ex_x_reg[0][lb] )"
one=$'\tParameter PIPES bound to: 32\'sb00000000000000000000000000000001 ' two=$'\tParameter PIPES bound to: 32\'sb00000000000000000000000000000010 '
printf '%s\n' "$one" "$l1" > "$t"; ../check_log.sh "$t" > /dev/null || { echo "FAIL check_log: one pipe"; exit 1; }
for p in "$two" "$one"$'\n'"$two" ""; do
	printf '%s\n' "$p" "$l1" > "$t"; ../check_log.sh "$t" > /dev/null && { echo "FAIL check_log: one pipe's waiver used for: $p"; exit 1; }
done
../check_log.sh nosuchfile 2> /dev/null && { echo "FAIL check_log: missing file"; exit 1; }
echo "PASS check_log $(wc -l < bad.txt) messages"
