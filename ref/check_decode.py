#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Legal operation words: the reference model against tools/isa.py (checked against WinUAE's table)."""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import isa  # noqa: E402

subprocess.run(["make", "-s", "-f", "ref/Makefile"], cwd=ROOT, check=True)
got = [int(x) for x in subprocess.run([ROOT / "build/ref/ref_decode"], stdout=subprocess.PIPE, check=True).stdout.split()]
# the table's 68080 rows (T033 adds them to the model)
X080 = {("ADD", "0000011011"), ("CMP", "0100111000"), ("EXTUB", "0100101111"), ("EXTUW", "0100110111"), ("AMMX", "1111111...")}
bad = 0
for op, g in enumerate(got):
    want = isa.lookup(op)
    legal = want is not None and want.name not in ("ILLG", "BKPT") and (want.name, want.pat[:10]) not in X080
    if legal != (g == 0):
        bad += 1
        if bad <= 40:
            print("%04X: isa.py %s, model %s" % (op, want.name if want else "none", g or "runs"))
print("DECODE PASS" if not bad and len(got) == 65536 else "DECODE FAIL: %d words" % bad)
sys.exit(bad != 0)
