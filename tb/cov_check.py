#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Points of tb/cov_points.txt that the programs do not hit.

  tb/cov_check.py                                   what the random programs reached: COV=1 tb/run_rand.sh writes build/rand/cov/
  tb/cov_check.py <file or directory> ...           the same, other files of +cov= (tb/cov_tap.sv), a line for each point
  tb/cov_check.py $(cat tb/sets/int_direct.txt)     directed programs, the rows only: from the reference model's trace, for
                                                    tb/run_lock.sh shows that the core commits the same instructions
  -n: also in how many of the files a point is, the rare ones first

Also prints the rows with ucode = 1 that the programs use.  Exit 1 if a point is not hit.
"""
import collections
import functools
import os
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / 'tools'))
from isa import lookup  # noqa: E402

args = [a for a in sys.argv[1:] if a != '-n']
files = [f for a in args or [REPO / 'build/rand/cov'] for p in [Path(a)] for f in (sorted(p.glob('*.txt')) if p.is_dir() else [p])]
TRAPS = ('TRAP', 'ILLEGAL', 'BKPT')                     # rows that always end in an exception
ops, traps, hit = set(), set(), collections.Counter()
if args and not files[0].exists():
	p = subprocess.Popen([REPO / 'ref/run_ref.sh', *args], env={**os.environ, 'TRACE': '1'}, stdout=subprocess.PIPE, text=True)
	for l in p.stdout:
		f = l.split(None, 4)
		if len(f) > 3 and f[3] == 'vec=-1': ops.add(int(f[2], 16))
	if p.wait(): sys.exit('cov_check.py: a program fails on the reference model')
	files, only = [], 'row '
else:
	only = ''
	row = functools.cache(lambda w: lookup(int(w, 16)))
	for f in files:
		seen = set()
		for l in f.read_text().splitlines():
			k, _, v = l.partition(' ')
			if k == 'op': ops.add(int(v, 16))
			if k in ('op', 'opx'):
				e = row(v)
				if e and (k == 'op' or e.name in TRAPS): seen.add('row %s %s.%s' % (e.pat, e.name, e.sz))
			else: seen.add(l)
		hit.update(seen)
rows = [e for e in map(lookup, sorted(ops)) if e]
hit.update({'row %s %s.%s' % (e.pat, e.name, e.sz) for e in rows} - set(hit))
points = [l.strip() for l in open(REPO / 'tb/cov_points.txt') if l.strip() and l[0] != '#' and l.startswith(only)]
if 'pair' not in hit: points = [q for q in points if not q.startswith('pair')]            # one pipe
missing = [q for q in points if q not in hit]
print('ucode = 1 used:', ' '.join(sorted({e.name for e in rows if e.ucode})) or 'none')
for q in missing: print('NOT HIT', q)
if '-n' in sys.argv:
	for q in sorted(points, key=hit.__getitem__)[:60]: print('%5d %s' % (hit[q], q))
print('%d of %d points hit' % (len(points) - len(missing), len(points)))
sys.exit(bool(missing))
