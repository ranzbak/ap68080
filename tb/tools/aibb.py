#!/usr/bin/env python3
"""AIBB 6.5's own test code as bench programs (nothing of AIBB is in this repository).

  aibb.py <AIBB executable> <out dir>            one image per test and loop count
  aibb.py run <out dir> <simulator> [test...]    clocks for each round, and the test's time at MHZ (113.44)

The executable is packed (PowerPacker); its code and data hunks are loaded at fixed addresses.  A library base whose
vectors do nothing stands in for exec, intuition and timer.device; the two DoIO calls around the timed part write the
bench's clock stamp.  Two runs with patched loop counts give the clocks of a round without start-up.  User mode, copyback
data through DTT0, both caches on.  What follows the second stamp is not looked at (FMatrix
ends in the missing system there).
"""
import os, re, struct, subprocess, sys
BASE = {3: 0x10000, 2: 0x40000, 1: 0x4E000, 0: 0x4F800}          # hunk -> address
# test: entry, address and width of the loop limit in the code, two short counts, AIBB's count, A4000-40 in seconds or None
TESTS = {'Sieve': (0xf15c, 0xf1ce, 2, (1, 3), 200), 'Sort': (0xfb6c, 0xfc27, 1, (1, 2), 5), 'Matrix': (0xff90, 0x1020d, 1, (1, 3), 50),
         'IMath': (0x1045c, 0x105b4, 4, (200, 1200), 100000), 'Dhrystone': (0xf638, 0xf8ba, 2, (101, 601), 50000),
         'Savage': (0x10fdc, 0x1103e, 2, (20, 120), 40000), 'FMath': (0x12130, 0x1231a, 2, (100, 1100), 20000),
         'FMatrix': (0x16dc6, 0x170d8, 2, (1, 3), 50), 'CplxTest': (0x1f424, 0x1f8b8, 2, (20, 120), 3000),
         'TranTest': (0x1a6a0, 0x1a988, 2, (5, 25), 8000)}

def unpack(f):
    d = open(f, 'rb').read()
    b = d[d.find(bytes.fromhex('487a01c848e7fffe')):]; eff = b[0x26c:0x270]
    j = d.find(bytes.fromhex('841678c81ffceebf')); d = d[j:j + 95524]
    W = [int.from_bytes(d[i:i + 4], 'big') for i in range(0, len(d), 4)]
    pos = len(W) - 1; skip, n = W[pos] & 255, W[pos] >> 8; out = bytearray(n); o = n; buf = cnt = 0
    if skip: pos -= 1; buf = W[pos] >> skip; cnt = 32 - skip
    def bits(k):
        nonlocal buf, cnt, pos
        v = 0
        for _ in range(k):
            if cnt == 0: pos -= 1; buf = W[pos]; cnt = 32
            v = v << 1 | buf & 1; buf >>= 1; cnt -= 1
        return v
    while o > 0:
        if not bits(1):
            k = 1
            while True:
                x = bits(2); k += x
                if x != 3: break
            for _ in range(k): o -= 1; out[o] = bits(8)
            if o <= 0: break
        x = bits(2); nb = eff[x]; k = x + 2
        if x == 3:
            if not bits(1): nb = 7
            off = bits(nb)
            while True:
                y = bits(3); k += y
                if y != 7: break
        else: off = bits(nb)
        for _ in range(k): o -= 1; out[o] = out[o + off + 1]
    return bytes(out)

def hunks(d):
    p = 0; H = []
    def L():
        nonlocal p
        p += 4; return int.from_bytes(d[p - 4:p], 'big')
    L()
    while L(): pass
    L(); f = L(); l = L(); p += 4 * (l - f + 1)
    while p < len(d):
        t = L() & 0x3fffffff
        if t in (0x3e9, 0x3ea): n = L(); H.append((bytearray(d[p:p + 4 * n]), [])); p += 4 * n
        elif t == 0x3eb: H.append((bytearray(4 * L()), []))
        elif t == 0x3ec:                                          # PowerPacker's delta-coded relocations
            while True:
                p = (p + 1) & ~1; c = int.from_bytes(d[p:p + 2], 'big'); p += 2
                if not c: break
                h = int.from_bytes(d[p:p + 2], 'big'); o = int.from_bytes(d[p + 2:p + 6], 'big'); p += 6; H[-1][1].append((o, h))
                for _ in range(c - 1):
                    x = d[p]; p += 1
                    if not x: x = int.from_bytes(d[p:p + 3], 'big'); p += 3
                    o += 2 * x; H[-1][1].append((o, h))
            p = (p + 3) & ~3
        elif t != 0x3f2: raise SystemExit('unknown hunk %x' % t)
    return H

