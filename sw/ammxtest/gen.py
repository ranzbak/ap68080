#!/usr/bin/env python3
"""AMMX test data: one file per instruction, data/<NAME>.dat (format: README.md).

  gen.py [DIR]                 write DIR/*.dat and the lists DIR/all, DIR/subset,
                               DIR/order (both) (default: data)
  gen.py explain NNCC [LOG..]  what failure number NN*100+CC tests; LOG: the
                               five long words the bench printed with it

The expected values come from the functions under "the instructions" below,
written from the Apollo 68080 PRM's pages (prm/ammx/*.md, prm/integer/mac.md and
the pages of the other 68080 integer instructions), one sentence of a page per line, checked against the pages' printed examples (PRM below).
They do not come from the RTL or from tb/tools/gen_ammx.py.

The list "all" holds only what the PRM defines: a real 68080 must pass it.
The list "subset" holds for this FPGA core alone: instructions a 68080 has
and this core answers with an exception, and words or results the PRM does
not define (UNDEF).
"""
import os
import random
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
M64 = (1 << 64) - 1
# registers 0-7: D0-D7, 8-31: E0-E23
NAMES = ['D%d' % i for i in range(8)] + ['E%d' % i for i in range(24)]
NONE, NOREG = -1, -2


def h(s):
    return int(s.replace(' ', ''), 16)


def bytes_(q):
    return list(q.to_bytes(8, 'big'))


def words_(q):
    return list(struct.unpack('>4H', q.to_bytes(8, 'big')))


def from_bytes(l):
    return int.from_bytes(bytes(l), 'big')


def from_words(l):
    return int.from_bytes(struct.pack('>4H', *l), 'big')


def s8(x):
    return x - 256 if x > 127 else x


def s16(x):
    return x - 65536 if x > 32767 else x


# --------------------------------------------------------- the instructions
def bytewise(f):
    return lambda a, b, d: from_bytes([f(x, y) for x, y in zip(bytes_(a), bytes_(b))])


def wordwise(f):
    return lambda a, b, d: from_words([f(x, y) for x, y in zip(words_(a), words_(b))])


def c2p(a, b, d):
    """all bits from place n are put in destination byte n, in the order of
    source; the msbs in the top byte, the lsbs in the lowest"""
    src = ''.join(format(x, '08b') for x in bytes_(a))
    return int(''.join(src[n::8] for n in range(8)), 2)


def bsel(a, b, d):
    """64x b=1 ? then a -> d; unmasked stays d"""
    r = 0
    for i in range(64):
        r |= ((a if (b >> i) & 1 else d) >> i & 1) << i
    return r


