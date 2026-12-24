#!/usr/bin/env python3
"""Build ammxtest.hdf: boots, runs every instruction and logs to a file on
itself; resumes behind a crash.  The same workflow as the 68040 cputest's
build_runlog.py.  Needs amitools (pip install amitools).

  :ammxtest, :data/    the command and its data files
  :RunLog              script, one ammxtest call per instruction:
                         === <insn>      ammxtest's output     === end <insn>
                       in :ammxtest.log.  Each instruction first leaves a
                       marker in :st/, so after a crash and a reboot the run
                       goes on behind it: a "===" line without "=== end".
                       First the list data/all, then data/subset, which holds
                       for the FPGA core only (not on a real 68080): skipped
                       if AMMXTEST:nosubset exists.
  :s/startup-sequence  the same script (shell built-ins only, there is no C:)

Start over: Delete AMMXTEST:st/#? and AMMXTEST:ammxtest.log, reboot.
Read the log back:  python3 -m amitools.tools.xdftool ammxtest.hdf read ammxtest.log out.log

usage: build_hdf.py [OUT.hdf [EXTRA...]]   (EXTRA: programs to run last)
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
VOL = 'AMMXTEST'
LOG = VOL + ':ammxtest.log'


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, 'ammxtest.hdf')
    data = os.path.join(HERE, 'data')
    extra = sys.argv[2:]
    lists = {l: [n.strip() for n in open(os.path.join(data, l)) if n.strip() and n[0] != ';']
             for l in ('all', 'subset')}
    names = lists['all'] + lists['subset']
    jobs = [(n, 'ammxtest >>%s %s' % (LOG, n)) for n in names]
    jobs += [(os.path.basename(e), '%s >>%s' % (os.path.basename(e), LOG)) for e in extra]
    s = ['; every AMMX instruction, one at a time, logged to %s (build_hdf.py)' % LOG,
         'FailAt 1000',
         'If NOT EXISTS %s' % LOG,
         '  Echo >>%s "=== RunLog start: %d instructions"' % (LOG, len(jobs)),
         'Else',
         '  Echo >>%s "=== RunLog resumed (reboot or crash)"' % LOG,
         'EndIf']
    for k, (n, call) in enumerate(jobs):
        if n == lists['subset'][0]:
            s += ['Echo >>%s "=== the rest holds for the FPGA core only, not for a 68080"' % LOG]
        mark = '%s:st/%s' % (VOL, n)
        if n in lists['subset']:
            s += ['If NOT EXISTS %s:nosubset' % VOL]
        s += ['If NOT EXISTS %s' % mark,
              '  Echo >%s ""' % mark,
              '  Echo "[%d/%d] %s"' % (k + 1, len(jobs), n),
              '  Echo >>%s "=== %s"' % (LOG, n),
              '  %s:%s' % (VOL, call),
              '  Echo >>%s "=== end %s"' % (LOG, n),
              'EndIf']
        if n in lists['subset']:
            s += ['EndIf']
    s += ['Echo >>%s "=== RunLog finished"' % LOG,
          'Echo "*N=== RunLog finished. Log: %s ==="' % LOG]
    with tempfile.TemporaryDirectory() as t:
        script = os.path.join(t, 'RunLog')
        open(script, 'w').write('\n'.join(s) + '\n')
        # 80 MB, plain, no partition table: the shape of the cputest HDFs
        cmd = ['-f', out, 'create', 'size=80Mi', '+', 'format', VOL, 'ffs', '+', 'boot', 'install',
               '+', 'write', os.path.join(HERE, 'ammxtest'), 'ammxtest',
               '+', 'write', script, 'RunLog', '+', 'protect', 'RunLog', 'rweds',
               '+', 'makedir', 's', '+', 'write', script, 's/startup-sequence',
               '+', 'makedir', 'st', '+', 'makedir', 'data']
        for f in ['all', 'subset'] + [n + '.dat' for n in names]:
            cmd += ['+', 'write', os.path.join(data, f), 'data/' + f]
        for e in extra:
            cmd += ['+', 'write', e, os.path.basename(e)]
        subprocess.run([sys.executable, '-m', 'amitools.tools.xdftool'] + cmd, check=True)
    print('%s: %d programs' % (out, len(jobs)))


if __name__ == '__main__':
    main()