START = '''	org 0
	dc.l	$DF000,start
	rept	30
	dc.l	vec
	endr
	dc.l	tstamp,tdone
	rept	222
	dc.l	vec
	endr
	org	$1000
start:	move.l	#$00008020,d0
	movec	d0,dtt0
	move.l	#$0000A040,d0
	movec	d0,dtt1
	move.l	#libb,4.w
	move.l	#$50000,heap
	lea	$48000,a4
	move.l	#libb,$5210(a4)
	move.l	#libi,$5220(a4)
	clr.w	-$7ec0(a4)
	move.l	#$E9000,-$478(a4)
	move.l	#$E9000,-$474(a4)
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	$DE000,a0
	move.l	a0,usp
	andi.w	#$DFFF,sr
	jsr	$%x
	trap	#1
tstamp:	nop
	move.w	#1,($F108).l
	nop
	rte
tdone:	move.w	#$600D,($F102).l
	bra	*
vec:	move.w	6(a7),($F100).l
	move.w	#$BAD,($F102).l
	bra	*
doio:	tst.l	flag
	bne.s	.s
	cmp.l	#$%x,(a7)
	bne.s	.n
	st	flag
.s:	trap	#0
.n:	moveq	#0,d0
	rts
alloc:	move.l	heap(pc),d1
	add.l	#31,d0
	and.w	#$FFF0,d0
	add.l	d1,d0
	move.l	d0,heap
	move.l	d1,d0
	rts
none:	moveq	#0,d0
	rts
noni:	move.l	#$E8000,d0
	rts
flag:	dc.l	0
heap:	dc.l	0
	org	$3000
''' + ''.join('\tdc.w $4ef9\n\tdc.l %s\n' % {0x1c8: 'doio', 0xc6: 'alloc'}.get(v, 'none') for v in range(0x4b0, 0, -6)) + \
    'libb:\tdc.l 0\n' + '\tdc.w $4ef9\n\tdc.l noni\n' * 200 + 'libi:\tdc.l 0\n'

def build(exe, out):
    H = hunks(unpack(exe)); code = bytes(H[3][0]); img = bytearray(0x52000); os.makedirs(out, exist_ok=True)
    for h, (b, rel) in enumerate(H):
        for o, k in rel: b[o:o + 4] = ((int.from_bytes(b[o:o + 4], 'big') + BASE[k]) & 0xffffffff).to_bytes(4, 'big')
        img[BASE[h]:BASE[h] + len(b)] = b
    for n, (e, at, w, counts, full) in TESTS.items():
        a = next(x for x in range(e, e + 0x400, 2) if code[x:x + 4] == bytes.fromhex('43ec1abc'))
        ret = BASE[3] + code.index(bytes.fromhex('4eaefe38'), a) + 4
        s, b = os.path.join(out, 'start.s'), os.path.join(out, 'start.bin')
        open(s, 'w').write(START % (BASE[3] + e, ret))
        subprocess.check_call([os.environ.get('VASM', 'vasmm68k_mot'), '-quiet', '-Fbin', '-m68040', '-o', b, s])
        d = bytearray(img); st = open(b, 'rb').read(); d[0:len(st)] = st
        assert int.from_bytes(d[BASE[3] + at:BASE[3] + at + w], 'big') in (full, full & 0xff), n
        for k in counts:
            d[BASE[3] + at:BASE[3] + at + w] = k.to_bytes(w, 'big')
            open(os.path.join(out, '%s_%d.hex' % (n, k)), 'w').write('\n'.join('%04x' % int.from_bytes(d[i:i + 2], 'big') for i in range(0, len(d), 2)))

def run(out, sim, names):
    mhz = float(os.environ.get('MHZ', 113.44)); bad = 0
    for n in names or TESTS:
        _, _, _, counts, full = TESTS[n]; c = []
        for k in counts:
            o = subprocess.run([sim, '+prog=%s/%s_%d.hex' % (out, n, k), '+timeout=40000000'] + os.environ.get('PLUS', '').split(), capture_output=True, text=True).stdout
            s = re.findall(r'^STAMP .*cycles=(\d+)', o, re.M)
            if len(s) != 2: print(n, k, 'FAILED:', [l for l in o.splitlines() if 'FAIL' in l][:1], len(s), 'stamps'); break
            c.append(int(s[1]))
        else:
            r = (c[1] - c[0]) / (counts[1] - counts[0]); t = (c[0] + (full - counts[0]) * r) / mhz / 1e6
            print('%-10s %10.1f clocks a round, %.4f s at %g MHz' % (n, r, t, mhz), flush=True); continue
        bad = 1
    return bad

if __name__ == '__main__':
    if len(sys.argv) < 3: sys.exit(__doc__)
    if sys.argv[1] == 'run': sys.exit(run(sys.argv[2], sys.argv[3], sys.argv[4:]))
    build(sys.argv[1], sys.argv[2])
