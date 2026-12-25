#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Points of tb/cov_points.txt that a set of directed programs does not hit.

  tb/cov_check.py $(cat tb/sets/int_direct.txt)

The instructions come from the reference model's trace of the programs: tb/run_lock.sh shows that the core commits the
same ones.  Also prints the rows with ucode = 1 that the programs use.  Exit 1 if a point is not hit.
"""
import os
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / 'tools'))
from isa import lookup  # noqa: E402

ops = set()
p = subprocess.Popen([REPO / 'ref/run_ref.sh', *sys.argv[1:]], env={**os.environ, 'TRACE': '1'}, stdout=subprocess.PIPE, text=True)
for l in p.stdout:
	f = l.split(None, 4)
	if len(f) > 3 and f[3] == 'vec=-1': ops.add(int(f[2], 16))
if p.wait(): sys.exit('cov_check.py: a program fails on the reference model')
rows = [e for e in map(lookup, sorted(ops)) if e]
hit = {'row %s %s.%s' % (e.pat, e.name, e.sz) for e in rows}
points = [l.strip() for l in open(REPO / 'tb/cov_points.txt') if l.strip() and l[0] != '#']
missing = [q for q in points if q not in hit]
print('ucode = 1 used:', ' '.join(sorted({e.name for e in rows if e.ucode})) or 'none')
for q in missing: print('NOT HIT', q)
print('%d of %d points hit' % (len(points) - len(missing), len(points)))
sys.exit(bool(missing))
