#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The critic's of the merged cache (T087): FPU stores over a line's end, which wait in EX for their conversion, with the lines here, pushed out or asked for just before.
Read back through the cache and from memory.   gen_fpx.py [SEED (5)] > tb/asm/t_fpx.s     Logged at a failure: case, place.  Finds "xse <= xs3" without "if (!ex_w)" in ap68080_dcache.sv."""
import random, sys
R = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 5)
print('''; FPU stores over a line's end that wait in EX for their conversion: written by tb/tools/gen_fpx.py
W	equ	8
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
	begin	CB
	jmp	(go).l
	org	$40000			; (the bench has registers at $F000)
go:	lea	(big).l,a5
	fmove.x	(a5),fp0
	fmove.d	#3.14159265,fp1
	fmove.s	#1.5,fp2
	fmove.l	#-123456,fp3''')
n = 0
for page in (0x02030000, 0x01030000, 0x02030000):
    for i in range(150):
        sz, f = R.choice([('x', 12), ('x', 12), ('d', 8), ('s', 4), ('l', 4), ('w', 2)])
        end = page + 64 * R.randrange(5, 200); a = end - R.randrange(1, f)
        fp = {'l': 3, 'w': 2}.get(sz, R.randrange(4))
        print('\tlea\t($%X).l,a0\n\tlea\t($%X).l,a1\n\tlea\t($%X).l,a2' % (a, end, end - 64))
        for w in (-64, -4, 0, 4, 8, 60): print('\tmove.l\t#$%08X,(%d,a1)' % (R.getrandbits(32), w))
        k = R.randrange(5); print('\tnop')
        if k in (0, 2): print('\tcpushl\tdc,(a1)')
        if k in (1, 2): print('\tcpushl\tdc,(a2)')
        if R.random() < .5: print('\ttst.l\t(a1)')
        if R.random() < .5: print('\ttst.l\t(-4,a1)')
        if R.random() < .5: print('\tfmul.x\tfp1,fp1\n\tfmove.d\t#3.14159265,fp1')
        print('\tfmove.%s\tfp%d,(a0)' % (sz, fp))
        for q in range(R.randrange(3)): print(R.choice(['\tmove.l\t(a1),d3', '\tmove.b\t(-1,a1),d3', '\tmove.w\td3,(20,a1)', '\tnop', '\tmove.l\t(-2,a1),d4']))
        print('\tfmove.%s\tfp%d,(ref).l' % (sz, fp))
        for l in 'lm':
            if l == 'm': print('\tcpusha\tdc\n\tcinva\tdc\n\tlea\t($%X).l,a0' % a)
            print('\tmoveq\t#%d,d2\n\tlea\t(ref).l,a6\n.%s%d:\tmove.b\t(a6)+,d0\n\tcmp.b\t(a0)+,d0\n\tbne\t.b%d\n\tdbra\td2,.%s%d' % (f - 1, l, n, n, l, n))
        print('\tbra.s\t.o%d\n.b%d:\tmove.l\t#%d,(LOGREG).l\n\tmove.l\ta0,(LOGREG).l\n\tjmp\tfail\n.o%d:' % (n, n, n, n))
        n += 1
print('\tjmp\tpass\n\tcnop\t0,4\nbig:\tdc.l\t$C1230000,$89ABCDEF,$01234567\nref:\tds.l\t4')