def pmula(a, b, d):
    """32 bit colors: alpha 255: b; else a + alpha x b, saturated.  The alpha of d is 0"""
    out = []
    for i in (0, 4):
        al, *x = bytes_(a)[i:i + 4]
        y = bytes_(b)[i + 1:i + 4]
        out += [0] + (list(y) if al == 255 else [min(255, p + al * q // 256) for p, q in zip(x, y)])
    return from_bytes(out)


# name: (opcode, result(a = <vea>, b, d), value class)
ALU = {
    'LOAD':    (0x01, lambda a, b, d: a, 'bits'),
    'PAND':    (0x08, lambda a, b, d: a & b, 'bits'),
    'POR':     (0x09, lambda a, b, d: a | b, 'bits'),
    'PEOR':    (0x0A, lambda a, b, d: a ^ b, 'bits'),
    'PANDN':   (0x0B, lambda a, b, d: (a ^ M64) & b, 'bits'),
    'PAVGB':   (0x0C, bytewise(lambda a, b: (a + b + 1) >> 1), 'b'),
    'PADDB':   (0x10, bytewise(lambda a, b: (a + b) % 256), 'b'),
    'PADDW':   (0x11, wordwise(lambda a, b: (a + b) % 65536), 'w'),
    'PSUBB':   (0x12, bytewise(lambda a, b: (b - a) % 256), 'b'),
    'PSUBW':   (0x13, wordwise(lambda a, b: (b - a) % 65536), 'w'),
    'PADDUSB': (0x14, bytewise(lambda a, b: 255 if a + b > 255 else a + b), 'b'),
    'PADDUSW': (0x15, wordwise(lambda a, b: 65535 if a + b > 65535 else a + b), 'w'),
    'PSUBUSB': (0x16, bytewise(lambda a, b: 0 if b < a else b - a), 'b'),
    'PSUBUSW': (0x17, wordwise(lambda a, b: 0 if b < a else b - a), 'w'),
    'PCMPEQB': (0x20, bytewise(lambda a, b: 255 if b == a else 0), 'b'),
    'PCMPEQW': (0x21, wordwise(lambda a, b: 65535 if b == a else 0), 'w'),
    'PCMPHIB': (0x22, bytewise(lambda a, b: 255 if b > a else 0), 'b'),
    'PCMPHIW': (0x23, wordwise(lambda a, b: 65535 if b > a else 0), 'w'),
    'PCMPGEB': (0x2C, bytewise(lambda a, b: 255 if s8(b) >= s8(a) else 0), 'b'),
    'PCMPGEW': (0x2D, wordwise(lambda a, b: 65535 if s16(b) >= s16(a) else 0), 'w'),
    'PCMPGTB': (0x2E, bytewise(lambda a, b: 255 if s8(b) > s8(a) else 0), 'b'),
    'PCMPGTW': (0x2F, wordwise(lambda a, b: 65535 if s16(b) > s16(a) else 0), 'w'),
    'PMINSB':  (0x30, bytewise(lambda a, b: a if s8(a) < s8(b) else b), 'b'),
    'PMINSW':  (0x31, wordwise(lambda a, b: a if s16(a) < s16(b) else b), 'w'),
    'PMINUB':  (0x32, bytewise(lambda a, b: a if a < b else b), 'b'),
    'PMINUW':  (0x33, wordwise(lambda a, b: a if a < b else b), 'w'),
    'PMAXSB':  (0x34, bytewise(lambda a, b: a if s8(a) > s8(b) else b), 'b'),
    'PMAXSW':  (0x35, wordwise(lambda a, b: a if s16(a) > s16(b) else b), 'w'),
    'PMAXUB':  (0x36, bytewise(lambda a, b: a if a > b else b), 'b'),
    'PMAXUW':  (0x37, wordwise(lambda a, b: a if a > b else b), 'w'),
    'PMUL88':  (0x18, wordwise(lambda a, b: (s16(a) * s16(b) >> 8) & 0xFFFF), 'w'),   # bits 23..8
    'PMULH':   (0x1A, wordwise(lambda a, b: (s16(a) * s16(b) >> 16) & 0xFFFF), 'w'),  # bits 31..16
    'PMULL':   (0x1B, wordwise(lambda a, b: s16(a) * s16(b) & 0xFFFF), 'w'),          # bits 15..0
    'C2P':     (0x28, c2p, 'c2p'),
    'BSEL':    (0x29, bsel, 'bits'),
    'PMULA':   (0x19, pmula, 'color'),
    'LSLQ':    (0x38, lambda a, b, d: b << a % 64 & M64, 'shift'),
    'LSRQ':    (0x39, lambda a, b, d: b >> a % 64, 'shift'),
}
NO_B = ('LOAD', 'C2P')


# b, d -> <vea>
def packuswb(b, d):
    """2x4 signed words into 8 unsigned bytes, saturate to 0..255"""
    return from_bytes([0 if x >= 0x8000 else 255 if x > 255 else x for x in words_(b) + words_(d)])


def pack3216(b, d):
    """compress 2 x 2 32 bit color (ARGB) into 4 16 bit color (RGB565)"""
    out = []
    for q in (b, d):
        _, r1, g1, b1, _, r2, g2, b2 = bytes_(q)
        out += [r1 // 8 * 2048 + g1 // 4 * 32 + b1 // 8, r2 // 8 * 2048 + g2 // 4 * 32 + b2 // 8]
    return from_words(out)


PACKS = {'PACKUSWB': (0x06, packuswb), 'PACK3216': (0x07, pack3216)}


# -> d:d2, a pair that starts with an even register
def bflyw(a, b):
    """b + a -> d, b - a -> d2, no saturation"""
    return ALU['PADDW'][1](a, b, 0), ALU['PSUBW'][1](a, b, 0)


def bflyb(a, b):
    return ALU['PADDB'][1](a, b, 0), ALU['PSUBB'][1](a, b, 0)


def unpack1632(a, b):
    """expand 4 16 bit color into 2 x 2 32 bit color.  The page shows only
    components of 0 and all ones: any other value is tested as UNDEF"""
    out = []
    for x in words_(a):
        r, g, bl = x >> 11, x >> 5 & 63, x & 31
        out += [0, r * 8 + r // 4, g * 4 + g // 16, bl * 8 + bl // 4]
    return from_bytes(out[:8]), from_bytes(out[8:])


def trans(regs, lo):
    """the words of the upper (HI) or lower (LO) half of four registers: the
    first of each to d, the second to d2"""
    half = [words_(q)[2:] if lo else words_(q)[:2] for q in regs]
    return from_words([x for x, _ in half]), from_words([y for _, y in half])


PAIRS = {'BFLYW': (0x1D, bflyw), 'UNPACK1632': (0x1E, unpack1632), 'BFLYB': (0x1C, bflyb)}
TRANS = {'TRANSHI': (0x02, 0), 'TRANSLO': (0x03, 1)}


def minterm(a, b, c, t):
    """a b c: the number of the bit in the table t"""
    return sum((t >> (a >> i & 1) * 4 + (b >> i & 1) * 2 + (c >> i & 1) & 1) << i for i in range(64))


# LOADI, STOREI: the number of register r; A0 is 8, B0 is 16
def inum(r):
    return r if r < 8 else r + 32


# the stores: which of the 8 bytes, first one first (b, d: values; mode)
def m_store(b, d, mode):
    return [True] * 8


def m_storem(b, d, mode):
    """the lower 8 bits of d is used as mask to write (1) or not (0)"""
    return [c == '1' for c in format(d & 255, '08b')]


def m_storeilm(b, d, mode):
    """the lsb of the 8 bytes from register d: write (0) or not (1)"""
    return [x % 2 == 0 for x in bytes_(d)]


def m_storec(b, d, mode):
    """count is a long, when negative there is no writing; 0 to 8 bytes"""
    count = struct.unpack('>i', struct.pack('>I', d & 0xFFFFFFFF))[0]
    return [k < count for k in range(8)]


def m_storem3(b, d, mode):
    mode &= 3                                   # bit 11 & 10 are ignored
    if mode == 0:                               # 2x 32 bit, when msb=1
        return [x >= 128 for x in bytes_(b)[0::4] for _ in range(4)]
    if mode == 1:                               # 8x 8 bit, when <>0
        return [x != 0 for x in bytes_(b)]
    if mode == 2:                               # 4x 16 bit, when <>$F81F
        return [x != 0xF81F for x in words_(b) for _ in range(2)]
    return [x < 0x8000 for x in words_(b) for _ in range(2)]  # msb=0


STORES = {'STORE': (0x04, m_store), 'STOREM': (0x05, m_storem), 'STOREILM': (0x25, m_storeilm),
          'STOREC': (0x24, m_storec), 'STOREM3': (0x26, m_storem3)}


def merged(b, old, mask):
    return from_bytes([x if m else y for x, y, m in zip(bytes_(b), bytes_(old), mask)])


# ------------------------------------------------------- the PRM's examples
PRM = {}
def ex(vea, b, **res):
    for n, r in res.items():
        PRM.setdefault(n, []).append((h(vea), h(b), 0x5555555555555555, h(r)))


ex('1234123412341234', '0', LOAD='1234 1234 1234 1234')
ex('12FF12FF00FF00FF', '1212FFFF0000FFFF', PAND='12 12 12 FF 00 00 00 FF', PANDN='00 00 ED 00 00 00 FF 00',
   PEOR='00 ED ED 00 00 FF FF 00', POR='12 FF FF FF 00 FF FF FF')
ex('0123456789ABCDEF', 'FC12FF02FF050012', PADDB='FD 35 44 69 88 B0 CD 01', PADDUSB='FD 35 FF 69 FF B0 CD FF',
   PADDUSW='FD 35 FF FF FF FF CE 01')
ex('0123456789AB0412', '04120102FF050123', PSUBB='03 EF BC 9B 76 5A FD 11', PSUBUSB='03 00 00 00 76 00 00 11',
   PSUBUSW='02 EF 00 00 75 5A 00 00')
ex('0123456740506070', '005365E8416282A3', PAVGB='01 3B 55 A8 41 59 71 8A', PMINUB='00 23 45 67 40 50 60 70',
   PMINSB='00 23 45 E8 40 50 82 A3', PMAXUB='01 53 65 E8 41 62 82 A3', PMAXSB='01 53 65 67 41 62 60 70')
ex('01050304FF0070FF', '050103FF04708002', PCMPGTB='FF 00 00 00 FF FF 00 FF')
ex('FE00000000000007', '0', C2P='80 80 80 80 80 81 81 01')
ex('0123456789ABCDEF', '000FFFC000CFFFF0', BSEL='55 53 45 55 55 9B CD E5')
ex('000200200200FFFF', '1234123412341234', PMULH='00 00 00 02 00 24 FF FF', PMULL='24 68 46 80 68 00 ED CC',
   PMUL88='00 24 02 46 24 68 FF ED')
ex('401062DC 401062DC', '00FF80B000FF80B0', PMULA='00 4F 82 FF 00 4F 82 FF')
ex('000000000000000C', '0123456789ABCDEF', LSLQ='34 56 78 9A BC DE F0 00')
E8 = 0xEEEEEEEEEEEEEEEE                          # the ".." of the store examples
EB = 0x1122334455667788
PRMST = [('STOREM', EB, 0x7C, 'EE 22 33 44 55 66 EE EE'), ('STOREILM', EB, 0x0101000101000001, 'EEEE33EEEE6677EE'),
         ('STOREC', EB, 3, '112233EEEEEEEEEE')] + \
        [('STOREM3', 0xF81F003412008765, m, r) for m, r in enumerate(
            ['F81F0034EEEEEEEE', 'F81FEE3412EE8765', 'EEEE003412008765', 'EEEE00341200EEEE'])]


def vperm(pat, a, b):
    """pick bytes from a & b: 0-7 the bytes of a, 8-15 those of b"""
    src = bytes_(a) + bytes_(b)
    return from_bytes([src[int(p, 16)] for p in '%08X' % pat])


PKEX = {'PACKUSWB': (h('F80007E000FE0012'), h('0001000200034567'), h('00FFFE12010203FF')),
        'PACK3216': (h('00FF00000000FF00'), h('00FF00FF000000FF'), h('F80007E0F81F001F'))}
VPEX = (0x3210AB78, h('0011223344556677'), h('8899AABBCCDDEEFF'), h('33 22 11 00 AA BB 77 88'))


def check_prm():
    assert vperm(*VPEX[:3]) == VPEX[3]
    for n, l in PRM.items():
        for a, b, d, r in l:
            assert ALU[n][1](a, b, d) == r, n
    for n, b, d, r in PRMST:
        assert merged(b, E8, STORES[n][1](b, d, d)) == h(r), (n, d)
    assert packuswb(*PKEX['PACKUSWB'][:2]) == PKEX['PACKUSWB'][2] and pack3216(*PKEX['PACK3216'][:2]) == PKEX['PACK3216'][2]
    assert unpack1632(h('F80007E0F81F001F'), 0) == (h('00FF00000000FF00'), h('00FF00FF000000FF'))
    assert bflyb(h('0404040314040588'), h('00FF7F3374556677')) == (h('04038336 88596BFF'), h('FCFB7B30605161EF'))
    assert minterm(h('0123456789ABCDEF'), h('000FFFC000CFFFF0'), h('5555555555555555'), 0xE2) == h('55534555559BCDE5')
    assert trans([h('0000000000112233'), h('0000000044556677'), h('000000008899AABB'), h('00000000CCDDEEFF')], 1) == \
        (h('001144558899CCDD'), h('22336677AABBEEFF'))


# ------------------------------------------------- the runner's registers
# what the runner puts in the registers a case does not set (ammxrun.i)
A1, A2 = 6, 0x0001FFFC                           # index registers (A2.w = -4)
D3, D6 = 5, 0x0003FFF0                           # the same (D6.w = -16)
F_STATIC, F_BENCH, F_NOCC, F_LINEF, F_ILLEG, F_BEHIND, F_PRIV = 1, 2, 4, 8, 16, 32, 64
JMP = 0x4ED6                                     # jmp (a6): the end of a stub


class Ea:
    """an operand in memory: mode, register, extension words; An before the
    instruction = the operand's address + pre, after it changed by delta"""
    def __init__(s, mode, reg, ext=(), pre=0, delta=0, an=-1, cell=0, flags=0, fix=0, pc=False, off=None):
        s.w, s.ext, s.pre, s.delta, s.an, s.cell, s.flags, s.fix, s.pc, s.off = \
            mode << 3 | reg, list(ext), pre, delta, an, cell, flags, fix, pc, off


MEM = [
    Ea(2, 0),                                                    # (a0)
    Ea(3, 4, delta=8, an=4),                                     # (a4)+
    Ea(4, 5, pre=8, delta=-8, an=5),                             # -(a5)
    Ea(5, 0, [0x7F04], pre=-0x7F04),                             # $7F04(a0)
    Ea(5, 4, [0xFFED], pre=0x13),                                # -$13(a4)
    Ea(6, 0, [0x98F8], pre=8 - A1),                              # -8(a0,a1.l)
    Ea(6, 0, [0x3E7F], pre=-0x7F - 8 * D3),                      # $7F(a0,d3.l*8)
    Ea(6, 5, [0xA203], pre=-3 + 2 * 4),                          # 3(a5,a2.w*2)
    Ea(3, 0, delta=8, an=0),                                     # (a0)+
    Ea(6, 0, [0x6520, 0x1234], pre=-0x1234 + 4 * 16),            # ($1234.w,a0,d6.w*4)
    Ea(4, 4, pre=8, delta=-8, an=4),                             # -(a4)
    Ea(6, 0, [0xC9B0, 0xFFFE, 0xDCBB], pre=0x12345),             # (-$12345.l,za0,a4.l)
    Ea(6, 3, [0x9926, 0x0004, 0xFFFA], cell=6 - A1),             # ([4.w,a3],a1.l,-6.w)
    Ea(6, 3, [0x3D31, 0xFFFF, 0xFFF0]),                          # ([-16.l,a3,d3.l*4])
    Ea(5, 5, [0x0000]),                                          # 0(a5)
    Ea(6, 5, [0x6010], pre=-16 + 16),                            # 16(a5,d6.w)
]
ABSL = Ea(7, 1, [0, 0], flags=F_STATIC, fix=4)
ABSW = Ea(7, 0, [0], flags=F_STATIC | F_BENCH, fix=5)
SPPI = Ea(3, 7, delta=8, an=7, flags=F_BENCH)                    # (a7)+
SPPD = Ea(4, 7, pre=8, delta=-8, an=7, flags=F_BENCH)            # -(a7)
# PC-relative: the operand is behind the stub's jmp
PC16 = Ea(7, 2, [0x0004], pc=True)                               # 4(pc)
PC8 = Ea(7, 3, [0x9AF8], pc=True)                                # -8(pc,a1.l*2)
PCF = Ea(7, 3, [0x9D20, 0xFFEE], pc=True)                        # (-18.w,pc,a1.l*4)
# the operand's address 0-15 (every alignment in a line and a long word) and
# across a page's end; the order puts them against different modes
OFFS = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, -1, -2, -3, -4, -5, -6, -7, -8, -12]

# (<vea>, b, d), a register of every bank in every place
REGS = [(0, 1, 2), (8, 9, 10), (16, 17, 18), (24, 25, 26), (3, 12, 21), (31, 4, 13), (22, 30, 5), (15, 23, 7),
        (7, 28, 11), (27, 6, 20), (19, 14, 29), (6, 0, 31), (13, 27, 1), (29, 11, 22), (18, 2, 12), (11, 19, 3)]
MREGS = [(9, 2), (1, 24), (31, 8), (16, 30), (12, 5), (20, 11), (25, 19), (10, 28), (7, 17), (29, 4)]  # b, d
ALIAS = [(1, 14, 1), (12, 4, 12), (25, 9, 25), (5, 2, 2), (30, 10, 10), (6, 6, 17), (21, 21, 0), (7, 7, 7),
         (8, 8, 8), (28, 28, 28)]


class File:
    def __init__(s, name, seed):
        s.name, s.cases, s.R, s.user = name, [], random.Random(seed), 0

    def ccr(s):
        """the CCR the next case starts with"""
        return [0x1F, 0x00, 0x0A, 0x15][(len(s.cases) + 1) % 4]

    def raw(s, code, a, b, d, res, ra, rb, rd, dst, flags=0, ea=None, note='', ccx=None):
        """one case; ra rb rd: the registers that get a b d, dst: the one
        that holds res afterwards (NONE: the operand in memory); ccx: the
        CCR afterwards (None: as before)"""
        k = len(s.cases) + 1
        e = ea or Ea(2, 0)
        assert k < 100 and len(code) <= 12, (s.name, k, len(code))
        # aliases: what is in the registers when the instruction starts
        off = e.off if e.off is not None else 0 if e.pc or e.flags & F_STATIC else OFFS[(k * 7 + s.R.randrange(3)) % len(OFFS)]
        ccr = s.ccr()
        code = list(code) + [JMP] * (12 - len(code))
        rec = struct.pack('>12H4Q8blbbBB', *code, a, b, d, res, ra, rb, rd, dst, e.an, e.flags | flags, off, ccr,
                          e.pre, e.delta, e.cell, e.fix, ccr if ccx is None else ccx)
        assert len(rec) == 72
        s.cases.append((rec, note))

    def op(s, opcode, ea, rb, rd, a, b, d, res, imm=None, st=False, rdf=None, flags=0, note=''):
        """opcode <vea>,b,d with ea a register number, an Ea or 'q' 'w'"""
        f = max(rb, 0) >> 4 << 7
        x = (max(rb, 0) & 15) << 12 | opcode
        dd = rdf if rdf is not None else max(rd, 0)
        f |= dd >> 4 << 6
        x |= (dd & 15) << 8
        e = None
        if isinstance(ea, Ea):
            e = ea
            code = [0xFE00 | f | ea.w, x] + ea.ext + [JMP]
            if ea.pc:
                code += words_(a)
            ra = NONE
        elif ea == 'q':
            code, ra = [0xFE3C | f, x] + words_(a) + [JMP], NONE
        elif ea == 'w':
            assert len(set(words_(a))) == 1
            code, ra = [0xFF3C | f, x, words_(a)[0], JMP], NONE
        else:
            code, ra = [0xFE00 | f | ea >> 4 << 8 | ea & 15, x, JMP], ea
        dst = (ra if st else rd)
        if isinstance(ea, Ea) and ea.ext:        # an index register must keep its value
            assert not {3, 6} & {rb, rd}, s.name
        s.raw(code, a, b, d, res, ra, rb, rd, dst, flags, e, note)


# -------------------------------------------------------------- the values
CB = [0x00, 0x01, 0x7F, 0x80, 0xFE, 0xFF]
CW = [0x0000, 0x0001, 0x00FF, 0x0100, 0x7FFF, 0x8000, 0xFFFE, 0xFFFF]


def values(cls, R):
    """(a, b, d) such that every pair of corner values meets in every lane
    (byte, word), every row of the truth table in every bit (bits), every
    bit moves alone (c2p)"""
    q = lambda: R.getrandbits(64)
    out = []
    if cls == 'b':
        st = R.sample(range(36), 8)
        for k in range(36):
            p = [divmod((k + o) % 36, 6) for o in st]
            out.append((from_bytes([CB[x] for x, _ in p]), from_bytes([CB[y] for _, y in p]), q()))
        # a carry, a borrow or an equal pair beside every lane
        for x, y, u, v in ((0xFF, 0x01, 0, 0), (0x00, 0x00, 0xFF, 0x01), (0x01, 0x00, 0x80, 0x80), (0x80, 0x80, 0x01, 0)):
            out.append((from_bytes([x, u] * 4), from_bytes([y, v] * 4), q()))
    elif cls == 'w':
        st = R.sample(range(64), 4)
        for k in range(64):
            p = [divmod((k + o) % 64, 8) for o in st]
            out.append((from_words([CW[x] for x, _ in p]), from_words([CW[y] for _, y in p]), q()))
        out += [(0x1200120034003400, 0x3400120012003400, q()), (0x0012003400120034, 0x0034001200120034, q())]
    elif cls == 'bits':
        for k in range(8):
            rot = lambda b: from_bytes([(b << k | b >> (8 - k)) & 255] * 8)
            out.append((rot(0xF0), rot(0xCC), rot(0xAA)))
        out += [(0, 0, M64), (M64, 0, M64), (0, M64, M64), (M64, M64, 0)]
        for k in range(8):                       # each byte alone
            out.append((0xFF << 8 * k, M64 ^ 0xFF << 8 * k if k & 1 else M64, q()))
        out += [(q(), q(), q()) for _ in range(12)]
    elif cls == 'shift':                         # every count; the bits above it do not count
        out = [(q() & ~63 | k, [M64, q(), 1 << 63 | 1][k % 3], q()) for k in range(64)]
    elif cls == 'color':
        AL = [0, 1, 0x40, 0x7F, 0x80, 0xFE, 0xFF]
        for k in range(56):
            a = [AL[k % 7], *(R.choice(CB) if k & 8 else R.randrange(256) for _ in 'rgb'), AL[(k + 1 + k // 7) % 7],
                 *(R.choice(CB) if k & 16 else R.randrange(256) for _ in 'rgb')]
            out.append((from_bytes(a), from_bytes([R.choice(CB) if k & 32 else R.randrange(256) for _ in range(8)]), q()))
    elif cls == 'c2p':
        out = [(1 << k, 0, q()) for k in range(64)]
        out += [(q(), 0, q()) for _ in range(4)]
    return out


def alu_file(name, seed):
    opc, f, cls = ALU[name]
    s = File(name, seed)
    R = s.R
    nob = name in NO_B

    def one(ea, rb, rd, a, b, d, note=''):
        if not isinstance(ea, (Ea, str)):        # aliases: the last one written wins
            r = {rd: d}
            r[rb] = b
            r[ea] = a
            a, b, d = r[ea], r[rb], r[rd]
        elif rb == rd:
            d = b
        if name == 'PMULA':                      # alpha 255 and an alpha in b as well: UNDEF
            for i in (0, 32):
                if a >> i + 24 & 255 == 255 and b >> i + 24 & 255:
                    if ea == rb:
                        a = b = a ^ 1 << i + 24
                    else:
                        b &= ~(255 << i + 24)
                    d = a if ea == rd else b if rb == rd else d
        s.op(opc, ea, NONE if nob else rb, rd, a, 0 if nob else b, d, f(a, b, d), note=note)
    for a, b, d, r in PRM.get(name, []):
        one(0, 1, 2, a, b, d, "the PRM's example")
    for k, (a, b, d) in enumerate(values(cls, R)):
        if k & 1:
            rb, rd = MREGS[(k // 2) % len(MREGS)]
            one(MEM[(k // 2) % len(MEM)], rb, rd, a, b, d)
        else:
            one(*REGS[(k // 2) % len(REGS)], a, b, d)
    # random corners for the rest
    c = lambda: from_bytes([R.choice(CB + [R.randrange(256)]) for _ in range(8)])
    for ea in (ABSL, ABSW, SPPI, SPPD, PC16, PC8, PCF, 'q'):
        rb, rd = R.choice(MREGS)
        one(ea, rb, rd, c(), c(), c())
    rb, rd = R.choice(MREGS)
    one('w', rb, rd, R.choice([0x1234, 0x80FF, 0x7F01]) * 0x0001000100010001, c(), c())
    for ra, rb, rd in (ALIAS if not nob else [x for x in ALIAS if x[0] == x[2]]):
        one(ra, rb, rd, c(), c(), c(), 'the same register twice')
    for r in (4, 26):
        one(MEM[r % 3], r, r, c(), c(), c(), 'the same register twice')
    return s


def vperm_file(name, seed):
    s = File(name, seed)
    q = lambda: s.R.getrandbits(64)

    def one(ra, rb, rd, pat, a, b, note=''):
        r = {rd: q()}
        r[rb] = b
        r[ra] = a
        a, b, d = r[ra], r[rb], r[rd]
        s.raw([0xFE3F | ra >> 4 << 8 | rb >> 4 << 7 | rd >> 4 << 6, (rb & 15) << 12 | (rd & 15) << 8 | ra & 15,
               pat >> 16, pat & 0xFFFF, JMP], a, b, d, vperm(pat, a, b), ra, rb, rd, rd, note=note)
    one(0, 9, 14, *VPEX[:3], "the PRM's example")
    A, B = 0x8001020304050607, 0xF0E9DACBBCAD9E8F       # sixteen different bytes
    for k in range(32):                                  # every source byte at every position
        pat = int(''.join('%x' % ((k + p * (3 if k < 16 else 11)) % 16) for p in range(8)), 16)
        one(*REGS[k % 16], pat, A, B)
    for pat in (0x01234567, 0x89ABCDEF, 0, 0xFFFFFFFF, 0x08192A3B, 0x4C5D6E7F):
        one(*s.R.choice(REGS), pat, q(), q())
    for ra, rb, rd in ALIAS:
        for _ in range(2):
            one(ra, rb, rd, s.R.getrandbits(32), q(), q(), 'the same register twice')
    return s


def store_file(name, seed):
    opc, mf = STORES[name]
    s = File(name, seed)
    R = s.R
    q = lambda: R.getrandbits(64)
    N = [0x8001020304050607, 0xF1E2D3C4B5A69788]   # no two bytes alike
    vals = []                                    # (b, d, mode)
    if name == 'STORE':
        vals = [(v, 0, 0) for v in [N[0], N[1], 0, M64] + [q() for _ in range(28)]]
    elif name == 'STOREM':
        ms = [0x7C, 0, 0xFF, 0xAA, 0x55] + [1 << i for i in range(8)] + [255 ^ 1 << i for i in range(8)] + \
             [0xF0, 0x0F, 0xC3, 0x3C, 0x18, 0xE7] + [R.randrange(256) for _ in range(12)]
        vals = [(R.choice(N), q() & ~255 | m, 0) for m in ms]
    elif name == 'STOREILM':
        ms = [0xD9, 0, 0xFF, 0xAA, 0x55] + [1 << i for i in range(8)] + [255 ^ 1 << i for i in range(8)] + \
             [0xF0, 0x0F, 0xC3, 0x3C, 0x18, 0xE7] + [R.randrange(256) for _ in range(10)]
        # only the lsb of each byte counts
        vals = [(R.choice(N), sum((R.choice([0, 0xFE, R.randrange(128) * 2]) | m >> i & 1) << 8 * i for i in range(8)), 0)
                for m in ms] + [(N[0], h('FEFEFEFEFEFEFEFE'), 0), (N[1], M64, 0)]
    elif name == 'STOREC':
        cs = [3, -1, 0, 1, 2, 4, 5, 6, 7, 8, 9, 0x7FFFFFFF, -0x80000000, 10, 15, 16, 0x100, 0x10000, 0x40000000, -8, -7, -9,
              0x101, -0x7FFFFFFF, 0x7FFFFFF8]
        for up in (0, None, M64 >> 32):           # count is the lower long word
            vals += [(R.choice(N), (R.getrandbits(32) if up is None else up) << 32 | c & 0xFFFFFFFF, 0)
                     for c in (cs if up is None else cs[:11])]
    else:
        L = [0x80000000, 0x7FFFFFFF, 0xFFFFFFFF, 0x00800080, 0x80808080, 0x7F808080]
        for i, x in enumerate(L):
            vals += [(x << 32 | L[(i + 1) % 6], 0, i % 2 * 4), (x << 32 | L[i - 2], 0, 8 + i % 2 * 4)]
        for x in (0, M64, 0x0100000000000080, 0x0001020003040500, 0xFF00FF00FF00FF00, 0x0080004000200010, 0x8000400020001000,
                  0x00FFFFFFFFFFFF00, 0xF81FF81F001FF800):
            vals.append((x, 0, [1, 5, 9, 13][len(vals) % 4]))
        G = [0xF81F, 0xF81E, 0x781F, 0xF01F, 0xF81F, 0x1FF8, 0xF80F, 0xF81F, 0xF81F, 0xFFFF, 0x001F, 0xF800, 0xF89F, 0xF85F,
             0xF83F, 0xF81D, 0xF81B, 0xF817, 0xFC1F, 0xFA1F, 0xF91F, 0xF81F, 0xE81F, 0xD81F, 0xB81F, 0x0000, 0xF81F, 0xF81F]
        for i in range(0, len(G), 4):
            vals += [(from_words(G[i:i + 4]), 0, [2, 6, 10, 14][i // 4 % 4])]
        vals += [(0xF81FF81FF81FF81F, 0, 2)] + \
                [(from_words([0xF81F if j == i else 0x1234 + j for j in range(4)]), 0, 2) for i in range(4)]
        W = [0x8000, 0x7FFF, 0x0080, 0xFFFF, 0x0000, 0x7F80, 0x8001, 0x807F]
        for k in range(8):
            vals.append((from_words([W[(k + o) % 8] for o in (0, 3, 5, 6)]), 0, [3, 7, 11, 15][k % 4]))
    prm = [(b, d, d if name == 'STOREM3' else 0, h(r)) for n, b, d, r in PRMST if n == name]
    m3 = name == 'STOREM3'
    hasd = name not in ('STORE', 'STOREM3')

    def one(ea, rb, rd, b, d, mode, old=None, note=''):
        old = q() if old is None else old
        reg = not isinstance(ea, Ea)
        if reg:
            r = {ea: old}
            if hasd: r[rd] = d
            r[rb] = b
            old, b, d = r[ea], r[rb], r[rd] if hasd else 0
        elif hasd and rb == rd:
            d = b
        mask = [True] * 8 if reg else mf(b, d, mode)  # no masking when the destination is a register
        s.op(opc, ea, rb, rd if hasd else NONE, old, b, d if hasd else mode, merged(b, old, mask), st=True,
             rdf=mode if m3 else None if hasd else 0, note=note)
    for b, d, m, r in prm:
        one(MEM[0], 0, 1, b, d, m, E8, "the PRM's example")
        assert struct.unpack('>Q', s.cases[-1][0][48:56])[0] == r
    # the instruction's own patterns: one per addressing mode in turn
    for k, (b, d, m) in enumerate(vals):
        rb, rd = MREGS[k % len(MREGS)]
        one(MEM[(k * 5 + k // len(MEM)) % len(MEM)], rb, rd, b, d, m)
    for ea in (ABSL, ABSW, SPPI, SPPD):
        rb, rd = R.choice(MREGS)
        b, d, m = R.choice(vals)
        one(ea, rb, rd, b, d, m)
    if hasd:                                     # b and the mask the same register
        for r in (2, 13, 27):
            one(MEM[r % 3], r, r, q(), 0, 0, note='the same register twice')
    b, d, m = [v for v in vals if not all(mf(*v))][-1] if name != 'STORE' else vals[0]
    for k in (0, 1, 2, 3, 4, 7, 13):              # to a register: no mask
        ra, rb, rd = REGS[k]
        one(ra, rb, rd, b, d, m)
    if hasd:
        one(9, 4, 9, q(), d, m, note='the same register twice')
        one(4, 4, 20, q(), d, m, note='the same register twice')
    return s


def pack_file(name, seed):
    """b and d, both sources, to <vea>"""
    opc, f = PACKS[name]
    s = File(name, seed)
    R = s.R
    q = lambda: R.getrandbits(64)

    def one(ea, rb, rd, b, d, note=''):
        r = {ea: q()} if not isinstance(ea, Ea) else {}
        r[rd] = d
        r[rb] = b                                        # aliases: the last one written wins
        old = r[ea] if not isinstance(ea, Ea) else q()
        s.op(opc, ea, rb, rd, old, r[rb], r[rd], f(r[rb], r[rd]), st=True, note=note)
    one(MEM[0], 0, 1, *PKEX[name][:2], "the PRM's example")
    if name == 'PACKUSWB':
        C = [0, 1, 0x7F, 0x80, 0xFE, 0xFF, 0x100, 0x101, 0x7FFF, 0x8000, 0x80FF, 0xFFFF, 0xFF00, 0x1000, 0x0200, 0x4080]
        vals = [(from_words([C[(k + 5 * j) % 16] for j in range(4)]), from_words([C[(k + 3 + 7 * j) % 16] for j in range(4)])) for k in range(16)] + \
               [(1 << k | 1 << (k + 17), 1 << 63 - k | 1 << 46 - k) for k in range(16)]
    else:                                                # every bit alone, then all but one
        vals = [(1 << k | 1 << 32 + (k + 7) % 32, 1 << (k + 13) % 32 | 1 << 32 + (k + 22) % 32) for k in range(32)] + \
               [(M64 ^ 1 << k ^ 1 << 32 + (k + 9) % 32, M64 ^ 1 << (k + 17) % 32 ^ 1 << 32 + (k + 26) % 32) for k in range(0, 32, 3)]
    for k, (b, d) in enumerate(vals + [(q(), q()) for _ in range(12)]):
        if k & 1:
            one(MEM[(k // 2) % len(MEM)], *MREGS[(k // 2) % len(MREGS)], b, d)
        else:
            one(*REGS[(k // 2) % len(REGS)], b, d)
    for ea in (ABSL, ABSW, SPPI, SPPD):
        one(ea, *R.choice(MREGS), q(), q())
    for ra, rb, rd in ALIAS:
        one(ra, rb, rd, q() & 0x81FF81FF81FF81FF, q(), 'the same register twice')
    one(MEM[1], 13, 13, q(), q(), 'the same register twice')
    return s


def bg(r):
    """what the runner puts in register r (ammxrun.i)"""
    return h('83C3A3E300000005') if r == 3 else h('86C6A6E60003FFF0') if r == 6 else 0x80C0A0E090D0B0F0 + r * 0x0101010101010101


def pair_file(name, seed):
    """two results.  A case checks one; its code puts the other register back
    (load #imm), so each value set comes twice"""
    s = File(name, seed)
    R = s.R
    q = lambda: R.getrandbits(64)
    tr = name in TRANS

    def one(ea, rb, rd, a, b, note='', only=None):
        for k in (0, 1) if only is None else (only,):
            reg = not isinstance(ea, (Ea, str))
            r = {i: bg(i) for i in range(32)}
            old = q()
            r[rd + k] = old
            if rb >= 0: r[rb] = b
            if reg: r[ea] = a
            if tr:                                       # <vea>, b and d's place: three of the four
                g = ea & ~3
                opc, lo = TRANS[name]
                out = trans([r[g + i] for i in range(4)], lo)
                code = [0xFE00 | g >> 4 << 8 | g & 15 | rd >> 4 << 6, (rd & 15) << 8 | opc]
            else:
                opc, f = PAIRS[name]
                x = r[ea] if reg else a
                out = f(x, r[rb] if rb >= 0 else 0)
                w = ea.w if isinstance(ea, Ea) else 0x3C | 0x100 * (ea == 'w') if not reg else ea >> 4 << 8 | ea & 15
                code = [0xFE00 | w | max(rb, 0) >> 4 << 7 | rd >> 4 << 6, (max(rb, 0) & 15) << 12 | (rd & 15) << 8 | opc]
                code += ea.ext if isinstance(ea, Ea) else [words_(a)[0]] if ea == 'w' else words_(a) if ea == 'q' else []
            o = rd + 1 - k                               # the other one: back to what it was
            code += [0xFE3C | o >> 4 << 6, (o & 15) << 8 | 1] + words_(r[o]) + [JMP]
            s.raw(code, r[ea] if reg else a, r[rb] if rb >= 0 else 0, r[rd + k], out[k], ea if reg else NONE, rb, rd + k, rd + k, 0,
                  ea if isinstance(ea, Ea) else None, note)
    if tr:
        for g in range(0, 32, 4):                        # which two of the group get values of their own
            for j, rd in enumerate(((g + 10) % 32, g, g + 2)):
                x, y = ((0, 1), (2, 3), (1, 2), (3, 0))[(g // 4 + j) % 4]
                one(g + x, g + y, rd, q(), q(), 'the pair on the group' if j else '')
        return s
    n = NONE if name == 'UNPACK1632' else 0
    if name == 'BFLYB':
        vals = [(h('0404040314040588'), h('00FF7F3374556677'))] + \
               [(from_bytes([CB[(k + 5 * j) % 6] for j in range(8)]), from_bytes([CB[(k // 6 + k + 3 * j + j // 2) % 6] for j in range(8)])) for k in range(15)]
    elif name == 'BFLYW':
        vals = [(from_words([CW[(k + 3 * j) % 8] for j in range(4)]), from_words([CW[(k * 3 + 5 * j + k // 8) % 8] for j in range(4)])) for k in range(16)]
    else:                                                # only 0 and all ones in a component: what the page defines
        C = [0, 0xF800, 0x07E0, 0x001F, 0xFFE0, 0x07FF, 0xF81F, 0xFFFF]
        vals = [(h('F80007E0F81F001F'), 0)] + [(from_words([C[(k + j * (k // 8 + 3)) % 8] for j in range(4)]), 0) for k in range(15)]
    for k, (a, b) in enumerate(vals):
        if k & 1:
            rb, rd = MREGS[k // 2]
            one(MEM[(k + 1) % len(MEM)], n or rb, (rd & ~1) if rd | 1 not in (3, 7) and rb | 1 != rd | 1 else 26, a, b)
        else:
            ra, rb, rd = REGS[k // 2]
            one(ra, n or rb, rd & ~1, a, b)
    a, b = vals[5]
    for ea in (ABSL, SPPI, SPPD, 'w'):
        one(ea, n or 11, 20, a if ea != 'w' else 0x07FF07FF07FF07FF, b, only=0 if ea != 'w' else None)
    for ra, rb, rd in ((4, 9, 4), (5, 9, 4), (12, 18, 18), (12, 19, 18), (24, 25, 24), (25, 24, 24), (7, 7, 6)):
        one(ra, n or rb, rd, a, b, 'a source in the pair')
    return s


def minterm_file(name, seed):
    """a group of four registers, two of them with values of their own, to d"""
    s = File(name, seed)
    q = lambda: s.R.getrandbits(64)
    for g in range(0, 32, 4):
        for j, rd in enumerate(((g + 9) % 32, (g + 18) % 32, (g + 31) % 32, g, g + 1, g + 2, g + 3)):
            x, y = ((0, 3), (1, 3), (2, 3), (3, 0), (1, 2), (3, 1))[(g // 4 + j) % 6]
            r = {i: bg(i) for i in range(32)}
            a, b, d = q(), q(), q()
            r[rd] = d                                    # aliases: the last one written wins
            r[g + y], r[g + x] = b, a
            s.raw([0xFE00 | g >> 4 << 8 | g & 15 | rd >> 4 << 6, (rd & 15) << 8 | 0x2A, JMP], r[g + x], r[g + y], r[rd],
                  minterm(*(r[g + i] for i in range(4))), g + x, g + y, rd, rd, note='to a register of the group' if j > 2 else '')
    for t in range(8):                                   # one row of the table
        s.raw([0xFE04, 0x092A, JMP], q(), 1 << t, q(), 0, 5, 7, 9, 9)
        rec, note = s.cases[-1]
        a = struct.unpack('>Q', rec[24:32])[0]
        s.cases[-1] = rec[:48] + struct.pack('>Q', minterm(bg(4), a, bg(6), 1 << t)) + rec[56:], 'row %d of the table alone' % t
    return s


def index_file(name, seed):
    """LOADI, STOREI: the number of the register is in a register"""
    s = File(name, seed)
    R = s.R
    q = lambda: R.getrandbits(64)
    load = name == 'LOADI'

    def one(ea, r, ri, note=''):
        """r: the register, ri: the one with its number"""
        v, old, n = q(), q(), inum(r)
        if not load:
            n |= q() & ~63                               # "value is modulo 64"
        if r == ri:
            v = v if load else n
            old = n
        reg = not isinstance(ea, Ea)
        w = ea >> 4 << 8 | ea & 15 if reg else ea.w
        code = [0xFE00 | w | ri >> 4 << (6 if load else 7), 0x1000 | (ri & 15) << 8 | 1 if load else (ri & 15) << 12 | 0x104]
        code += [JMP] if reg else ea.ext + [JMP]
        if load:
            s.raw(code, v, old, n, v, ea if reg else NONE, r, ri, r, 0, None if reg else ea, note)
        else:
            s.raw(code, old, v, n, v, ea if reg else NONE, r, ri, ea if reg else NONE, 0, None if reg else ea, note)
    for r in range(32):                                  # an index register of a memory operand keeps its value
        ri = [9, 1, 16, 26, 4, 12, 0, 21][r % 8]
        ea = MEM[(r * 5 + r // 16) % 16]
        if r in (3, 6) and ea.ext:
            ea = MEM[r % 3]
        one(ea, r, ri if ri != r else 30)
        if r % 3 == 0:
            one((r + 13) % 32, r, ri if ri not in (r, (r + 13) % 32) else 31)
    for r in (2, 13, 27):
        one(MEM[r % 3], r, r, 'the register with its own number')
    if load:                                             # An, Bn: the lower long word
        for r in range(5):
            v, d = q(), q()                              # exg d2,ar; loadi (a5),e4; exg d2,ar
            s.raw([0xC588 | r, 0xFE15, 0x1C01, 0xC588 | r, JMP], v, 8 + r, d, d >> 32 << 32 | v & 0xFFFFFFFF, NONE, 12, 2, 2,
                  0, Ea(2, 5), note='to a%d' % r)
        for r in range(8):
            v, d = q(), q()                              # loadi (a0)+,d1; move.l br,d2
            s.raw([0xFE18, 0x1101, 0x1408 | r, JMP], v, 16 + r, d, d >> 32 << 32 | v & 0xFFFFFFFF, NONE, 1, 2, 2,
                  F_NOCC, Ea(3, 0, delta=8, an=0), note='to b%d' % r)
    return s


def bbase_file(name, seed):
    """a B register as the base of every addressing mode; it goes back to An afterwards"""
    s = File(name, seed)
    R = s.R
    q = lambda: R.getrandbits(64)
    n = 0
    for o in ('LOAD', 'STORE', 'PADDB', 'STOREM', 'PMULA', 'PACKUSWB'):
        for ea in MEM:
            r, bn = ea.w & 7, n % 8                      # lea (ar),bn; op; exg d2,ar; move.l bn,d2; exg d2,ar
            rb, rd = MREGS[(n + n // 16) % len(MREGS)]
            n += 1
            a, b, d = q(), q(), q()
            if o in ALU:
                opc, f, _ = ALU[o]
                res, dst, w2 = f(a, b, d), rd, (0 if o in NO_B else rb & 15) << 12 | (rd & 15) << 8
            else:
                opc, f = {**STORES, **PACKS}[o]
                res, dst, w2 = f(b, d) if o in PACKS else merged(b, a, f(b, d, 0)), NONE, (rb & 15) << 12 | (rd & 15) << 8
            db = rb >> 4 << 7
            if o == 'STORE':
                w2 &= 0xF000
            if o == 'LOAD':
                db = 0
            if o == 'PMULA':
                a &= ~(1 << 56 | 1 << 24)                # no alpha 255
                res = f(a, b, d)
            s.raw([0x4150 | bn << 9 | r, 0xFF00 | db | (rd >> 4 << 6 if o != 'STORE' else 0) | ea.w & 0x38 | bn, w2 | opc] + ea.ext +
                  [0xC588 | r, 0x1408 | bn, 0xC588 | r, JMP], a, b, d, res, NONE, rb, rd, dst, F_NOCC, ea, '%s, base b%d' % (o, bn))
    return s


def trap_file(name, seed):
    """forms outside the subset: line F, its frame, nothing changed"""
    s = File(name, seed)
    R = s.R
    L = []
    if name == 'TRAPOP':
        for o in (0x00, 0x02, 0x03, 0x0D, 0x0E, 0x0F, 0x1E, 0x1F, 0x27, 0x2A,
                  0x2B, 0x3A, 0x3B, 0x3C, 0x3D, 0x3E, 0x3F, 0x40, 0x41, 0x50, 0x60, 0x6C, 0x7F, 0x81, 0x84, 0x90,
                  0xA8, 0xFF):
            m = [0x10, 0x01, 0x1C, 0x25][len(L) % 4]
            L.append(([0xFE00 | m, 0x1200 | o, 0x4E71, 0x4E71], 'opcode $%02X' % o))
        L += [([0xFE90, 0x1101], 'LOADI, B set'), ([0xFE50, 0x1104], 'STOREI, D set'), ([0xFE3C, 0x1104, 0, 1], 'STOREI #imm'),
              ([0xFE10, 0x4101], 'SPLATB (a0),d1'), ([0xFE10, 0xC101], 'SPLATW'), ([0xFE10, 0x8101], 'SPLATL'),
              ([0xFE10, 0x1204], 'STORE, bit 9'), ([0xFE3A, 0x1104, 4], 'STOREI d16(pc)'),
              ([0xFE05, 0x0202], 'TRANSHI d5'), ([0xFE06, 0x0203], 'TRANSLO d6'), ([0xFE14, 0x0202], 'TRANSHI (a4)'),
              ([0xFE04, 0x0302], 'TRANSHI to d3'), ([0xFE84, 0x0203], 'TRANSLO, B set'), ([0xFE3C, 0x0203], 'TRANSLO #'),
              ([0xFE10, 0x131D], 'BFLYW to d3'), ([0xFE00, 0x131D], 'BFLYW to d3'), ([0xFE10, 0x031E], 'UNPACK1632 to d3'),
              ([0xFE80, 0x021E], 'UNPACK1632, B set'), ([0xFE04, 0x1203], 'TRANSILO'), ([0xFE3F, 0x1210, 0x0123, 0x4567], 'mode 7.7, opcode $10 (VPERM: 0a)'),
              ([0xFE3F, 0x1281, 0x0123, 0x4567], 'mode 7.7, opcode $81 (VPERM: 0a)'), ([0xFE30, 0x123E, 0x8000 | 0x1008], 'TEX'),
              ([0xFE30, 0x123F, 0x8000 | 0x1008], 'REX'), ([0xFE18, 0x131C], 'BFLYB to d3'),
              ([0xFE01, 0x022A], 'MINTERM d1'), ([0xFE80, 0x022A], 'MINTERM, B set'), ([0xFE1D, 0x022A], 'MINTERM (a5)+')]
    elif name == 'TRAPBN':
        for w, x in ((0x38, [0x1000]), (0x39, [0, 0x1000]), (0x3A, [4]), (0x3B, [0x1000])):
            for o in (0x0201, 0x1210, 0x1229, 0x1004, 0x1225, 0x1101, 0x1104):
                L.append(([0xFF00 | w, o] + x, 'A = 1 with mode %d.%d, opcode $%02X' % (w >> 3, w & 7, o & 255)))
    else:
        for w, x, t in ((0x3A, [4], 'd16(pc)'), (0x3B, [0x1000], 'd8(pc,d1)'), (0x3B, [0x1120, 8], 'full (pc)'),
                        (0x3C, [0, 1, 2, 3], '#imm.q'), (0x13C, [0x1234], '#imm.w')):
            for n, o in (('STORE', 0x1004), ('STOREM', 0x1205), ('STOREC', 0x1224), ('STOREILM', 0x1225),
                         ('STOREM3', 0x1126), ('PACKUSWB', 0x1206), ('PACK3216', 0x1207)):
                L.append(([0xFE00 | w, o] + x, '%s d1,%s' % (n, t)))
        for w in (0x3D, 0x3E):
            for o in (0x0201, 0x1210, 0x1004):
                L.append(([0xFE00 | w, o], 'mode 7.%d, opcode $%02X' % (w & 7, o & 255)))
    for code, note in L:
        code = code + [0x4E71] * (6 - len(code)) + [JMP]
        s.raw(code, R.getrandbits(64), R.getrandbits(64), R.getrandbits(64), 0, 0, 1, 2, NOREG, F_LINEF, note=note)
    return s


def mix_file(name, seed):
    """AMMX beside integer code: a = D0 and (A0), b = D1, d = D2 -> D2"""
    s = File(name, seed)
    R = s.R
    lo, U = 0xFFFFFFFF, M64 ^ 0xFFFFFFFF
    sw = lambda x: (x << 16 | x >> 16) & lo
    P = ALU['PADDB'][1]
    W = ALU['PADDW'][1]
    L = [([0x74FF], 'moveq #-1,d2', lambda a, b, d: d & U | lo),
         ([0x2400], 'move.l d0,d2', lambda a, b, d: d & U | a & lo),
         ([0xD481], 'add.l d1,d2', lambda a, b, d: d & U | (b + d) & lo),
         ([0x3400], 'move.w d0,d2', lambda a, b, d: d & U | d & 0xFFFF0000 | a & 0xFFFF),
         ([0x1400], 'move.b d0,d2', lambda a, b, d: d & ~255 | a & 255),
         ([0x4282], 'clr.l d2', lambda a, b, d: d & U),
         ([0x2410], 'move.l (a0),d2', lambda a, b, d: d & U | a >> 32),
         ([0x4CD0, 0x0004], 'movem.l (a0),d2', lambda a, b, d: d & U | a >> 32),
         ([0x4842], 'swap d2', lambda a, b, d: d & U | sw(d & lo)),
         ([0xE18A], 'lsl.l #8,d2', lambda a, b, d: d & U | (d << 8) & lo),
         ([0x4C00, 0x2000], 'mulu.l d0,d2', lambda a, b, d: d & U | (a & lo) * (d & lo) & lo),
         ([0x2400, 0xFE02, 0x1211], 'move.l d0,d2; paddw d2,d1,d2', lambda a, b, d: W(d & U | a & lo, b, 0)),
         ([0xFE00, 0x1210, 0xD481], 'paddb d0,d1,d2; add.l d1,d2',
          lambda a, b, d: P(a, b, 0) & U | (P(a, b, 0) + b) & lo),
         ([0xFE00, 0x120A, 0x2402], 'peor d0,d1,d2; move.l d2,d2', lambda a, b, d: a ^ b),
         ([0xFE00, 0x1210, 0xFE00, 0x2212], 'paddb d0,d1,d2; psubb d0,d2,d2', lambda a, b, d: b),
         ([0xFE00, 0x120A, 0xFE00, 0x220A], 'peor d0,d1,d2; peor d0,d2,d2', lambda a, b, d: b),
         ([0xFE02, 0x2210, 0xFE02, 0x2210, 0xFE02, 0x2210], 'paddb d2,d2,d2 three times',
          lambda a, b, d: from_bytes([x * 8 & 255 for x in bytes_(d)])),
         ([0x600C, 0xFE3C, 0x0201, 0x1111, 0x2222, 0x3333, 0x4444], 'bra over a load #,d2', lambda a, b, d: d),
         ([0xB080, 0x6704, 0xFE00, 0x0201], 'cmp.l d0,d0; beq over a load d0,d2', lambda a, b, d: d),
         ([0xFE10, 0x0201, 0x2410], 'load (a0),d2; move.l (a0),d2', lambda a, b, d: a & U | a >> 32),
         ([0xFE00, 0x120A, 0x4842], 'peor d0,d1,d2; swap d2', lambda a, b, d: (a ^ b) & U | sw((a ^ b) & lo)),
         ]
    for r in range(3):
        for code, note, f in L:
            a, b, d = [R.getrandbits(64) for _ in range(3)]
            s.raw(code + [JMP], a, b, d, f(a, b, d), 0, 1, 2, 2, F_NOCC, note=note)
    return s


# ------------------------------------------------- 68080 integer additions
MACS = {'MAAC': (0, 1, None), 'MSAC': (3, -1, None), 'MAAAC': (0, 1, 1), 'MASAC': (1, 1, -1), 'MSSAC': (3, -1, -1)}


def s32(v):
    return v - (1 << 32) if v >> 31 else v


def macl(acc, name, x, y, scale, A, B):
    """acc: two 48-bit accumulators, the product's bits 63-24 below 8 bits of
    room (mac.md's example); scale 1 up, 3 down, then add or subtract"""
    p = s32(x) * s32(y)
    p = {0: p, 1: p * 2, 3: p >> 1}[scale] >> 24
    _, fa, fb = MACS[name]
    for n, f in ((A, fa), (B, fb)):
        if f:
            acc[n] = (acc[n] + f * p) % (1 << 48)


def scale_clear(x, y, scale):
    """is x * y, scaled, the same whether Dn (y) is scaled, the product, or
    the product's upper 40 bits?"""
    f = (lambda v: v * 2) if scale == 1 else (lambda v: v >> 1)
    x, y = s32(x), s32(y)
    dn = s32(f(y) & 0xFFFFFFFF)
    return f(y) == dn and x * dn >> 24 == f(x * y) >> 24 == f(x * y >> 24)


def ea_long(ea, before=0):
    """the same operand for a long word, `before` bytes further into the code"""
    return Ea(ea.w >> 3, ea.w & 7, ea.ext, ea.pre // 2 if ea.delta else ea.pre, ea.delta // 2, ea.an, ea.cell, ea.flags,
              ea.fix and ea.fix + before, ea.pc)


def mac_file(name, seed):
    s = File(name, seed)
    R = s.R
    ty, _, two = MACS[name]
    U = M64 ^ 0xFFFFFFFF
    RD = [0x4E7A, 0x281C], [0x4E7A, 0x281D]              # movec acc0,d2  movec acc1,d2 (cleared after a read)
    x1 = lambda t, dn, sc, A, B: dn << 12 | t << 10 | 0x20 | B << 4 | sc << 2 | A
    V = [0, 1, 0xFFFFFFFF, 0x7FFFFFFF, 0x80000000, 0x00FFFFFF, 0x01000000, 0x00010000, 0xFFFF8000, 0x01020304, 0x00200030]
    val = lambda: R.choice(V) if R.random() < .5 else R.getrandbits(32)

    def case(ea, sc, A, B, rd, first=True, note='', twice=False):
        """both accumulators cleared; first: += D0 x D1 in both; then the
        instruction, <ea> x D1; then one accumulator read into D2.
        The page does not say if the scale applies to the product or to Dn, or
        where bits get lost: only values where that makes no difference."""
        while True:
            c = mac_case(ea, sc, A, B, rd, first, twice)
            if c:
                return s.raw(*c, note)

    def mac_case(ea, sc, A, B, rd, first, twice):
        a, b, d = val() << 32 | val(), R.getrandbits(32) << 32 | val(), R.getrandbits(64)
        acc = [0, 0]
        code = RD[0] + RD[1]
        if first:
            macl(acc, 'MAAAC', a & 0xFFFFFFFF, b & 0xFFFFFFFF, 0, 0, 1)
            code = code + [0x4C00, x1(0, 1, 0, 0, 1)]
        x, e = a >> 32, None
        if isinstance(ea, Ea):
            e = ea_long(ea, 8)
            w, ext = ea.w, ea.ext
        elif ea == 'pc':
            e, w, ext = Ea(7, 2, pc=True), 0x3A, [8]     # behind the movec and the jmp
        elif ea == 'i':
            w, ext = 0x3C, [x >> 16, x & 0xFFFF]
        else:
            w, ext, x = ea, [], (a, b)[ea] & 0xFFFFFFFF
        y = b & 0xFFFFFFFF
        if sc and not scale_clear(x, y, sc):
            return None
        macl(acc, name, x, y, sc, A, B)
        code = code + [0x4C00 | w, x1(ty, 1, sc, A, B)] + ext
        if twice:
            code, acc[rd] = code + RD[rd], 0
        code = code + RD[rd] + [JMP] + ([x >> 16, x & 0xFFFF] if ea == 'pc' else [])
        return code, a, b, d, d & U | acc[rd] >> 8 & 0xFFFFFFFF, 0, 1, 2, 2, 0, e
    pairs = ((0, 1), (1, 0)) if two else ((0, 0), (1, 1))
    for k in range(4):
        for sc in (0, 1, 3):
            for A, B in pairs:
                for rd in (0, 1):
                    case(MEM[0] if k & 1 else 0, sc, A, B, rd, k > 0, 'scale %d, accA %d, accB %d, acc%d read' % (sc, A, B, rd))
    for i, ea in enumerate(MEM + [ABSL, ABSW, SPPI, SPPD, 'pc', 'i', 1]):
        A, B = pairs[i & 1]
        case(ea, 0, A, B, A, False)
    for A, B in pairs:
        case(0, 0, A, B, A, False, 'read twice: 0', True)
    return s


def dbcc_file(name, seed):
    """DBcc.L: an odd displacement (used as if even), 32 bits counted"""
    s = File(name, seed)
    R = s.R
    lo = 0xFFFFFFFF

    def cond(cc, ccr):
        N, Z, V, C = [ccr >> i & 1 for i in (3, 2, 1, 0)]
        t = [1, not C and not Z, not C, not Z, not V, not N, N == V, not Z and N == V][cc >> 1]
        return bool(t) != bool(cc & 1)                   # (0 true, 1 false, 2 hi, 3 ls ...)

    def one(cc, cnt, long, note):
        """dbcc d2,1f; jmp (a6); 1: peor d0,d2,d2 (tells the taken branch)"""
        a, d = R.getrandbits(64), R.getrandbits(32) << 32 | cnt
        r = d
        if not cond(cc, s.ccr()):
            n = (cnt - 1) & lo if long else cnt & 0xFFFF0000 | (cnt - 1) & 0xFFFF
            r = d & ~lo | n
            if n & (lo if long else 0xFFFF) != (lo if long else 0xFFFF):
                r ^= a
        s.raw([0x50CA | cc << 8, 5 if long else 4, JMP, 0xFE00, 0x220A, JMP], a, 0, d, r, 0, NONE, 2, 2, note=note)
    for i, cc in enumerate(list(range(16)) * 3):
        one(cc, [2, 0, 0x10000, 0x20000, 1][i % 5], True, 'db.l, condition %d' % cc)
    for cnt in (0, 1, 2, 0xFFFF, 0x10000, 0x10001, 0x12340000, 0x7FFFFFFF, 0x80000000, 0xFFFF0000, lo):
        one(1, cnt, True, 'dbf.l, count $%08X' % cnt)
        one(1, cnt, False, 'dbf (word), count $%08X' % cnt)
    for cnt, w in ((0, 0xFFFF), (1, 0xFFFF), (7, 0xFFFF), (0x10002, 0xFFFF), (7, 0xFFFE), (0x10002, 0xFFFE)):
        d = R.getrandbits(32) << 32 | cnt                # a loop on itself
        s.raw([0x51CA, w, JMP], 0, 0, d, d & ~lo | (lo if w & 1 else cnt | 0xFFFF), NONE, NONE, 2, 2,
              note='dbf%s to itself, count $%X' % ('.l' if w & 1 else '', cnt))
    return s


LONGS = [0, 1, 0x7FFF, 0x8000, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, 0xFFFF8000, 0xFFFF7FFF, 0x00123456]
WORDS = [0, 1, 0x7FFF, 0x8000, 0xFFFF, 0x1234, 0xFEDC]


def add_ccr(x, y, X):
    """x + y: the long result and XNZVC"""
    r = x + y & 0xFFFFFFFF
    V = ~(x ^ y) & (x ^ r) & 1 << 31 != 0                # the same sign in, another one out
    return r, 17 * (x + y > 0xFFFFFFFF) | 8 * (r >> 31) | 4 * (r == 0) | 2 * V


def sub_ccr(x, y, X):
    """x - y: the long result and NZVC, X as it was (CMP)"""
    r = x - y & 0xFFFFFFFF
    V = (x ^ y) & (x ^ r) & 1 << 31 != 0
    return r, X | (x < y) | 8 * (r >> 31) | 4 * (r == 0) | 2 * V


def iw_file(name, seed):
    """ADDIW.L, CMPIW.L #data,<ea>: the word sign extended, a long operation"""
    s = File(name, seed)
    R = s.R
    lo = 0xFFFFFFFF
    add = name == 'ADDIWL'

    def one(ea, x, n, note=''):
        a, y = x << 32 | R.getrandbits(32), n | (0xFFFF0000 if n >> 15 else 0)
        r, ccx = (add_ccr if add else sub_ccr)(x, y, s.ccr() & 16)
        w = 0x06C0 if add else 0x4E00
        if isinstance(ea, Ea):
            s.raw([w | ea.w, n] + ea.ext + [JMP] + ([x >> 16, x & 0xFFFF] if ea.pc else []), a, 0, 0,
                  (r << 32 | a & lo) if add else a, NONE, NONE, NONE, NONE, 0, ea_long(ea), note, ccx)
        else:
            a = R.getrandbits(32) << 32 | x
            s.raw([w | ea, n, JMP], a, 0, 0, a & ~lo | (r if add else x), ea, NONE, NONE, ea, note=note, ccx=ccx)
    one(0, 0x00123456, 0x8001, "the PRM's example")
    for k in range(30):
        one(k % 8, LONGS[(k * 3 + k // 10) % 10], WORDS[k % 7])
    for k, (x, n) in enumerate(((0x7FFFFFFF, 1), (0x80000000, 0xFFFF), (0x80000000, 1), (0xFFFFFFFF, 0xFFFF), (0x7FFFFFFF, 0xFFFF),
                                (0xFFFF8000, 0x8000), (0x8000, 0x8000), (0x7FFF, 0x7FFF), (1, 0xFFFF), (0xFFFFFFFF, 1))):
        one(k % 8, x, n)
    for k, ea in enumerate(MEM * 2 + [ABSL, ABSW, SPPI, SPPD]):
        one(ea, R.choice(LONGS), R.choice(WORDS))
    return s


def extu_file(name, seed):
    """EXTUB.L, EXTUW.L Dn: zeros above the byte or word; X kept, N V C 0"""
    s = File(name, seed)
    w, m = (0x4BC0, 0xFF) if name == 'EXTUBL' else (0x4DC0, 0xFFFF)
    for k in range(40):
        v = [0xE3, 0, 0xFF, 0x80, 0x100, 0x8000, 0xFFFF, 0x10000, 0xFFFFFF00, 0xFFFF0000][k] if k < 10 else s.R.getrandbits(32)
        a = s.R.getrandbits(32) << 32 | v
        s.raw([w | k % 8, JMP], a, 0, 0, a & ~0xFFFFFFFF | v & m, k % 8, NONE, NONE, k % 8,
              ccx=s.ccr() & 16 | 4 * (v & m == 0))
    return s


def move16_file(name, seed):
    """MOVE16 (Ay)+,(Ax)+ at any address, and CAS.L, which shares its first
    word.  The 16 bytes written are the operand and the 8 bytes behind it."""
    s = File(name, seed)
    R = s.R
    q = lambda: R.getrandbits(64)
    lea = lambda n, d: [0x41E8 | n << 9 | n, d & 0xFFFF]  # lea d(an),an

    def out(code, a, src, note):
        s.raw(code, a, int.from_bytes(src[8:], 'big'), 0, int.from_bytes(src[:8], 'big'), NONE, NONE, NONE, NONE, F_BEHIND, note=note)
    pairs = ((0, 4), (4, 5), (5, 0), (5, 4))
    for k in range(50):                                  # from the code itself, somewhere else
        n, (y, x) = k % 5, pairs[k % 4]
        code = [0x41FA | y << 9, (2 * n - 2) & 0xFFFF, 0x0ED8 | y, 0x5418 | x]
        if k & 1:                                        # ax went up by 16
            code += lea(x, -16) + [0x2048 | y << 9 | x, JMP]
        else:                                            # and ay: ax - ay + the source
            code += [0x91C8 | x << 9 | y, 0x41FA | y << 9, (2 * n - 12) & 0xFFFF, 0xD1C8 | x << 9 | y, 0x2048 | y << 9 | x, JMP]
        code += [R.getrandbits(16) for _ in range(12 - len(code))]
        out(code, q(), struct.pack('>8H', *code[n:n + 8]), '(a%d)+,(a%d)+, from the code + %d' % (y, x, 2 * n))
    for k in range(12):                                  # cas.l d0,d1,<ea>
        x, up = R.choice(LONGS), R.getrandbits(32)
        c = x if k % 3 == 0 else R.choice(LONGS)
        ea = (MEM[0], MEM[1], MEM[8], MEM[2])[k % 4]
        a, b, d = x << 32 | R.getrandbits(32), q() & ~0xFFFFFFFF | up, q() & ~0xFFFFFFFF | c
        _, ccx = sub_ccr(x, c, s.ccr() & 16)
        s.raw([0x0EC0 | ea.w, 0x0040, JMP], a, b, d, up << 32 | a & 0xFFFFFFFF if x == c else d & ~0xFFFFFFFF | x,
              NONE, 1, 0, NONE if x == c else 0, 0, ea_long(ea), 'cas.l d0,d1,<ea>', ccx)
    return s


def move16l_file(name, seed):
    """the 68040's MOVE16, five forms, at any address (move16.md: "It no
    longer has any alignment restriction").  Aligned ones and others in turn;
    the source: 16 bytes of the case before (a file starts at a multiple of
    16, runs of 72 bytes), the first case's its own code."""
    s = File(name, seed)
    R = s.R
    pairs = ((0, 4), (4, 5), (5, 0), (5, 4))
    for k in range(90):
        form = k // 2 % 5 if k % 2 else 0 if k % 4 == 2 or k == 0 else R.randrange(5)   # then case k+1 has its memory in the data cache
        al = (0, 2, 3)[k // 10 % 3] if k % 2 else 1      # aligned: 0 nothing, 1 both, 2 the destination, 3 the source
        y, x = pairs[R.randrange(4)]
        at = -72 + 24 + (R.choice((0, 8, 16)) if al & 1 else R.choice([m for m in range(16) if m % 8]))
        at = at if k else 0
        off = 0 if al in (1, 2) else R.choice([o for o in range(-8, 16) if o])
        w = [0xF620, 0xF600, 0xF610, 0xF608, 0xF618][form]
        lea = lambda r, words: [0x41FA | r << 9, at - 2 * words - 2 & 0xFFFF]   # the source's address, `words` into the code
        abs_, back, code = [0, off & 15], [0x41E8 | x << 9 | x, 0xFFF0], lea(y, 0)
        if form == 0:                                    # (ay)+,(ax)+
            code += [w | y, 0x8000 | x << 12] + back + [0x2048 | y << 9 | x, JMP]
            e, note = Ea(2, 0, off=off), 'move16 (a%d)+,(a%d)+' % (y, x)
        elif form < 3:                                   # (ay)+,abs and (ay),abs; then ax - ay + what ay must be
            off &= 15
            code += [w | y] + abs_ + [0x91C8 | x << 9 | y]
            code += lea(y, len(code) - 8 * (form == 1)) + [0xD1C8 | x << 9 | y, 0x2048 | y << 9 | x, JMP]
            e, note = Ea(7, 1, flags=F_STATIC, fix=6, off=off), 'move16 (a%d)%s,abs' % (y, '+' * (form == 1))
        else:                                            # (ay),abs, then abs,(ax)+ or abs,(ax)
            code += [0xF610 | y] + abs_ + [w | x] + abs_ + (back if form == 3 else []) + [0x2048 | y << 9 | x, JMP]
            e, note = Ea(2, 0, fix=6 | 64, off=off), 'move16 (a%d),abs; move16 abs,(a%d)%s' % (y, x, '+' * (form == 3))
        code += [JMP] * (12 - len(code))
        src = struct.pack('>8H', *code[:8]) if k == 0 else s.cases[-1][0][72 + at:72 + at + 16]
        s.raw(code, R.getrandbits(64), int.from_bytes(src[8:], 'big'), R.getrandbits(64), int.from_bytes(src[:8], 'big'),
              NONE, NONE, NONE, NONE, F_BEHIND, e, '%s, source %s, off %d' % (note, 'code' if k == 0 else at, off))
    return s


def trapint_file(name, seed):
    """words beside the integer additions that are none of them: illegal instruction"""
    s = File(name, seed)
    q = lambda: s.R.getrandbits(64)
    for w, x, note in ((0x06C8, 1, 'ADDIW.L #1,a0'), (0x06FA, 1, 'ADDIW.L to d16(pc)'), (0x06FB, 1, 'ADDIW.L to d8(pc,xn)'),
                       (0x06FC, 1, 'ADDIW.L to an immediate'), (0x4E08, 1, 'CMPIW.L #1,a0'), (0x4E3C, 1, 'CMPIW.L an immediate'),
                       (0x0ED0, 0x5410, 'MOVE16 (a0),(a0)'), (0x0ED0, 0x5418, 'MOVE16 (a0),(a0)+'),
                       (0x0ED8, 0x5410, 'MOVE16 (a0)+,(a0)'), (0x0EE4, 0x5418, 'MOVE16 -(a4),(a0)+')):
        s.raw([w, x, 0x4E71, 0x4E71, JMP], q(), q(), q(), 0, 0, 1, 2, NOREG, F_ILLEG, note=note)
    return s


def undef_file(name, seed):
    """what this core does where the PRM says nothing"""
    s = File(name, seed)
    R = s.R
    q = lambda: R.getrandbits(64)
    # MOVE16 to an overlapping place: all is read before anything is written
    for k in range(32):
        n, a, (y, x) = k % 8 + 1, q(), ((0, 4), (4, 5), (5, 0), (5, 4))[k // 8]
        src = (b'abcdefgh' + a.to_bytes(8, 'big') + b'qrstuvwx')[8 - n:24 - n]   # what the runner puts there (ammxrun.i)
        s.raw([0x5188 | n % 8 << 9 | y, 0x0ED8 | y, 0x5418 | x, 0x41E8 | y << 9 | y, n - 16 & 0xFFFF, 0x41E8 | x << 9 | x, 0xFFF0, JMP],
              a, int.from_bytes(src[8:], 'big'), 0, int.from_bytes(src[:8], 'big'), NONE, NONE, NONE, NONE, F_BEHIND,
              note='move16 (a%d)+,(a%d)+ from %d bytes before the destination' % (y, x, n))
    # MACL's scale applies to the whole product
    for sc, x, y in ((1, 0x40000000, 0x40000001), (1, 0x01020304, 0x60000000), (1, 0x80000000, 0x7FFFFFFF), (3, 0x00FFFFFF, 0x201),
                     (3, 0x7FFFFFFF, 0xFFFFFFFF), (3, 0x12345679, 0x0BADF00D)):
        a, b, d, acc = x, y, q(), [0, 0]
        macl(acc, 'MAAC', x, y, sc, 0, 0)
        s.raw([0x4E7A, 0x281C, 0x4C00, 0x1020 | sc << 2, 0x4E7A, 0x281C, JMP], a, b, d, d & ~0xFFFFFFFF | acc[0] >> 8 & 0xFFFFFFFF,
              0, 1, 2, 2, note='maac d0,d1,acc0, scale %d' % sc)
    # UNPACK1632 with components between 0 and all ones: their upper bits again as the lower ones
    for k in range(10):
        a, rd = q(), 8 + 2 * (k % 4)
        r = unpack1632(a, 0)[k & 1]
        o = rd + 1 - (k & 1)
        s.raw([0xFE00, (rd & 15) << 8 | 0x1E, 0xFE3C, (o & 15) << 8 | 1] + words_(bg(o)) + [JMP], a, 0, q(), r, 0, NONE, o ^ 1, o ^ 1,
              note='unpack1632 d0,%s:%s' % (NAMES[rd], NAMES[rd + 1]))
    # PMULA, alpha 255: does b's alpha go to d?
    for k in range(4):
        a, b, d = q() | 0xFF << 56 | 0xFF << 24 * (k & 1), q() | 1 << 57 | 1 << 25, q()
        s.raw([0xFE00, 0x1219, JMP], a, b, d, pmula(a, b, d), 0, 1, 2, 2, note='alpha 255, an alpha in b')
    # LOADI, STOREI: a number without a register; An and Bn; LOADI's number modulo 64
    for n in range(24, 40, 5):
        a, d = q(), q()
        s.raw([0xFE10, 0x1101, JMP], a, n, d, d, NONE, 1, 2, 2, note='loadi (a0), number %d' % n)
        s.raw([0xFE10, 0x1104, JMP], a, n, d, 0, NONE, 1, 2, NONE, note='storei d1,(a0), number %d' % n)
    for n in (8, 12, 17, 23):
        a, v = q(), R.getrandbits(32)                      # move.l d2 to it (exg, movea), storei d1,(a5)
        st = [0xFE15, 0x1104]
        s.raw(([0xC588 | n - 8, *st, 0xC588 | n - 8] if n < 16 else [0x1042 | n - 16 << 9, *st]) + [JMP], a, n, v, v, NONE, 1, 2, NONE,
              ea=Ea(2, 5), note='storei %s: the upper long word is 0' % ('a%d' % (n - 8) if n < 16 else 'b%d' % (n - 16)))
    a, d = q(), q()
    s.raw([0xFE10, 0x1101, JMP], a, 0x1000000C0 | inum(9), d, a, NONE, 1, 9, 9, note='loadi (a0), the number modulo 64')
    # CMPIW.L of a PC-relative operand, as the 68020's CMPI
    for ea in (PC16, PC8, PCF):
        x, n = R.choice(LONGS), R.choice(WORDS)
        _, ccx = sub_ccr(x, n | (0xFFFF0000 if n >> 15 else 0), s.ccr() & 16)
        s.raw([0x4E00 | ea.w, n] + ea.ext + [JMP, x >> 16, x & 0xFFFF], q(), 0, 0, 0, NONE, NONE, NONE, NOREG,
              note='cmpiw.l #,<pc-relative>', ccx=ccx)
    return s


def sr_file(name, seed):
    """user mode: MOVE from SR, bit 11 set and cleared; the other bits of the
    system byte stay privileged"""
    s = File(name, seed)
    s.user = 1
    for k in range(8):
        a, b, d = [s.R.getrandbits(64) for _ in range(3)]
        on = [0x007C, 0x0800]
        off = [0x027C, 0xF7FF]
        code, sr = [(on, 0x800), (on + off, 0)][k // 4]
        s.raw(code + [0x40C2] + (off if sr else []) + [JMP], a, b, d, d & ~0xFFFF | sr | s.ccr(), 0, 1, 2, 2,
              note='bit 11 %s; move sr,d2' % ('set' if sr else 'set, cleared'))
    for code, note in (([0x007C, 0x0700], 'ori #$700,sr'), ([0x007C, 0x2000], 'ori #$2000,sr'), ([0x007C, 0x8000], 'ori #$8000,sr'),
                       ([0x46C0], 'move d0,sr')):
        a, b, d = [s.R.getrandbits(64) for _ in range(3)]
        s.raw(code + [JMP], a, b, d, 0, 0, 1, 2, NOREG, F_PRIV, note=note)
    return s


def trapmac_file(name, seed):
    """MULx.L words that are no MACL here: illegal instruction"""
    s = File(name, seed)
    q = lambda: s.R.getrandbits(64)
    for w, x, note in [(0x4C00, 0x1020 | b, 'bit %d set' % n) for n, b in ((15, 0x8000), (1, 2))] + \
                      [(0x4C00, 0x1820, 'type 2'), (0x4C00, 0x1830, 'type 2'), (0x4C00, 0x1028, 'scale 2'),
                       (0x4C08, 0x1120, 'a0 with a bank'), (0x4C00, 0x1420, 'MASAC, one accumulator'), (0x4C1C, 0x1028, 'scale 2, (a4)+'), (0x4C25, 0x9020, 'bit 15, -(a5)')]:
        s.raw([w, x, 0x4E71, 0x4E71, JMP], q(), q(), q(), 0, 0, 1, 2, NOREG, F_ILLEG, note=note)
    return s


# ------------------------------------------------------------------ output
def files():
    """(all, subset): LOAD and STORE first, the runner needs them"""
    allf = [alu_file, 'LOAD'], [store_file, 'STORE'], *([alu_file, n] for n in ALU if n != 'LOAD'), [vperm_file, 'VPERM'], \
        *([store_file, n] for n in STORES if n != 'STORE'), [mix_file, 'INTMIX'], *([mac_file, n] for n in MACS), \
        [dbcc_file, 'DBCCL'], [iw_file, 'ADDIWL'], [iw_file, 'CMPIWL'], [extu_file, 'EXTUBL'], [extu_file, 'EXTUWL'], \
        [move16_file, 'MOVE16'], [sr_file, 'SRBIT11'], [move16l_file, 'MOVE16L'], \
        *([pack_file, n] for n in PACKS), *([pair_file, n] for n in (*TRANS, *PAIRS)), \
        [minterm_file, 'MINTERM'], [index_file, 'LOADI'], [index_file, 'STOREI'], [bbase_file, 'BBASE']
    sub = [trap_file, 'TRAPOP'], [trap_file, 'TRAPBN'], [trap_file, 'TRAPEA'], [trapmac_file, 'TRAPMAC'], [trapint_file, 'TRAPINT'], \
        [undef_file, 'UNDEF']
    allf, sub = [[f(n, 'ammx ' + n) for f, n in l] for l in (allf, sub)]
    # what the 128-bit AMMX gives a meaning (VADD.B, SPLAT, TEX, REX, VMOVE16): a file of its own, the last one, that tb/asm/t_ammxi.s leaves out on such a core
    v = File('TRAP64', 'ammx TRAP64')
    is_v = lambda c: c[1].startswith(('opcode $50', 'SPLAT', 'TEX', 'REX', 'MOVE16 '))
    for s in sub:
        if s.name in ('TRAPOP', 'TRAPINT'):
            v.cases += filter(is_v, s.cases); s.cases = [c for c in s.cases if not is_v(c)]
    sub.append(v)
    for i, s in enumerate(allf + sub):
        s.num = i + 1
    return allf, sub


def explain(num, log):
    s = sum(files(), [])[num // 100 - 1]
    rec, note = s.cases[num % 100 - 1]
    v = struct.unpack('>12H4Q8blbbBB', rec)
    code, (a, b, d, res), (ra, rb, rd, dst, an, fl, off, ccr) = v[:12], v[12:16], v[16:24]
    nm = lambda r: NAMES[r] if r >= 0 else '(ea)' if r == NONE else '-'
    print('%s case %d%s' % (s.name, num % 100, ': ' + note if note else ''))
    print('  code     ' + ' '.join('%04X' % w for w in code))
    print('  <vea> %-4s %016X\n  b     %-4s %016X\n  d     %-4s %016X' % (nm(ra), a, nm(rb), b, nm(rd), d))
    print('  line F expected' if fl & F_LINEF else '  illegal instruction expected' if fl & F_ILLEG else '  privilege violation expected' if fl & F_PRIV else '  result %-4s%016X' % (nm(dst), res))
    if log:
        k, exp, got = int(log[0], 16), log[1] + log[2], log[3] + log[4]
        kind = ['?', 'register', 'memory', 'address register', 'CCR', 'unexpected exception', 'no exception', 'exception frame (PC, vector offset)', *['?'] * 92, 'other exception'][k >> 16]
        what = k & 0xFFFF
        print('  wrong: %s %s expected %s got %s' % (kind, NAMES[what] if k >> 16 == 1 else what, exp, got))


SUBSET = ''';These hold for the FPGA core only: instructions a real 68080 has and this
;core must refuse with an exception, and results the manual does not define.
'''


def main():
    check_prm()
    if len(sys.argv) > 2 and sys.argv[1] == 'explain':
        return explain(int(sys.argv[2]), sys.argv[3:8])
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, 'data')
    os.makedirs(out, exist_ok=True)
    n = 0
    allf, sub = files()
    fs = allf + sub
    for s in fs:
        with open(os.path.join(out, s.name + '.dat'), 'wb') as f:
            f.write(struct.pack('>4s4H18sH', b'AMXT', 1, s.num, len(s.cases), 72, s.name.encode(), s.user))
            f.write(b''.join(r for r, _ in s.cases) + bytes(len(s.cases) % 2 * 8))   # to a multiple of 16
        n += len(s.cases)
    for name, l, head in (('all', allf, ''), ('order', fs, ''), ('subset', sub, SUBSET)):
        open(os.path.join(out, name), 'w').write(head + ''.join(s.name + '\n' for s in l))
    # the bench's list: its registers answer at $xF000-$xF3FF of every 64 KB
    inc, at = '; generated by gen.py: every data file, from $10000 on\nninst\tequ\t%d\n' % len(fs), 0x10000
    for s in fs:
        n1 = 32 + 72 * len(s.cases) + 15 & ~15
        hole = (at & ~0xFFFF) + 0xF400
        if at < hole and at + n1 > hole - 0x400:
            inc, at = inc + '\tds.b\t$%X-(*-base)\n' % hole, hole
        inc += '\tincbin\t"../sw/ammxtest/data/%s.dat"\n' % s.name
        at += n1
    assert at < 0xF0000
    open(os.path.join(out, 'bench.i'), 'w').write(inc)
    print('%d instructions, %d cases' % (len(fs), n))


if __name__ == '__main__':
    main()
