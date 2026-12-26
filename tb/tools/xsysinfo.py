#!/usr/bin/env python3
"""xSysInfo's own Dhrystone (its gcc code) on the core's bench: xsysinfo.py <dhry.bin> <simulator> [+plusarg ...]

dhry.bin: AP68040-pipelined/tb/perf/dhry/build.sh, 20 passes.  Copyback data; the stamps go through a noncachable mirror at $01000000.
Board, 2026-12-26: 616 clocks a pass (one pipe) = 2.23, 581 (two) = 2.37; 82,300 passes a second are 1.00 (a 68060 at 50 MHz).
"""
import os, re, struct, subprocess, sys, tempfile
b = bytearray(open(sys.argv[1], 'rb').read()); b += bytes(0x7100 - len(b))
for a, n in ((0xF1F0, 0xF108), (0xF102, 0xF102)):
    i = 0
    while (i := b.find(struct.pack('>I', a), i)) >= 0: b[i:i + 4] = struct.pack('>I', 0x01000000 + n)
start = b[4:8]; b[4:8] = struct.pack('>I', 0x7000)
s = bytes.fromhex('203c0000c0204e7b0006203c0100c0404e7b10074ef9') + start; b[0x7000:0x7000 + len(s)] = s   # DTT0 copyback, DTT1 the mirror
with tempfile.NamedTemporaryFile('w', suffix='.hex') as f:
    f.write('\n'.join('%04x' % struct.unpack('>H', b[j:j + 2]) for j in range(0, len(b), 2))); f.flush()
    o = subprocess.run([sys.argv[2], '+prog=' + f.name, '+timeout=3000000', *sys.argv[3:]], capture_output=True, text=True).stdout
if 'LOG' in os.environ: open(os.environ['LOG'], 'w').write(o)       # LOG=<file>: for tb/tools/pairs.py, with +pairlog
c = [int(x) for x in re.findall(r'^STAMP .*cycles=(\d+)', o, re.M)]
if len(c) < 2 or not re.search('^PASS', o, re.M): sys.exit('FAILED\n' + o[-300:])
p = c[1] / 20; print('%.1f clocks a pass, xSysInfo about %.2f' % (p, float(os.environ.get('MHZ', 113.44)) * 1e6 / p / 82300))
print(*re.findall(r'^PAIRS.*', o, re.M), sep='\n', end='')
