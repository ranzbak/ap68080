#!/usr/bin/env python3
"""SysInfo 4.4's own SPEED and MFLOPS loops as one bench program (nothing of SysInfo is in this repository).

  sysinfo.py <SysInfo executable> <out.hex>
  sysinfo.py run <out.hex> <simulator>       clocks for a pass, and SysInfo's figures at MHZ (113.44)

Both loops keep their addresses modulo a cache line.  Changes: they end after a number of passes and not after a number of
vertical blanks.  User mode, copyback data, both caches on.  SysInfo's "Dhrystones" are passes a second of the SPEED loop
(847 instructions), its MIPS are that / 958, its MFLOPS are passes a second of the other loop / 20,010.
"""
import os, re, struct, subprocess, sys
HEAD = '''	org	0
	dc.l	$F000,start
	rept	30
	dc.l	fail
	endr
	dc.l	tstamp,tdone
	rept	222
	dc.l	fail
	endr
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$00008020,d0
	movec	d0,dtt0
	move.l	#$0000A040,d0
	movec	d0,dtt1
	lea	$7000,a0
	move.l	a0,usp
'''
def program():
    s = HEAD + '\tclr.l\t-(sp)\n\tfrestore\t(sp)+\n'      # SysInfo sets no FPU register: they are NaN, as after a reset
    s += '\tandi.w\t#$DFFF,sr\n\tlea\t$480c,a4\n'
    for sub, ns in (('$30a4', (4, 20, 40)), ('$414c', (4, 100, 200))):      # each: warm-up, two counts
        for n in ns: s += '\tmoveq\t#0,d7\n\tmove.l\t#%d,(a4)\n\tjsr\t%s\n\ttrap\t#0\n' % (n, sub)
    return s + '''	trap	#1
fail:	move.w	#$bad0,($f102).l
	bra.s	*
tstamp:	nop
	move.w	#1,($f108).l
	nop
	rte
tdone:	move.w	#$600d,($f102).l
	bra.s	*
'''
def hunk0(path):
    d = open(path, 'rb').read(); p = 0
    def L():
        nonlocal p
        p += 4; return struct.unpack('>I', d[p - 4:p])[0]
    assert L() == 0x3F3
    while L(): pass
    L(); f = L(); l = L(); p += 4 * (l - f + 1); assert L() & 0x3fffffff == 0x3E9
    n = L(); h = bytearray(d[p:p + 4 * n]); p += 4 * n
    return h                       # its relocations point into hunk 0, which is loaded at 0 here

def build(exe, out):
    h = hunk0(exe); assert h[0x30DE:0x30E4] == bytes.fromhex('b4946ec243fa') and h[0x4216:0x421E] == bytes.fromhex('b4946e00ff324e73')
    h[0x30DE:0x30E4] = bytes.fromhex('be946dc24e75')                        # cmp.l (a4),d7 / blt / rts
    h[0x4216:0x421E] = bytes.fromhex('be946d00ff324e75')
    s, b = out + '.s', out + '.bin'; open(s, 'w').write(program())
    subprocess.check_call([os.environ.get('VASM', 'vasmm68k_mot'), '-quiet', '-Fbin', '-m68040', '-o', b, s])
    d = bytearray(0x4810); st = open(b, 'rb').read(); d[:len(st)] = st
    for a, e in ((0x30A4, 0x335C), (0x414C, 0x421E), (0x45C4, 0x45D4)): d[a:e] = h[a:e]
    open(out, 'w').write('\n'.join('%04x' % struct.unpack('>H', d[i:i + 2]) for i in range(0, len(d), 2)))
    os.remove(s); os.remove(b)

def run(hexf, sim):
    mhz = float(os.environ.get('MHZ', 113.44)) * 1e6
    o = subprocess.run([sim, '+prog=' + hexf, '+timeout=2000000'], capture_output=True, text=True).stdout
    c = [int(x) for x in re.findall(r'^STAMP .*cycles=(\d+)', o, re.M)]
    if len(c) != 6 or not re.search('^PASS', o, re.M): print('FAILED\n' + o[-300:]); return 1
    i, f = (c[2] - c[1]) / 20, (c[5] - c[4]) / 100
    print('SPEED  %.1f clocks a pass, %.2f instructions a clock, %.0f "Dhrystones", %.1f MIPS' % (i, 847 / i, mhz / i, mhz / i / 958))
    print('MFLOPS %.1f clocks a pass, %.1f MFLOPS' % (f, mhz / f / 20010)); return 0

if __name__ == '__main__':
    if len(sys.argv) < 3: sys.exit(__doc__)
    sys.exit(run(sys.argv[2], sys.argv[3]) if sys.argv[1] == 'run' else build(sys.argv[1], sys.argv[2]))
