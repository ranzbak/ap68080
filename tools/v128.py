#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The one table of the 128-bit AMMX's opcodes (T087).  When Apollo moves one, this file changes and nothing else.

  tools/v128.py           writes rtl/gen/ap68080_v128.svh, ref/gen_v128.h, tb/asm/v128.i
  tools/v128.py check     the same, but only compares with the files that are there

Source: ApolloKnowledgeBase 3d0baf5 (core 13012, alpha), core/cpu-68080/decoder/ammx.md, int-0.md and prm/ammx/.
First word 1111 111A BD EEEEEE, second word bbbb dddd cccccccc; register = 16 x its fifth bit + the field (B: bits 15-12, D: bits 11-8).
"""
import os, sys

# name, code (bits 7-0 of the second word), B and bits 15-12: a register 'b', ignored '-', or the only value allowed,
# kind, operation, bytes in memory (of a list: of one register)
V128 = [
    ('DATASTM',    0x40, 'b', 'LIST_D', 'ST', 4),         # bit 6 clear is 00 and 02, which stay what they are in the 64-bit form
    ('DATALDM',    0x42, 'b', 'LIST_D', 'LD', 4),
    ('ADDRSTM',    0x80, 'b', 'LIST_A', 'ST', 4),         # B, D and bit 6 are ignored (C0 and C2 are the same); A = 1: the base is A8-A15, our B0-B7
    ('ADDRLDM',    0x82, 'b', 'LIST_A', 'LD', 4),
    ('SPLATB',     0x41, 0x4, 'SPLAT',  'SPLAT', 1),      # a register <ea> is D0-D31
    ('SPLATW',     0x41, 0xC, 'SPLAT',  'SPLAT', 2),
    ('SPLATL',     0x41, 0x8, 'SPLAT',  'SPLAT', 4),
    ('VLOADM',     0x43, 'b', 'LIST_V', 'LD', 16),
    ('STOREMASK',  0x44, 'b', 'MASK',   'ST', 16),        # D and bits 11-8: the data register with the mask
    ('VSTOREM',    0x45, 'b', 'LIST_V', 'ST', 16),
    ('PACKUSWB',   0x46, 'b', 'STORE',  'PACKUSWB', 16),
    ('PACKPIX',    0x47, 'b', 'STORE',  'PACKPIX', 16),
    ('VAND',       0x48, 'b', 'EA_B_D', 'AND', 16),
    ('VOR',        0x49, 'b', 'EA_B_D', 'OR', 16),
    ('VEOR',       0x4A, 'b', 'EA_B_D', 'EOR', 16),
    ('VANDN',      0x4B, 'b', 'EA_B_D', 'ANDN', 16),
    ('VNOR',       0x4C, 'b', 'EA_B_D', 'NOR', 16),
    ('BSEL',       0x4D, 'b', 'EA_B_D', 'BSEL', 16),      # reads d as well
    ('C2P',        0x4E, 0x0, 'EA_D',   'C2P', 16),
    ('P2C',        0x4F, 0x0, 'EA_D',   'P2C', 16),
    ('VADD.B',     0x50, 'b', 'EA_B_D', 'ADDB', 16),
    ('VADD.W',     0x51, 'b', 'EA_B_D', 'ADDW', 16),
    ('VSUB.B',     0x52, 'b', 'EA_B_D', 'SUBB', 16),
    ('VSUB.W',     0x53, 'b', 'EA_B_D', 'SUBW', 16),
    ('VADDUS.B',   0x54, 'b', 'EA_B_D', 'ADDUSB', 16),
    ('VADDUS.W',   0x55, 'b', 'EA_B_D', 'ADDUSW', 16),
    ('VSUBUS.B',   0x56, 'b', 'EA_B_D', 'SUBUSB', 16),
    ('VSUBUS.W',   0x57, 'b', 'EA_B_D', 'SUBUSW', 16),
    ('VMUL88',     0x58, 'b', 'EA_B_D', 'MUL88', 16),
    ('VMULA',      0x59, 'b', 'EA_B_D', 'MULA', 16),
    ('VMULHW',     0x5A, 'b', 'EA_B_D', 'MULHW', 16),
    ('VMULLW',     0x5B, 'b', 'EA_B_D', 'MULLW', 16),
    ('UNPACKPIX',  0x60, 0x0, 'PAIR',   'UNPACKPIX', 16),
    ('UNPACKBUSW', 0x61, '-', 'PAIR',   'UNPACKBUSW', 16),     # Apollo's test has b = 3 and expects the result
    ('MERGEB',     0x62, 'b', 'PAIR',   'MERGEB', 16),
    ('MERGEW',     0x63, 'b', 'PAIR',   'MERGEW', 16),
    ('MERGEL',     0x64, 'b', 'PAIR',   'MERGEL', 16),
    ('VAVG.B',     0x68, 'b', 'EA_B_D', 'AVGB', 16),
    ('VLSR1',      0x70, 0x1, 'EA_D',   'LSR1', 16),
    ('VLSL1',      0x71, 0x1, 'EA_D',   'LSL1', 16),
    ('TEX',        0x3E, 'b', 'TEX',    'LD', 1),         # b and d are data registers; a third word; modes 101 and 110
    ('REX',        0x3F, 'b', 'TEX',    'ST', 1),
]
# The moves between CAS and CMP2: name, bits 15-6 of the first word, bits 15-10 of the second ('ccccc1': the number of the data
# register with the count, its bit 4 is bit 11), bytes, mask: 0 none, 1 bytes that are 0, 2 words that are F81F are not written
VMOVE = [
    ('VMOVE8',       0x03B, '010001', 8, 0),
    ('VMOVE16',      0x03B, '010101', 16, 0),
    ('VMOVE16.BM',   0x03B, '110001', 16, 1),
    ('VMOVE16.WM',   0x03B, '110101', 16, 2),
    ('VMOVE16C',     0x013, 'ccccc1', 16, 0),
    ('VMOVE16C.BM',  0x02B, 'ccccc1', 16, 1),
    ('VMOVE16C.WM',  0x033, 'ccccc1', 16, 2),
]
# The fields that name a data register: D0-D7 are in the low file, D8-D31 (E0-E23) in the wide file of the AMMX unit, so the number tells
# which one is read (T087-contract.md)
DREG = {'SPLAT': 'ea', 'MASK': 'd', 'LIST_D': 'b', 'TEX': 'b d'}
KINDS = ['EA_B_D', 'EA_D', 'PAIR', 'STORE', 'LIST_V', 'LIST_D', 'LIST_A', 'SPLAT', 'MASK', 'TEX']
OPS = list(dict.fromkeys(r[4] for r in V128))
NOTE = 'Written by tools/v128.py: do not edit'


def ident(name):
    return name.replace('.', '_')


def codes(r):
    return [r[1], r[1] | 0x40] if r[3] == 'LIST_A' else [r[1]]


def check_table():
    assert len(V128) == 42                                             # as many as Apollo's sheet has
    seen = set()
    for r in V128:
        assert r[3] in KINDS
        for c in codes(r):
            assert (c, r[2]) not in seen and c not in (0, 2)           # 02 is TRANSHI
            seen.add((c, r[2]))


def svh():
    kb, ob = (len(KINDS) - 1).bit_length(), (len(OPS) - 1).bit_length()
    o = ['// ' + NOTE,
         '// v128_dec({B, second word}): ok 0: not in the table, or a fixed field with another value (line F).  Not checked here: the <ea> mode, StartReg + Count,',
         '// d = 31 of a pair, the third word of TEX.  rb, rd: reads V[b], V[d] (STOREMask, TEX and the lists name other registers there); bytes: in memory.',
         '// dn_ea, dn_b, dn_d: this field names a data register: number 0-7 is read from (DATALDM, TEX: written to) the low file, 8-31 the wide file.',
         'typedef enum logic [%d:0] { %s } v128_kind_e;' % (kb - 1, ', '.join('VK_%s = %d' % (k, i) for i, k in enumerate(KINDS))),
         'typedef enum logic [%d:0] { %s } v128_op_e;' % (ob - 1, ', '.join('VO_%s = %d' % (k, i) for i, k in enumerate(OPS))),
         'typedef struct packed {', '\tlogic ok;', '\tv128_kind_e kind;', '\tv128_op_e op;', '\tlogic rb, rd, dn_ea, dn_b, dn_d;', '\tlogic [4:0] bytes;', '} v128_t;',
         'function automatic v128_t v128_dec(input logic [16:0] x);', '\tcasez (x)']
    for r in V128:
        name, _, b, kind, op, n = r
        fix = '?????' if b in ('b', '-') else format(b, '05b')
        rb = b == 'b' and kind in ('EA_B_D', 'PAIR', 'STORE', 'MASK')
        rd = kind == 'STORE' or op == 'BSEL'
        pats = ["17'b%s_????_%s" % (fix, format(c, '08b')) for c in codes(r)]
        o.append("\t\t%s: v128_dec = {1'b1, VK_%s, VO_%s, 1'b%d, 1'b%d, 3'b%s, 5'd%d};  // %s" %
                 (', '.join(pats), kind, op, rb, rd, ''.join(str(int(f in DREG.get(kind, '').split())) for f in ('ea', 'b', 'd')), n, name))
    o += ["\t\tdefault: v128_dec = {1'b0, VK_EA_B_D, VO_%s, 1'b0, 1'b0, 3'b0, 5'd0};" % OPS[0], '\tendcase', 'endfunction']
    o += ['// vmove_dec(first word, second word): one of the moves between CAS and CMP2.  Not checked here: the modes.',
          'typedef struct packed {', '\tlogic ok, cnt;          // cnt: counted, by the data register {w2[11], w2[15:12]}: 0-7 low file, 8-31 wide file', '\tlogic [1:0] mask;       // 1: bytes that are 0, 2: words that are F81F are not written',
          '\tlogic [4:0] bytes;', '} vmove_t;', 'function automatic vmove_t vmove_dec(input logic [15:0] w1, w2);',
          "\tif (w1[5:0] == 6'h3C) vmove_dec = '0;     // CAS2", '\telse casez ({w1[15:6], w2[15:10]})']
    for name, w1, w2, n, m in VMOVE:
        o.append("\t\t16'b%s_%s: vmove_dec = {1'b1, 1'b%d, 2'd%d, 5'd%d};  // %s" % (format(w1, '010b'), w2.replace('c', '?'), 'c' in w2, m, n, name))
    o += ["\t\tdefault: vmove_dec = '0;", '\tendcase', 'endfunction']
    return '\n'.join(o) + '\n'


def hdr():
    o = ['// ' + NOTE, '#pragma once', 'namespace ap68080::v128 {',
         'enum Kind { %s };' % ', '.join(KINDS), 'enum Op { %s };' % ', '.join('O_' + x for x in OPS),
         'struct Row { const char *name; int code, b; Kind kind; Op op; int bytes; };       // b: B and bits 15-12, -1: a register, -2: ignored',
         'inline constexpr Row rows[] = {']
    for r in V128:
        for c in codes(r):
            o.append('\t{"%s", 0x%02X, %s, %s, O_%s, %d},' % (r[0], c, {'b': '-1', '-': '-2'}.get(r[2], r[2]), r[3], r[4], r[5]))
    o += ['};', 'struct Move { const char *name; int w1, w2, mask2; int bytes, skip; };            // first word >> 6; second word >> 10 and the bits of it that count',
          'inline constexpr Move moves[] = {']
    for name, w1, w2, n, m in VMOVE:
        o.append('\t{"%s", 0x%02X, 0x%02X, 0x%02X, %d, %d},' % (name, w1, int(w2.replace('c', '0'), 2), int(''.join('0' if x == 'c' else '1' for x in w2), 2), n, m))
    o += ['};', '}  // namespace ap68080::v128']
    return '\n'.join(o) + '\n'


INC_HEAD = '''; %s
; The 128-bit AMMX for vasm, which does not know it.  Operands in Apollo's order; every one is a number:
;   v0-v31 or 0 to 31   a register (of SPLAT, STOREMASK, DATASTM, DATALDM, TEX, the counts: D0-D31; of ADDRSTM, ADDRLDM: A0-A15)
;   <ea>                a register as above, or ind+n (An), inc+n (An)+, dec+n -(An), dis+n d16(An), idx+n d8(An,Xn), absw, absl, pcd d16(PC),
;                       pcx d8(PC,Xn), vimm.  What follows it in the code comes behind all operands:
;                       ahi+inc+n: the base is A8+n (ADDRSTM, ADDRLDM only, else line F)
;                       dis: d16; absw: the address; absl: the address; pcd: the label; idx, pcx: the extension word; vimm: four words
;   vadd.b -> vaddb     a point in a name is left out
;	vaddw	inc+0,v3,v4		; vadd.w (a0)+,v3,v4
;	vand	dis+1,v3,v4,16		; vand 16(a1),v3,v4
;	vloadm	inc+0,v2,4		; vloadm (a0)+,v2-v5: first register, number of registers
;	vstorem	v0,32,dec+7		; vstorem v0-v31,-(a7)
;	mergeb	v2,v3,v4		; mergeb v2,v3,v4:v5
;	tex	2,3,4,0,1		; tex (a2,a3,a4*d0),d1		rex 1,2,3,4,0: rex d1,(a2,a3,a4*d0)
;	vmove16	inc+0,v20		; the source's extension is the third operand;  vmove16c 0,ind+0,ind+1: the count in d0
'''


def inc():
    o = (INC_HEAD % NOTE).rstrip('\n').split('\n')
    o += ['v%d\tequ\t%d' % (i, i) for i in range(32)]
    for i, n in enumerate(['ind', 'inc', 'dec', 'dis', 'idx']):
        o.append('%s\tequ\t$%X' % (n, 0x200 + 8 * (i + 2)))             # $200: not a register
    o.append('ahi\tequ\t$100')
    for i, n in enumerate(['absw', 'absl', 'pcd', 'pcx', 'vimm']):
        o.append('%s\tequ\t$%X' % (n, 0x200 + 56 + i))
    o.append('''; \\1 <ea>, \\2 b, \\3 d, \\4 the code, \\5 ... what follows the <ea>
v128w	macro
	iflt	(\\1)-32
	dc.w	$FE00|(((\\1)&16)<<4)|(((\\2)&16)<<3)|(((\\3)&16)<<2)|((\\1)&15),(((\\2)&15)<<12)|(((\\3)&15)<<8)|(\\4)
	else
	dc.w	$FE00|(((\\2)&16)<<3)|(((\\3)&16)<<2)|((\\1)&$13F),(((\\2)&15)<<12)|(((\\3)&15)<<8)|(\\4)
	endc
	v128x	\\1,\\5,\\6,\\7,\\8
	endm
v128x	macro
	ifnb	\\2
	ifeq	(\\1)-absl
	dc.l	\\2
	else
	ifeq	(\\1)-pcd
	dc.w	(\\2)-*
	else
	dc.w	\\2
	endc
	endc
	endc
	ifnb	\\3
	dc.w	\\3,\\4,\\5
	endc
	endm
; \\1 source, \\2 destination, \\3 the first word without <ea>, \\4 bits 15-10 of the second, \\5 the source's extension
vmovew	macro
	iflt	(\\1)-32
	dc.w	(\\3)|((\\1)&7),(\\4)|(((\\1)&24)<<5)|vmoved
	else
	dc.w	(\\3)|((\\1)&63),(\\4)|vmoved
	endc
	v128x	\\1,\\5
	endm
vmoveb	macro
	iflt	(\\1)-32
vmoved	set	(((\\1)&24)<<3)|((\\1)&7)
	else
vmoved	set	(\\1)&63
	endc
	endm''')
    for name, c, b, kind, op, n in V128:
        m = name.replace('.', '').lower()
        x = {'EA_B_D': '\\1,\\2,\\3,$%02X,\\4,\\5,\\6,\\7', 'EA_D': '\\1,%s,\\2,$%02X,\\3,\\4,\\5,\\6',
             'STORE': '\\3,\\1,\\2,$%02X,\\4', 'MASK': '\\3,\\1,\\2,$%02X,\\4'}.get(kind)
        if kind in ('EA_D', 'SPLAT') or (kind == 'PAIR' and b != 'b'):
            x = '\\1,%d,\\2,$%02X,\\3,\\4,\\5,\\6' % (0 if b == '-' else b, c)
        elif kind == 'PAIR':
            x = '\\1,\\2,\\3,$%02X,\\4,\\5,\\6,\\7' % c
        elif kind.startswith('LIST'):
            x = ('\\1,\\2,(\\3)-1,$%02X,\\4' if op == 'LD' else '\\3,\\1,(\\2)-1,$%02X,\\4') % c
        elif kind == 'TEX':
            x = ('dis+\\1,\\4,\\5,$%02X,$8008|((\\3)<<12)|(\\2)' if op == 'LD' else 'dis+\\2,\\5,\\1,$%02X,$8008|((\\4)<<12)|(\\3)') % c
        else:
            x = x % c
        o += ['%s\tmacro' % m, '\tv128w\t' + x, '\tendm']
    for name, w1, w2, n, mask in VMOVE:
        m, hi = name.replace('.', '').lower(), int(w2.replace('c', '0'), 2) << 10
        if 'c' in w2:
            body = ['\tvmoveb\t\\3', '\tvmovew\t\\2,\\3,$%04X,$%04X|(((\\1)&15)<<12)|(((\\1)&16)<<7),\\4' % (w1 << 6, hi)]
        else:
            body = ['\tvmoveb\t\\2', '\tvmovew\t\\1,\\2,$%04X,$%04X,\\3' % (w1 << 6, hi)]
        o += ['%s\tmacro' % m] + body + ['\tendm']
    return '\n'.join(o) + '\n'


def main():
    check_table()
    top = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
    bad = 0
    for f, text in (('rtl/gen/ap68080_v128.svh', svh()), ('ref/gen_v128.h', hdr()), ('tb/asm/v128.i', inc())):
        p = os.path.join(top, f)
        if sys.argv[1:] == ['check']:
            if not os.path.exists(p) or open(p).read() != text:
                print('%s is not up to date: run tools/v128.py' % f)
                bad = 1
        else:
            open(p, 'w').write(text)
    return bad


if __name__ == '__main__':
    sys.exit(main())
