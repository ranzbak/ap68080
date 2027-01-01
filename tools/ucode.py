#!/usr/bin/env python3
"""AP68040-60 microcode and decoder generator.

Writes
  rtl/gen/ap68040_ucode_defs.svh   selector encodings shared with D2
  rtl/gen/ap68040_dec_pla.svh      opword -> routine/format (priority casez)
  rtl/gen/ap68040_ucode_rom.svh    microcode ROM (function over the address)
  rtl/gen/ap68040_ucode_init.svh   the same, as block RAM initialization

A routine is a list of micro-instructions (U).  Each one becomes one uop,
except that the D2 sequencer expands an EA operand that needs memory
indirection into a pointer load first, and repeats a MOVEM micro-instruction
once per register in the mask.

Operand selectors (a, b, d): symbolic names below, or a physical register
'D0'..'D7', 'A0'..'A6', 'USP', 'ISP', 'MSP', 'T0'..'T13'.

  EA0/EA1   the instruction's effective address: a register, the immediate,
            or memory (a load when used as a or b, a store when used as d;
            b and d both EA0 on memory make a read-modify-write)
  EA1R      EA1 if it is a register, else nothing (MOVE's merge operand)
  DX DY     D register in opword bits 11:9 / 2:0
  AX AY     A register in opword bits 11:9 / 2:0 (A7 mapped by S/M)
  IMM       the immediate field;  QUICK  opword 11:9 (0 -> 8)
  MOVEQ     sign-extended opword 7:0;  SHCNT  shift count (quick or Dx)
  SP SSP    A7 / the supervisor stack of the exception
  NPC       address of the next instruction;  PC  of this one
  ZERO      0;  CONST  the micro-instruction's constant
  X1R X1DL X1DH X1DU X2DC X2DU X2R   extension-word registers
  MVR       MOVEM: the register of this iteration
"""

import os
import sys
from isa import T, MODES, T0_RT

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'rtl', 'gen')

# ----------------------------------------------------------------- encodings
OPS = {n: i for i, n in enumerate("""MOV ADD ADDX SUB SUBX CMP AND OR EOR NOT NEG
NEGX CLR EXT EXTB SWAP TAS ABCD SBCD NBCD PACK UNPK ASL ASR LSL LSR ROL ROR
ROXL ROXR BTST BCHG BCLR BSET SCC EA BCC DBCC TRAPCC CHK CHK2A CHK2B CCRLOG
SRLOG SPR SPW LATCH CAS MUL DIV MDHI MDRES BF BFSET MISC FPU CHKSR CAS2C
CAS2W CAS2R RTEF RTE IACKV AM PERM""".split())}

SYM = ['NONE', 'EA0', 'EA1', 'EA1R', 'DX', 'DY', 'AX', 'AY', 'IMM', 'QUICK',
       'MOVEQ', 'SHCNT', 'SP', 'SSP', 'NPC', 'PC', 'ZERO', 'CONST', 'X1R',
       'X1DL', 'X1DH', 'X1DU', 'X2DC', 'X2DU', 'X2R', 'MVR', 'EA0R', 'LD',
       'CREG', 'CREGR', 'BFO', 'BFW', 'OPW', 'IMM2', 'FPDL', 'X1D',
       'X1D1', 'TS1', 'TS2', 'TS3']
SYMI = {n: i for i, n in enumerate(SYM)}
assert len(SYM) <= 40

PHYS = {}
for i in range(8):
    PHYS['D%d' % i] = i
for i in range(7):
    PHYS['A%d' % i] = 8 + i
PHYS.update(USP=15, ISP=16, MSP=17)
for i in range(14):
    PHYS['T%d' % i] = 18 + i


# selector encoding: 0-39 symbolic, 40-56 the physical registers USP, ISP,
# MSP, T0-T13 (physical 15-31) that microcode may name directly
def sel(x):
    if x is None:
        return 0
    if x in SYMI:
        return SYMI[x]
    p = PHYS[x]
    assert p >= 15, 'microcode names only USP/ISP/MSP/T0-T13: ' + x
    return 40 + (p - 15)


# AG modes
#   EA0/EA1  the instruction's EA (with its (An)+/-(An) update)
#   PUSH/POP SP pre-decrement / post-increment by msz
#   BASED    agb + disp; BASEDU also writes agb (or agw) = EA
#   POPR     access at agb, agw = agb + msz (UNLK)
#   VAL0     agw = value of a register/immediate EA0 (MOVEA)
#   ADDV     agw = agb + value of EA0 (ADDA)
#   ADDC     agw = agb + disp
#   LEA0     agw = address of EA0, no access
#   MOVEM    MOVEM transfer (offset from the sequencer)
#   ADDT0    agw = agb + T0 (bit field byte offset)
#   FEA      agw = the FPU operand's address: (An)+ An, -(An) An - size, else
#            the EA (an FPU #imm: its address in the instruction stream)
#   FUPD     (An)+ / -(An): An = An +/- the FPU operand size; else nothing
AGM = {n: i for i, n in enumerate(
    ['NONE', 'EA0', 'EA1', 'PUSH', 'POP', 'BASED', 'BASEDU', 'VAL0', 'ADDV',
     'ADDC', 'LEA0', 'MOVEM', 'POPR', 'ADDT0', 'FEA', 'FUPD'])}
DSEL = {n: i for i, n in enumerate(['CONST', 'IMM', 'NIMM', 'QUICK', 'NQUICK',
                                    'IMMC', 'SZB'])}
MEM = {None: 0, 'LD': 1, 'ST': 2, 'RMW': 3}
# EAP: the instruction's EA space (program space for PC-relative / #imm)
# BKPT: the breakpoint acknowledge read (TT=3, TM=0, A=0)
MFC = {None: 0, 'SFC': 1, 'DFC': 2, 'SUP': 3, 'IACK': 4, 'EAP': 5, 'BKPT': 6}
BR = {None: 0, 'COND': 1, 'IMM': 2, 'EA': 3, 'A': 4, 'B': 5}
# condition sources: opword cc (11:8), the opcode entry's, the extension
# word's ({ext[10], ext[11]}: 64-bit, signed), or a constant
# (7: the AMMX sub-operation is a constant, its registers are the record's wide ones, see W)
CSRC = {'CC': 1, 'EC': 2, 'X1': 3, 'BFR': 4, 'BFM': 5, 'CHK2': 6}
SZ = {'S': 0, 'B': 1, 'W': 2, 'L': 3, 'Q': 4}
SXW = {None: 0, 1: 1, 'SW': 2}
# static sequencer conditions (evaluated in D2 on the decoded instruction)
JC = {n: i for i, n in enumerate(
    ['NEVER', 'ALWAYS', 'EA0_MEM', 'EA1_MEM', 'EA0_REG', 'EA0_DN', 'EA0_AN',
     'EA0_IMM', 'NOT_EA0_MEM', 'EXT11', 'SZ_L', 'AY7', 'BOTH_MEM',
     'MASK0', 'SUPER', 'EXT10', 'CREG_RF', 'X1A', 'SZ_B',
     # FPU: extension word opclass (15:13), format (12:10), direction (13)
     'FP_OC0', 'FP_OC2', 'FP_OC3', 'FP_OC45', 'FP_OC67', 'FMT_1', 'FMT_2',
     'FMT_8', 'FMT_12', 'FMT_7', 'EA0_APD', 'EA0_AIP', 'EXT13',
     'RT2',                   # always, to the record's second routine
     # LOADI, STOREI: the register's number is not there yet; it is a data register, An, Bn
     'IX_WAIT', 'IX_Q', 'IX_A', 'IX_B'])}
CCR = {'XNZVC': 0x1F, 'NZVC': 0x0F, 'Z': 0x04, 'ZC': 0x05, 'NONE': 0x00}


class U:
    FIELDS = dict(op=None, sz='S', msz='S', cond=None, ccr=None,
                  a=None, b=None, d=None, sxw=None,
                  ag=None, agb=None, agw=None, dsel='CONST', const=0,
                  mem=None, mfc=None, lock=0, locke=0, wi=0, br=None, last=0, ser=0,
                  noupd=0, upd2=0, jc='NEVER', jt=None, loop=0, dyn=0, dynk=0, wide=0)

    def __init__(self, **kw):
        for k in kw:
            assert k in self.FIELDS, k
        self.f = dict(self.FIELDS)
        self.f.update(kw)
        self.label = kw.get('label')


ROUTINES = {}
ORDER = []


def R(name, *uops, labels=None):
    assert name not in ROUTINES, name
    ROUTINES[name] = list(uops)
    ORDER.append(name)


# label support: a U with jt='name.k' jumps to micro-instruction k of name
def J(cond, target):
    return dict(jc=cond, jt=target)


# ---------------------------------------------------------------- routines
# Conventions: 'EOP' as op takes the opcode entry's execution op (and its
# condition); 'CCR' as ccr takes the entry's flag mask.

R('ILLEGAL', U(last=1))          # exception set by D1 (vector in the record)
R('DEC_EXC', U(last=1))          # decode-time exception carrier

# ALU <ea>,Dn / Dn,<ea> / #imm,<ea>
R('OP_EA_DN',  U(op='EOP', a='EA0', b='DX', d='DX', ccr='CCR', last=1))
R('OP_DN_EA',  U(op='EOP', a='DX', b='EA0', d='EA0', ccr='CCR', last=1))
R('IMM_OP',    U(op='EOP', a='IMM', b='EA0', d='EA0', ccr='CCR', last=1))
R('IMM_CMP',   U(op='CMP', a='IMM', b='EA0', ccr='NZVC', last=1))
R('CMP_EA_DN', U(op='CMP', a='EA0', b='DX', ccr='NZVC', last=1))
R('CMPA',      U(op='CMP', sz='L', a='EA0', sxw='SW', b='AX', ccr='NZVC', last=1))
R('QUICK',     U(op='EOP', a='QUICK', b='EA0', d='EA0', ccr='CCR', last=1))
R('MOVEQ',     U(op='MOV', sz='L', a='MOVEQ', d='DX', ccr='NZVC', last=1))
R('UNARY',     U(op='EOP', b='EA0', d='EA0', ccr='CCR', last=1))
R('TST',       U(op='MOV', a='EA0', ccr='NZVC', last=1))
R('SCC',       U(op='SCC', cond='CC', b='EA0R', d='EA0', last=1))
# CLR writes without reading (68020 and later; only the 68000 read first):
# a register destination keeps its upper bytes, memory gets a store
R('CLR_W',     U(op='EOP', b='EA0R', d='EA0', ccr='CCR', last=1))
R('SWAP',      U(op='SWAP', b='DY', d='DY', ccr='NZVC', last=1))
R('EXT',       U(op='EXT', b='DY', d='DY', ccr='NZVC', last=1))
R('EXTUW',     U(op='MOV', sz='W', a='DY', b='ZERO', d='T0'),
               U(op='MOV', sz='L', a='T0', d='DY', ccr='NZVC', last=1))
R('EXTUB',     U(op='AND', sz='L', a='CONST', const=0xFF, b='DY', d='DY', ccr='NZVC', last=1))
R('EXTB',      U(op='EXTB', b='DY', d='DY', ccr='NZVC', last=1))
R('TAS',       U(op='TAS', b='EA0', d='EA0', lock=1, locke=1, ccr='NZVC', last=1))

# address-register arithmetic: register/immediate sources run in AG
R('ADDA',
  U(jc='EA0_MEM', jt='ADDA.2'),
  U(ag='ADDV', agb='AX', agw='AX', last=1),
  U(op='ADD', sz='L', a='EA0', sxw='SW', b='AX', d='AX', last=1))
R('SUBA',
  U(jc='EA0_IMM', jt='SUBA.2'),
  U(op='SUB', sz='L', a='EA0', sxw='SW', b='AX', d='AX', last=1),
  U(ag='ADDC', agb='AX', agw='AX', dsel='NIMM', last=1))
R('QUICK_A',   U(ag='ADDC', agb='AY', agw='AY', dsel='QUICK', last=1))
R('QUICK_SA',  U(ag='ADDC', agb='AY', agw='AY', dsel='NQUICK', last=1))
R('LEA',       U(ag='LEA0', agw='AX', last=1))
R('PEA',       U(ag='LEA0', agw='T0'),
               U(op='MOV', sz='L', a='T0', ag='PUSH', msz='L', mem='ST', last=1))
R('MOVEA',
  U(jc='EA0_MEM', jt='MOVEA.2'),
  U(ag='VAL0', agw='AX', last=1),
  U(op='MOV', sz='L', a='EA0', sxw='SW', d='AX', last=1))

# MOVE: one uop unless both operands are in memory; then the source
# address update is deferred into the store uop (restartable)
R('MOVE',
  U(jc='BOTH_MEM', jt='MOVE.2'),
  U(op='MOV', a='EA0', b='EA1R', d='EA1', ccr='NZVC', last=1),
  U(op='MOV', a='EA0', d='T0', noupd=1),
  U(op='MOV', a='T0', d='EA1', upd2=1, ccr='NZVC', last=1))

# bit operations: the bit number is the immediate or Dx; a register
# destination is a long operation (mod 32), memory a byte (mod 8)
R('BIT_IMM',
  U(jc='EA0_DN', jt='BIT_IMM.2'),
  U(op='EOP', a='IMM', b='EA0', d='EA0', ccr='Z', last=1),
  U(op='EOP', sz='L', a='IMM', b='EA0', d='EA0', ccr='Z', last=1))
R('BIT_DYN',
  U(jc='EA0_DN', jt='BIT_DYN.2'),
  U(op='EOP', a='DX', b='EA0', d='EA0', ccr='Z', last=1),
  U(op='EOP', sz='L', a='DX', b='EA0', d='EA0', ccr='Z', last=1))
R('BTST_IMM',
  U(jc='EA0_DN', jt='BTST_IMM.2'),
  U(op='BTST', a='IMM', b='EA0', ccr='Z', last=1),
  U(op='BTST', sz='L', a='IMM', b='EA0', ccr='Z', last=1))
R('BTST_DYN',
  U(jc='EA0_DN', jt='BTST_DYN.2'),
  U(op='BTST', a='DX', b='EA0', ccr='Z', last=1),
  U(op='BTST', sz='L', a='DX', b='EA0', ccr='Z', last=1))

# shifts: register forms take the count from Dx or the quick field
R('SHIFT_R', U(op='EOP', a='SHCNT', b='DY', d='DY', ccr='CCR', last=1))
R('SHIFT_M', U(op='EOP', a='CONST', const=1, b='EA0', d='EA0', ccr='CCR', last=1))

# multi-precision: register and -(Ay),-(Ax) forms
R('ADDX_R', U(op='EOP', a='DY', b='DX', d='DX', ccr='CCR', last=1))
R('ADDX_M',
  U(op='MOV', a='EA0', d='T0', noupd=1),
  U(op='EOP', a='T0', b='EA1', d='EA1', upd2=1, ccr='CCR', last=1))
R('CMPM',
  U(op='MOV', a='EA0', d='T0', noupd=1),
  U(op='CMP', a='T0', b='EA1', upd2=1, ccr='NZVC', last=1))
# PACK/UNPK: the ALU result is the converted field; a second uop merges
# it into Dx or stores it
R('PACK_R',
  U(op='PACK', a='IMM', b='DY', d='T0'),
  U(op='MOV', sz='B', a='T0', b='DX', d='DX', last=1))
R('PACK_M',
  U(op='MOV', sz='W', msz='W', a='EA0', d='T0', noupd=1),
  U(op='PACK', a='IMM', b='T0', d='T0'),
  U(op='MOV', sz='B', msz='B', a='T0', d='EA1', upd2=1, last=1))
R('UNPK_R',
  U(op='UNPK', a='IMM', b='DY', d='T0'),
  U(op='MOV', sz='W', a='T0', b='DX', d='DX', last=1))
R('UNPK_M',
  U(op='MOV', sz='B', msz='B', a='EA0', d='T0', noupd=1),
  U(op='UNPK', a='IMM', b='T0', d='T0'),
  U(op='MOV', sz='W', msz='W', a='T0', d='EA1', upd2=1, last=1))

# multiply / divide (word forms); the signed variant is the entry cond
R('MULW', U(op='EOP', cond='EC', a='EA0', b='DX', d='DX', ccr='NZVC', last=1))
R('DIVW', U(op='EOP', cond='EC', a='EA0', b='DX', d='DX', ccr='NZVC', last=1))
# long forms: ext word Dl/Dq = 14:12, Dh/Dr = 2:0, bit 11 signed, bit 10
# 64-bit.  A register that is both keeps the low half, the quotient: MULx.L 64
# writes Dh then Dl; DIVx.L writes Dq, then Dr if it is another one
# (ap68080_iuop.sv; cond bit 1 of MDRES: the divide's).
R('MULL',
  U(jc='EXT10', jt='MULL.2'),
  U(op='MUL', cond='X1', sz='L', a='EA0', b='X1DL', d='X1DL', ccr='NZVC', last=1),
  U(op='MUL', cond='X1', sz='L', a='EA0', b='X1DL', ccr='NZVC'),
  U(op='MDRES', cond=0, d='X1DH'),
  U(op='MDRES', cond=1, d='X1DL', last=1))
# MACL (68080; D1 picks it for a MULL extension word with bit 5 set, AMMX
# = 1): cond bit 2; the product goes to the accumulators at WB
R('MACL', U(op='MUL', cond=5, sz='L', a='EA0', b='X1DL', last=1))
R('DIVL',
  U(op='MDHI', a='X1DH'),
  U(op='DIV', cond='X1', sz='L', a='EA0', b='X1DL', d='X1DL', ccr='NZVC'),
  U(op='MDRES', cond=2, d='X1DH', last=1))

# CHK
R('CHK', U(op='CHK', a='EA0', b='DX', ccr='NZVC', last=1))

# exchange.  MOV with cond 12: b goes to a's register as well (uop_t.swp of ap68080_pkg.sv)
R('EXG_DD', U(op='MOV', sz='L', a='DX', b='DY', d='DY', cond=12, last=1))
R('EXG_AA', U(op='MOV', sz='L', a='AX', b='AY', d='AY', cond=12, last=1))
R('EXG_DA', U(op='MOV', sz='L', a='DX', b='AY', d='AY', cond=12, last=1))

# condition / flow
R('BCC',    U(op='BCC', cond='CC', br='COND', last=1))
R('BSR',    U(op='MOV', sz='L', a='NPC', ag='PUSH', msz='L', mem='ST', br='IMM', last=1))
R('DBCC',   U(op='DBCC', cond='CC', b='DY', d='DY', br='COND', last=1))
R('JMP',    U(ag='LEA0', b='OPW', br='EA', last=1))   # OPW: the odd-target frame PC
R('JSR',    U(ag='LEA0', agw='T0'),
            U(op='MOV', sz='L', a='NPC', b='T0', ag='PUSH', msz='L', mem='ST', br='B', last=1))
# JSR to an absolute or PC-relative address: D1 computed the target (the
# record's), so one uop as for BSR; OPW tells EX it is a JSR (the odd-target
# frame PC is the target)
R('JSR_K',  U(op='MOV', sz='L', a='NPC', b='OPW', ag='PUSH', msz='L', mem='ST', br='IMM', last=1))
R('RTS',    U(op='MOV', sz='L', a='LD', ag='POP', msz='L', mem='LD', br='A', last=1))
R('RTD',    U(op='MOV', sz='L', a='LD', ag='BASED', agb='SP', msz='L', mem='LD', d='T0'),
            U(ag='ADDC', agb='SP', agw='SP', dsel='IMMC', const=4, a='T0', br='A', last=1))
R('TRAPCC', U(op='TRAPCC', cond='CC', last=1))
R('TRAPV',  U(op='TRAPCC', cond=9, last=1))

# stack frames.  LINK A7 pushes the decremented A7 (68040).
R('LINK',   U(jc='AY7', jt='LINK.4'),
            U(op='MOV', sz='L', a='AY', ag='PUSH', msz='L', mem='ST'),
            U(ag='BASED', agb='SP', agw='AY'),
            U(ag='ADDC', agb='SP', agw='SP', dsel='IMM', last=1),
            U(op='SUB', sz='L', a='CONST', const=4, b='SP', ag='PUSH', msz='L', mem='ST'),
            U(ag='ADDC', agb='SP', agw='SP', dsel='IMM', last=1))
# UNLK: SP = An + 4 and An = (An) in one uop
R('UNLK',   U(op='MOV', sz='L', a='LD', ag='POPR', agb='AY', agw='SP', msz='L',
              mem='LD', d='AY', last=1))

# status register
R('MOVE_FROM_SR',  U(op='SPR', sz='W', const=0x20, b='EA0R', d='EA0', last=1))
R('MOVE_FROM_CCR', U(op='SPR', sz='W', const=0x21, b='EA0R', d='EA0', last=1))
R('MOVE_TO_CCR',   U(op='CCRLOG', cond=3, a='EA0', ccr='XNZVC', last=1))
R('MOVE_TO_SR',    U(op='SRLOG', cond=3, a='EA0', ccr='XNZVC', last=1))
R('CCR_LOG',       U(op='CCRLOG', cond='EC', a='IMM', ccr='XNZVC', last=1))
R('SR_LOG',        U(op='SRLOG', cond='EC', a='IMM', ccr='XNZVC', last=1))
R('MOVE_TO_USP',   U(op='MOV', sz='L', a='AY', d='USP', last=1))
R('MOVE_FROM_USP', U(op='MOV', sz='L', a='USP', d='AY', last=1))

# TRAP #n raises its exception from the decoder
R('TRAP',  U(last=1))
R('NOP',   U(op='MISC', cond=0, ser=1, last=1))
R('RESET', U(op='MISC', cond=1, ser=1, last=1))
R('STOP',  U(op='MISC', cond=2, sz='L', a='IMM', ccr='XNZVC', ser=1, last=1))

# not yet implemented in this revision: they raise F-line/illegal through
# D1 until their routines land (see doc/STATUS.md)
# MOVEC: USP/MSP/ISP live in the register file, the rest are special
# registers written at WB (serializing)
R('MOVEC_RD',
  U(jc='CREG_RF', jt='MOVEC_RD.2'),
  U(op='SPR', sz='L', a='CREG', d='X1R', last=1),
  U(op='MOV', sz='L', a='CREGR', d='X1R', last=1))
R('MOVEC_WR',
  U(jc='CREG_RF', jt='MOVEC_WR.2'),
  U(op='SPW', sz='L', a='X1R', b='CREG', ser=1, last=1),
  U(op='MOV', sz='L', a='X1R', d='CREGR', ser=1, last=1))

# MOVEM: one micro-instruction repeated per register (D2 loop); an empty
# mask transfers nothing and leaves An alone
R('MOVEM_RM',
  U(jc='MASK0', jt='MOVEM_RM.2'),
  U(op='MOV', a='MVR', d='EA0', loop=1, last=1),
  U(last=1))
R('MOVEM_MR',
  U(jc='MASK0', jt='MOVEM_MR.2'),
  U(op='MOV', sz='L', msz='S', sxw='SW', a='EA0', d='MVR', loop=1, last=1),
  U(last=1))

# MOVE16: a line read into the DMU's line buffer, then a line write; the
# source update is deferred into the write
R('MOVE16',
  U(op='MOV', sz='L', msz='Q', a='EA0', noupd=1),
  U(op='MOV', sz='L', msz='Q', d='EA1', upd2=1, last=1))

# MOVEP: bytes at d16(Ay) + 0, 2 (, 4, 6), most significant first
def _mpb(k, **kw):
    return U(op='MOV', sz='B', msz='B', ag='BASED', agb='AY', dsel='IMMC',
             const=2 * k, **kw)
R('MOVEP_MR',
  _mpb(0, a='LD', b='ZERO', d='T0'),
  U(op='LSL', sz='L', a='CONST', const=8, b='T0', d='T0'),
  _mpb(1, a='LD', b='T0', d='T0'),
  U(jc='SZ_L', jt='MOVEP_MR.5'),
  U(op='MOV', sz='W', a='T0', b='DX', d='DX', last=1),
  U(op='LSL', sz='L', a='CONST', const=8, b='T0', d='T0'),
  _mpb(2, a='LD', b='T0', d='T0'),
  U(op='LSL', sz='L', a='CONST', const=8, b='T0', d='T0'),
  _mpb(3, a='LD', b='T0', d='T0'),
  U(op='MOV', sz='L', a='T0', d='DX', last=1))
R('MOVEP_RM',
  U(jc='SZ_L', jt='MOVEP_RM.4'),
  U(op='LSR', sz='L', a='CONST', const=8, b='DX', d='T0'),
  _mpb(0, a='T0', mem='ST'),
  _mpb(1, a='DX', mem='ST', last=1),
  U(op='LSR', sz='L', a='CONST', const=24, b='DX', d='T0'),
  _mpb(0, a='T0', mem='ST'),
  U(op='LSR', sz='L', a='CONST', const=16, b='DX', d='T0'),
  _mpb(1, a='T0', mem='ST'),
  U(op='LSR', sz='L', a='CONST', const=8, b='DX', d='T0'),
  _mpb(2, a='T0', mem='ST'),
  _mpb(3, a='DX', mem='ST', last=1))

# bit fields.  BFSET latches offset (BFO) and width (BFW) in EX and returns
# the signed byte offset of the field (offset >> 3).  The memory form works
# on a five-byte window: T2 = long at EA + offset/8, T3 = the next byte.
# cond 'BFR'/'BFM' = opword 10:8 with the memory flag clear/set.
_BFSETUP = U(op='BFSET', cond=0, sz='L', a='BFO', b='BFW', d='T0')
# A memory bit field touches only the bytes that hold it (WinUAE
# x_get_bitfield/x_put_bitfield): n = ((offset & 7) + width + 7) / 8 bytes
# as a byte, a word, a word and a byte, a long, or a long and a byte.  n is
# known only once BFSETUP has executed, so the head transfer (cond 14) and
# the tail byte (cond 13) are sized at AG: the head becomes B/W/L, the tail
# moves to +2 (n = 3), stays at +4 (n = 5) or is no transfer at all.
# wi: the loads check write permission (and set M), as the stores after them
# will write these bytes: BFCHG/BFCLR/BFSET/BFINS take a write-protection
# fault before their first store, so the retried instruction starts from the
# operand as it was (the 68040 itself finishes and leaves the store to the
# handler: this core restarts instructions)
def _bf_mem_load(wi=0):
    return [U(ag='LEA0', agw='T1'),
            U(ag='ADDT0', agb='T1', agw='T1'),
            U(op='MOV', sz='L', msz='L', a='LD', d='T2', ag='BASED', agb='T1', const=0, cond=14,
              wi=wi),
            U(op='MOV', sz='B', msz='B', a='LD', b='ZERO', d='T3', ag='BASED', agb='T1', const=4,
              cond=13, wi=wi),
            U(op='LATCH', sz='L', a='T3')]
R('BF_TST',
  U(jc='EA0_DN', jt='BF_TST.8'),
  _BFSETUP, *_bf_mem_load(),
  U(op='BF', cond='BFM', a='X1DL', b='T2', ccr='NZVC', last=1),
  _BFSETUP,
  U(op='BF', cond='BFR', a='X1DL', b='EA0', ccr='NZVC', last=1))
R('BF_EXT',
  U(jc='EA0_DN', jt='BF_EXT.8'),
  _BFSETUP, *_bf_mem_load(),
  U(op='BF', cond='BFM', a='X1DL', b='T2', d='X1DL', ccr='NZVC', last=1),
  _BFSETUP,
  U(op='BF', cond='BFR', a='X1DL', b='EA0', d='X1DL', ccr='NZVC', last=1))
R('BF_MOD',
  U(jc='EA0_DN', jt='BF_MOD.11'),
  _BFSETUP, *_bf_mem_load(wi=1),
  U(op='BF', cond='BFM', a='X1DL', b='T2', d='T2', ccr='NZVC'),
  U(op='BFSET', cond=1, sz='L', d='T3'),
  U(op='MOV', sz='L', msz='L', a='T2', mem='ST', ag='BASED', agb='T1', const=0, cond=14),
  U(op='MOV', sz='B', msz='B', a='T3', mem='ST', ag='BASED', agb='T1', const=4, cond=13,
    last=1),
  _BFSETUP,
  U(op='BF', cond='BFR', a='X1DL', b='EA0', d='EA0', ccr='NZVC', last=1))

# CAS Dc,Du,<ea>: a locked read-modify-write.  The 68040 always writes:
# Du on a match, the value read on a mismatch (then Dc = that value).
R('CAS',
  U(op='LATCH', sz='L', a='X1DH'),
  U(op='CAS', a='X1DU', b='EA0', d='X1DH', mem='RMW', ag='EA0', lock=1, locke=1,
    ccr='NZVC', last=1))
# MOVE16 (Ay)+,(Ax)+ at any address (68080; D1 finds it in CAS.L's extension
# word and puts Ax where X1R reads it).  All reads first; the registers move
# with the last uop
# (locke without lock marks the reads: the SSW of a bus error says a line)
R('M16U',
  U(ag='ADDC', agb='X1R', agw='T10', const=16),
  *[U(op='MOV', sz='L', a='LD', d='T%d' % k, ag='BASED', agb='AY', const=4 * k, msz='L', mem='LD', locke=1) for k in range(4)],
  *[U(op='MOV', sz='L', a='T%d' % k, ag='BASED', agb='X1R', const=4 * k, msz='L', mem='ST') for k in range(4)],
  U(op='MOV', sz='L', msz='Q', a='T10', d='X1R', ag='ADDC', agb='AY', agw='AY', const=16, last=1))
# the 68040's MOVE16 when an address is not a line's (68080): D1 takes M16U or
# one of these once the back end has seen it (m16_un).  msz Q on the last uop:
# the back end judges the addresses again there
# shortcut: the absolute forms never clear m16_un, so aligned ones after them are slower until a (Ay)+,(Ax)+
def _m16(src, dst, name):
    ld = dict(ag='BASED', msz='L', mem='LD', sz='L', op='MOV', a='LD', locke=1)
    st = dict(ag='BASED', msz='L', mem='ST', sz='L', op='MOV')
    return ([U(d='T%d' % k, const=4 * k, **src, **ld) for k in range(4)] +
            [U(a='T%d' % k, const=4 * k, **dst, **st) for k in range(4)] +
            [U(jc='EA0_AIP', jt=name + '.10'), U(last=1), U(ag='ADDC', agb='AY', agw='AY', const=16, last=1)])
_M16A = dict(agb='ZERO', dsel='IMMC')
R('M16S', *_m16(dict(agb='AY'), _M16A, 'M16S'))       # (Ay)[+],abs.L
R('M16L', *_m16(_M16A, dict(agb='AY'), 'M16L'))       # abs.L,(Ay)[+]
# X080=0: the same for whole lines, bits 3-0 of both addresses ignored (the decoder clears the absolute one's)
_line = lambda r, t: U(op='AND', sz='L', a='CONST', const=0xFFF0, b=r, d=t)
R('M16UA', _line('AY', 'T8'), _line('X1R', 'T9'), U(ag='ADDC', agb='X1R', agw='T10', const=16),
  *[U(op='MOV', sz='L', a='LD', d='T%d' % k, ag='BASED', agb='T8', const=4 * k, msz='L', mem='LD', locke=1) for k in range(4)],
  *[U(op='MOV', sz='L', a='T%d' % k, ag='BASED', agb='T9', const=4 * k, msz='L', mem='ST') for k in range(4)],
  U(op='MOV', sz='L', a='T10', d='X1R', ag='ADDC', agb='AY', agw='AY', const=16, last=1))
def _m16a(src, dst, name):
    u = _m16(src, dst, name)
    u[8] = U(jc='EA0_AIP', jt=name + '.11')
    return [_line('AY', 'T8')] + u
R('M16SA', *_m16a(dict(agb='T8'), _M16A, 'M16SA'))
R('M16LA', *_m16a(_M16A, dict(agb='T8'), 'M16LA'))
# CAS2: two locked reads (checked as writes, MC68040UM 8.4.6: both pages are
# writable before either store), the compare leaves eq in EX; the first write
# only on a match, the second always (Du2 or the second value read, with
# LOCKE); on a mismatch Dc1/Dc2 take the values read
R('CAS2',
  U(op='MOV', a='LD', d='T0', ag='BASED', agb='X1R', lock=1, wi=1),
  U(op='MOV', a='LD', d='T1', ag='BASED', agb='X2R', lock=1, wi=1),
  U(op='CAS2C', cond=0, a='X1DH', b='T0', ccr='NZVC'),
  U(op='CAS2C', cond=1, a='X2DC', b='T1', ccr='NZVC'),
  U(op='CAS2W', cond=0, a='X1DU', mem='ST', ag='BASED', agb='X1R', lock=1),
  U(op='CAS2W', cond=1, a='X2DU', b='T1', mem='ST', ag='BASED', agb='X2R', lock=1, locke=1),
  U(op='CAS2R', a='T0', b='X1DH', d='X1DH'),
  U(op='CAS2R', a='T1', b='X2DC', d='X2DC', last=1))

# CHK2/CMP2 <ea>,Rn: bounds at EA and EA + size; cond 'CHK2' carries
# {Rn is a data register, CHK2}
R('CHK2',
  U(ag='LEA0', agw='T1'),
  U(op='MOV', sz='L', a='LD', d='T0', ag='BASED', agb='T1', const=0),
  U(op='MOV', sz='L', a='LD', d='T2', ag='BASED', agb='T1', dsel='SZB'),
  U(op='LATCH', sz='L', a='T0'),
  U(op='CHK2B', cond='CHK2', a='T2', b='X1R', ccr='ZC', last=1))

# RTE: SR, PC and the format word; RTEF turns the format into the frame
# length (exception 14 on an unknown format), SP += length, then RTE loads SR
# and jumps.  Behind a throwaway frame (format $1) it does not jump: the back
# end starts this routine again, on the stack the new SR selects.  Nothing in
# a format $7 frame is for the CPU: CP, CU, CT and CM are never set (doc/ISA.md 4.1).
# But it is read before the stack pointer moves, for the read may have a bus error
R('RTE',
  U(op='MOV', sz='W', msz='W', a='LD', d='T1', ag='BASED', agb='SP', const=0, mfc='SUP'),
  U(op='MOV', sz='L', msz='L', a='LD', d='T2', ag='BASED', agb='SP', const=2, mfc='SUP'),
  U(op='MOV', sz='W', msz='W', a='LD', d='T3', ag='BASED', agb='SP', const=6, mfc='SUP'),
  U(op='RTEF', sz='L', a='T3', d='T0'),
  U(ag='ADDT0', agb='SP', agw='SP'),
  U(op='RTE', sz='L', a='T1', b='T2', ccr='XNZVC', br='B', last=1))
R('RTE7',
  U(op='MOV', sz='L', msz='L', a='LD', d='T3', ag='BASED', agb='SP', const=10, mfc='SUP'),       # half of EA; SSW
  U(ag='ADDC', agb='SP', agw='SP', const=60),
  U(op='RTE', sz='L', a='T1', b='T2', ccr='XNZVC', br='B', last=1))
# RTR: CCR = (SP)+ word, PC = (SP)+ long
R('RTR',
  U(op='MOV', sz='W', msz='W', a='LD', d='T1', ag='BASED', agb='SP', const=0),
  U(op='MOV', sz='L', msz='L', a='LD', d='T2', ag='BASED', agb='SP', const=2),
  U(op='CCRLOG', cond=3, a='T1', b='T2', ag='ADDC', agb='SP', agw='SP', const=6,
    ccr='XNZVC', br='B', last=1))

# MOVES: ext bit 11 = register to memory (DFC), else memory to register
# (SFC); an address register takes the operand sign-extended to 32 bits
R('MOVES',
  U(jc='EXT11', jt='MOVES.9'),
  U(jc='X1A', jt='MOVES.3'),
  U(op='MOV', a='EA0', b='X1R', d='X1R', mfc='SFC', last=1),
  U(op='MOV', a='EA0', d='T0', mfc='SFC'),
  U(jc='SZ_L', jt='MOVES.8'),
  U(jc='SZ_B', jt='MOVES.7'),
  U(op='EXT', sz='L', b='T0', d='X1R', last=1),
  U(op='EXTB', sz='L', b='T0', d='X1R', last=1),
  U(op='MOV', sz='L', a='T0', d='X1R', last=1),
  U(op='MOV', a='X1R', d='EA0', mfc='DFC', last=1))

# cache and MMU maintenance run at WB in the data memory unit: A is the
# address register, B the operation word (scope, caches, variant)
R('CACHE_OP', U(op='MISC', cond=3, sz='L', a='AY', b='OPW', ser=1, last=1))

# ------------------------------------------------------------------ FPU
# The FPU interface (rtl/ap68040_fpif.sv) runs the OP_FPU uops in EX; the
# microcode moves the data.  CHK (the instruction's words in the uop's
# target) comes before any FPU side effect.  Dynamic transfers are cancelled at AG (dyn):
# 1 FMOVEM slot dynk, 2 FSAVE word dynk, 3 FRESTORE word dynk, 4 FMOVEM
# control slot dynk (FPCR, FPSR, FPIAR).
FC = dict(CHK=0, DISP=1, GET=2, END=3, CRR=4, CRW=5, LIST=6, MVR=7, MVW=8,
          COND=9, DBCC=10, SV0=11, SVW=12, RS0=13, RSW=14, EAL=15)


def F(sub, **kw):
    kw.setdefault('sz', 'L')
    return U(op='FPU', cond=FC[sub], **kw)


def FCHK():
    return F('CHK')


# CHK and EAL in one uop (sz B marks it: the FPU interface latches the EA
# with the words); the operand's address goes to T11 for the transfers
def FCHKEA():
    return F('CHK', sz='B', ag='FEA', agw='T11')


def _fld(dst, off, **kw):
    # an operand long word at T11 + off (the instruction's address space)
    if dst == 'LATCH':
        return U(op='LATCH', sz='L', msz=kw.pop('msz', 'L'), a='LD', ag='BASED',
                 agb='T11', const=off, mem='LD', mfc='EAP', **kw)
    return U(op='MOV', sz='L', msz=kw.pop('msz', 'L'), a='LD', d=dst, ag='BASED',
             agb='T11', const=off, mem='LD', mfc='EAP', **kw)


def _fst(src, off, msz='L', **kw):
    return U(op='MOV', sz='L', msz=msz, a=src, ag='BASED', agb='T11', const=off,
             mem='ST', **kw)


R('FPU_GEN',
  U(jc='FP_OC0', jt='FPU_RRF.0'),
  FCHK(),
  U(jc='FP_OC0', jt='FPU_RR.0'),
  U(jc='FP_OC2', jt='FPU_IN.0'),
  U(jc='FP_OC3', jt='FPU_OUT.0'),
  U(jc='FP_OC45', jt='FPU_CR.0'),
  U(jc='FP_OC67', jt='FPU_MVM.0'),
  F('DISP', last=1))                       # opclass 001 never gets here (CHK)
R('FPU_RR', F('DISP', last=1))
# FPm to FPn: CHK and DISP in one uop (sz W marks it: the FPU interface
# checks, then dispatches in the same EX visit)
R('FPU_RRF', F('CHK', sz='W', last=1))
# <ea> to FPn
R('FPU_IN',
  U(jc='FMT_7', jt='FPU_RR.0'),            # FMOVECR: no operand
  U(jc='EA0_DN', jt='FPU_IND.0'),
  F('EAL', ag='FEA', agw='T11'),
  U(jc='FMT_12', jt='FPU_IN12.0'),
  U(jc='FMT_8', jt='FPU_IN8.0'),
  U(jc='FMT_2', jt='FPU_IN2.0'),
  U(jc='FMT_1', jt='FPU_IN1.0'),
  _fld('T0', 0),
  F('DISP', a='T0', ag='FUPD', last=1))
R('FPU_IN1', _fld('T0', 0, msz='B'), F('DISP', a='T0', ag='FUPD', last=1))
R('FPU_IN2', _fld('T0', 0, msz='W'), F('DISP', a='T0', ag='FUPD', last=1))
R('FPU_IN8', _fld('T0', 0), _fld('T1', 4), F('DISP', a='T0', b='T1', ag='FUPD', last=1))
R('FPU_IN12', _fld('T0', 0), _fld('T1', 4), _fld('LATCH', 8),
  F('DISP', a='T0', b='T1', ag='FUPD', last=1))
R('FPU_IND', F('DISP', a='EA0', last=1))
# The common forms straight through, chosen by D1 from the extension word
# and the EA (no jump words: each costs the sequencer a cycle): the same
# uops as the FPU_GEN / FPU_IN / FPU_OUT paths they replace
# <ea>, Dn or #imm to FPn: the last uop checks and dispatches (as FPU_RRF)
# with the operand's last long word its own access.  The first load of a
# longer one puts the address in T11 (cond 10: the FPU interface latches it
# for the exception frames); every load comes before the check, so D1 takes
# these only for an opmode the check accepts.  An immediate comes decoded:
# long words 0-2 in EA0, IMM2 and IMM.
def FLAST(**kw):
    return F('CHK', sz='W', mfc='EAP', last=1, **kw)


def _ld0():
    return U(op='MOV', sz='L', msz='L', a='LD', d='T0', ag='FEA', agw='T11',
             mem='LD', mfc='EAP', cond=10)


R('FPU_K_LD4',  FLAST(a='EA0', msz='L'))     # (also Dn, and #imm of B W L S)
R('FPU_K_LD2',  FLAST(a='EA0', msz='W'))
R('FPU_K_LD1',  FLAST(a='EA0', msz='B'))
R('FPU_K_LD8',  _ld0(),
  FLAST(a='T0', b='LD', msz='L', mem='LD', ag='FUPD', agb='T11', const=4))
R('FPU_K_LD12', _ld0(), _fld('T1', 4),
  FLAST(a='T0', b='T1', msz='L', mem='LD', ag='FUPD', agb='T11', const=8))
R('FPU_K_IMM8', U(op='MOV', sz='L', a='IMM2', d='T1'), FLAST(a='EA0', b='T1'))
R('FPU_K_IMM12', U(op='LATCH', sz='L', a='IMM'), U(op='MOV', sz='L', a='IMM2', d='T1'),
  FLAST(a='EA0', b='T1'))
# FPn to <ea>
# (the stores are the FPU's own uops: it can take them back, ap68040_fpif's st_kill)
R('FPU_OUT',
  U(jc='EA0_DN', jt='FPU_OUTD.0'),
  F('EAL', ag='FEA', agw='T11'),
  U(jc='FMT_12', jt='FPU_K_OUT12.1'),
  U(jc='FMT_8', jt='FPU_K_OUT8.1'),
  U(jc='FMT_2', jt='FPU_K_OUT2.1'),
  U(jc='FMT_1', jt='FPU_K_OUT1.1'),
  U(jc='ALWAYS', jt='FPU_K_OUT4.1'))
R('FPU_OUTD', F('DISP', b='EA0', d='EA0'), F('END', last=1))
R('FPU_K_OUTD', FCHK(), F('DISP', b='EA0', d='EA0'), F('END', last=1))
def _kout(n, msz='L'):
    st = dict(msz=msz, mem='ST', ag='BASED', agb='T11')
    return (FCHKEA(), F('DISP', **st),
            *[F('GET', a='CONST', const=4 * k, **st) for k in range(1, n)],
            F('END', ag='FUPD', last=1))


R('FPU_K_OUT4', *_kout(1))
R('FPU_K_OUT1', *_kout(1, 'B'))
R('FPU_K_OUT2', *_kout(1, 'W'))
R('FPU_K_OUT8', *_kout(2))
R('FPU_K_OUT12', *_kout(3))
# FMOVE(M) control registers: one slot each for FPCR, FPSR, FPIAR, the
# absent ones cancelled; Dn / An hold the single register
R('FPU_CR',
  U(jc='EXT13', jt='FPU_CRS.0'),
  U(jc='EA0_DN', jt='FPU_CRLR.0'),
  U(jc='EA0_AN', jt='FPU_CRLR.0'),
  F('EAL', ag='FEA', agw='T11'),
  *[u for k in range(3) for u in (
      _fld('T0', 0, dyn=4, dynk=k),
      F('CRW', a='T0', b='CONST', const=k),
      U(ag='ADDC', agb='T11', agw='T11', const=4, dyn=4, dynk=k))],
  F('END', ag='FUPD', last=1))
R('FPU_CRLR', *[F('CRW', a='EA0', b='CONST', const=k) for k in range(3)], F('END', last=1))
R('FPU_CRS',
  U(jc='EA0_DN', jt='FPU_CRSR.0'),
  U(jc='EA0_AN', jt='FPU_CRSR.0'),
  F('EAL', ag='FEA', agw='T11'),
  *[u for k in range(3) for u in (
      F('CRR', a='CONST', const=k, d='T0'),
      _fst('T0', 0, dyn=4, dynk=k),
      U(ag='ADDC', agb='T11', agw='T11', const=4, dyn=4, dynk=k))],
  F('END', ag='FUPD', last=1))
R('FPU_CRSR', *[F('CRR', a='CONST', const=k, d='EA0') for k in range(3)], F('END', last=1))
# FPCR or FPSR alone, not An (T080): one uop, with the check that CHK makes
# for a pending exception; const bits 1-0 the slot, 3-2 = 3 "alone".
# D1 enters at + 2 (a read) + 1 (FPSR)
R('FPU_K_CR',
  *[F('CRW', a='EA0', b='CONST', const=c, msz='L', mfc='EAP', last=1) for c in (12, 13)],
  *[F('CRR', a='CONST', const=c, d='EA0', msz='L', last=1) for c in (12, 13)])
# FMOVEM data registers: eight slots, the registers in processing order;
# T0 = the signed byte adjustment, T11 walks the transfers
R('FPU_MVM',
  F('LIST', a='FPDL', d='T0'),
  U(ag='ADDC', agb='T0', agw='T10', const=0),                  # AG waits for LIST: the slots are latched
  U(jc='EA0_APD', jt='FPU_MVPD.0'),
  U(jc='EA0_AIP', jt='FPU_MVPI.0'),
  F('EAL', ag='FEA', agw='T11'),
  U(jc='EXT13', jt='FPU_MVS.0'),
  U(jc='ALWAYS', jt='FPU_MVL.0'))
R('FPU_MVPD', U(ag='ADDT0', agb='AY', agw='T11'), U(jc='ALWAYS', jt='FPU_MVS.0'))
R('FPU_MVPI', U(ag='ADDC', agb='AY', agw='T11', const=0), U(jc='ALWAYS', jt='FPU_MVL.0'))
R('FPU_MVL',
  *[u for k in range(8) for u in (
      _fld('T2', 0, dyn=1, dynk=k), _fld('T3', 4, dyn=1, dynk=k),
      _fld('LATCH', 8, dyn=1, dynk=k),
      F('MVW', a='T2', b='T3'),
      U(ag='ADDC', agb='T11', agw='T11', const=12, dyn=1, dynk=k))],
  U(jc='EA0_AIP', jt='FPU_MVE.0'),
  F('END', last=1))
R('FPU_MVS',
  *[u for k in range(8) for u in (
      F('MVR', d='T2'), F('GET', a='CONST', const=4, d='T3'),
      F('GET', a='CONST', const=8, d='T4'),
      _fst('T2', 0, dyn=1, dynk=k), _fst('T3', 4, dyn=1, dynk=k),
      _fst('T4', 8, dyn=1, dynk=k),
      U(ag='ADDC', agb='T11', agw='T11', const=12, dyn=1, dynk=k))],
  U(jc='EA0_APD', jt='FPU_MVE.0'),
  F('END', last=1))
R('FPU_MVE', F('END', ag='ADDT0', agb='AY', agw='AY', last=1))
# FMOVEM data registers with a static list: the transfers of the registers
# in the list only.  D1 enters at FPU_KMV + 16 (a store) + 2 (n - 1), n the
# registers; the chain is entered n registers from its end, and the FPU
# interface takes the list's registers in turn.  T11 walks the operand
_pr = dict(msz='L', ag='POPR', agb='T11', agw='T11')
R('FPU_KMV', *[u for c in ('L', 'S') for n in range(1, 9) for u in (
    FCHKEA(), U(jc='ALWAYS', jt='FPU_KMV%s.%d' % (c, 3 * (8 - n))))])
R('FPU_KMVL', *([U(op='MOV', sz='L', a='LD', d='T0', mem='LD', mfc='EAP', **_pr),
                 U(op='MOV', sz='L', a='LD', d='T1', mem='LD', mfc='EAP', **_pr),
                 F('MVW', a='T0', b='T1', mem='LD', mfc='EAP', **_pr)] * 8),
  F('END', ag='FUPD', last=1))
R('FPU_KMVS', *([F('MVR', mem='ST', **_pr),
                 F('GET', a='CONST', const=4, mem='ST', **_pr),
                 F('GET', a='CONST', const=8, mem='ST', **_pr)] * 8),
  F('END', ag='FUPD', last=1))
ALIGN = {'FPU_KMV': 32, 'FPU_K_CR': 4}                  # (D1 forms the address without an adder)
# FBcc, FScc, FDBcc, FTRAPcc
R('FBCC',    F('COND', a='OPW', b='CONST', const=8, br='COND', last=1))      # alone, as FPU_K_CR's: T081
R('FSCC',    FCHK(), F('COND', sz='B', b='EA0R', d='EA0', last=1))
R('FDBCC',   FCHK(), F('DBCC', sz='S', b='DY', d='DY', br='COND', last=1))
R('FTRAPCC', FCHK(), F('COND', last=1))
R('FNOP',    F('CHK', last=1))            # FBF.W *+4 that fetch did not take: no condition to wait for
# FSAVE: the frame by the FPU state (NULL, IDLE, UNIMP, BUSY); -(An)
# writes below An and moves An once every word is out
R('FSAVE',
  FCHK(),
  F('SV0', d='T0'),
  U(ag='ADDC', agb='T0', agw='T10', const=0),                  # AG waits for SV0: the frame size is latched
  U(jc='EA0_APD', jt='FSAVE_PD.0'),
  U(ag='LEA0', agw='T11'),
  *[F('SVW', a='CONST', const=4 * k, msz='L', mem='ST', ag='BASED', agb='T11', dyn=2, dynk=k)
    for k in range(25)],
  F('END', last=1))
R('FSAVE_PD',
  U(ag='ADDT0', agb='AY', agw='T11'),
  *[F('SVW', a='CONST', const=4 * k, msz='L', mem='ST', ag='BASED', agb='T11', dyn=2, dynk=k)
    for k in range(25)],
  F('END', ag='ADDC', agb='T11', agw='AY', const=0, last=1))
# FRESTORE: the header decides the frame (anything unknown: format error);
# every word is read before the FPU state changes; (An)+ moves at the end
R('FRESTORE',
  FCHK(),
  U(jc='EA0_AIP', jt='FREST_PI.0'),
  U(ag='LEA0', agw='T11'),
  U(op='MOV', sz='L', msz='L', a='LD', d='T0', ag='BASED', agb='T11', mem='LD'),
  F('RS0', a='T0', d='T0'),
  U(ag='ADDC', agb='T0', agw='T10', const=0),                  # AG waits for RS0
  *[F('RSW', a='LD', b='CONST', const=4 * k, msz='L', mem='LD', ag='BASED', agb='T11',
      dyn=3, dynk=k) for k in range(1, 25)],
  F('END', last=1))
R('FREST_PI',
  U(ag='ADDC', agb='AY', agw='T11', const=0),
  U(op='MOV', sz='L', msz='L', a='LD', d='T0', ag='BASED', agb='T11', mem='LD'),
  F('RS0', a='T0', d='T0'),
  U(ag='ADDC', agb='T0', agw='T10', const=0),                  # AG waits for RS0
  *[F('RSW', a='LD', b='CONST', const=4 * k, msz='L', mem='LD', ag='BASED', agb='T11',
      dyn=3, dynk=k) for k in range(1, 25)],
  F('END', ag='ADDT0', agb='AY', agw='AY', last=1))

# exception routines.  At entry the back end has set S, cleared T, and
# written: T8 vector address, T9 PC to stack, T10 old SR, T11 address
# (format $2) / fault address, T12 format-vector word, T13 SSW
R('EXC_FMT0',
  U(op='MOV', sz='W', a='T12', ag='BASED', agb='SSP', const=-2, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', a='T9',  ag='BASED', agb='SSP', const=-6, msz='L', mem='ST', mfc='SUP'),
  U(op='MOV', sz='W', a='T10', ag='BASEDU', agb='SSP', const=-8, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', ag='BASED', agb='T8', const=0, msz='L', mem='LD', mfc='SUP',
    a='LD', br='A', cond=15, last=1))     # cond 15: the handler fetch
R('EXC_FMT2',
  U(op='MOV', sz='L', a='T11', ag='BASED', agb='SSP', const=-4, msz='L', mem='ST', mfc='SUP'),
  U(op='MOV', sz='W', a='T12', ag='BASED', agb='SSP', const=-6, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', a='T9',  ag='BASED', agb='SSP', const=-10, msz='L', mem='ST', mfc='SUP'),
  U(op='MOV', sz='W', a='T10', ag='BASEDU', agb='SSP', const=-12, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', ag='BASED', agb='T8', const=0, msz='L', mem='LD', mfc='SUP',
    a='LD', br='A', cond=15, last=1))     # cond 15: the handler fetch
# format $7 (MC68040UM 8.4.6): T7 = WB2S (0) and WB1S, T0 to T3 = PD0 (WB1D) to PD3; WB1A is the fault address again, for only a
# store that has left its instruction needs the handler to finish it.  No WB2, no WB3, no effective address (SSW CM is never set)
_f7 = [U(op='MOV', sz='L', a='T%d' % (3 - k) if k < 4 else 'T11' if k == 4 else 'ZERO', ag='BASED', agb='SSP', const=-4 * (k + 1),
         msz='L', mem='ST', mfc='SUP') for k in range(9)]
R('EXC_FMT7',
  *_f7,                                                     # PD3..WB3A area
  U(op='MOV', sz='L', a='T11', ag='BASED', agb='SSP', const=-40, msz='L', mem='ST', mfc='SUP'),  # FA
  U(op='MOV', sz='L', a='T7', ag='BASED', agb='SSP', const=-44, msz='L', mem='ST', mfc='SUP'), # WB2S WB1S
  U(op='MOV', sz='W', a='ZERO', ag='BASED', agb='SSP', const=-46, msz='W', mem='ST', mfc='SUP'), # WB3S
  U(op='MOV', sz='W', a='T13', ag='BASED', agb='SSP', const=-48, msz='W', mem='ST', mfc='SUP'),  # SSW
  U(op='MOV', sz='L', a='ZERO', ag='BASED', agb='SSP', const=-52, msz='L', mem='ST', mfc='SUP'),  # EA
  U(op='MOV', sz='W', a='T12', ag='BASED', agb='SSP', const=-54, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', a='T9',  ag='BASED', agb='SSP', const=-58, msz='L', mem='ST', mfc='SUP'),
  U(op='MOV', sz='W', a='T10', ag='BASEDU', agb='SSP', const=-60, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', ag='BASED', agb='T8', const=0, msz='L', mem='LD', mfc='SUP',
    a='LD', br='A', cond=15, last=1))     # cond 15: the handler fetch
R('EXC_RESET',
  U(op='MOV', sz='L', ag='BASED', agb='ZERO', const=0, msz='L', mem='LD', mfc='SUP',
    a='LD', d='ISP'),
  U(op='MOV', sz='L', ag='BASED', agb='ZERO', const=4, msz='L', mem='LD', mfc='SUP',
    a='LD', br='A', last=1))
# interrupts.  Autovectors only, so there is no acknowledge cycle: all is as
# for the others, the mask is raised too
R('EXC_IRQ',
  U(op='MOV', sz='W', a='T12', ag='BASED', agb='ISP', const=-2, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', a='T9',  ag='BASED', agb='ISP', const=-6, msz='L', mem='ST', mfc='SUP'),
  U(op='MOV', sz='W', a='T10', ag='BASEDU', agb='ISP', const=-8, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', ag='BASED', agb='T8', const=0, msz='L', mem='LD', mfc='SUP',
    a='LD', br='A', cond=15, last=1))     # cond 15: the handler fetch
# with M set (68020-68040): format $0 on the master stack, then a format $1
# throwaway frame on the interrupt stack with S set in its SR
R('EXC_IRQM',
  U(op='MOV', sz='W', a='T12', ag='BASED', agb='MSP', const=-2, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', a='T9',  ag='BASED', agb='MSP', const=-6, msz='L', mem='ST', mfc='SUP'),
  U(op='MOV', sz='W', a='T10', ag='BASEDU', agb='MSP', const=-8, msz='W', mem='ST', mfc='SUP'),
  U(op='OR', sz='W', a='CONST', const=0x1000, b='T12', d='T7'),
  U(op='OR', sz='W', a='CONST', const=0x2000, b='T10', d='T6'),
  U(op='MOV', sz='W', a='T7',  ag='BASED', agb='ISP', const=-2, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', a='T9',  ag='BASED', agb='ISP', const=-6, msz='L', mem='ST', mfc='SUP'),
  U(op='MOV', sz='W', a='T6',  ag='BASEDU', agb='ISP', const=-8, msz='W', mem='ST', mfc='SUP'),
  U(op='MOV', sz='L', ag='BASED', agb='T8', const=0, msz='L', mem='LD', mfc='SUP',
    a='LD', br='A', cond=15, last=1))     # cond 15: the handler fetch

# on at T9: a boundary at which there was nothing to do after all, RESET
R('EXC_RESUME', U(op='MOV', sz='L', a='T9', br='A', last=1))

# ----------------------------------------------------------------- AMMX
# (rtl/ap68040_ammx.sv).  <vea> comes as operand A, register b as B (the
# integer file's long word of D0-D7; D2 drops the write of any other d).
# Memory and #imm.Q: the first long word to the unit's latch, the second
# with the operation.  (An)+ / -(An) move with the last uop.
AC = dict(EX1=0, EXM=1, LDH=2, BS1=3, BSM=4, BS2=5, STR=6, STH=7, STL=8, MSK=9,
          MRH=10, MRL=11, VPM=12, TR1=13, TR2=14, SEC=15)


def A(sub, **kw):
    return U(op='AM', sz='L', cond=AC[sub], **kw)


_ea0 = dict(ag='FEA', agw='T11', msz='L')            # the operand's first long word
_ea4 = dict(ag='FUPD', agb='T11', const=4, msz='L')  # ... its second
_amld = A('LDH', a='LD', mem='LD', mfc='EAP', **_ea0)
_bd = dict(b='X1DL', d='X1D', last=1)
_bs2 = dict(a='X1D', **_bd)
R('AM_GEN', U(last=1))                               # (D1 names one of these)
R('AM_R',  A('EX1', a='EA0', **_bd))
R('AM_M',  _amld, A('EXM', a='LD', mem='LD', mfc='EAP', **_ea4, **_bd))
R('AM_Q',  A('LDH', a='EA0'), A('EXM', a='IMM2', **_bd))
R('AM_BR', A('BS1', a='EA0', b='X1DL'), A('BS2', **_bs2))
R('AM_BM', _amld,
  A('BSM', a='LD', b='X1DL', mem='LD', mfc='EAP', ag='BASED', agb='T11', const=4, msz='L'),
  A('BS2', ag='FUPD', **_bs2))
R('AM_BQ', A('LDH', a='EA0'), A('BSM', a='IMM2', b='X1DL'), A('BS2', **_bs2))
R('AM_PM', A('LDH', a='IMM'), A('VPM', a='X1DH', **_bd))
_sec = A('SEC', d='X1D1', last=1)                    # the second register of d:d2
_bd1 = dict(b='X1DL', d='X1D')
R('AM_2R', A('EX1', a='EA0', **_bd1), _sec)
R('AM_2M', _amld, A('EXM', a='LD', mem='LD', mfc='EAP', **_ea4, **_bd1), _sec)
R('AM_2Q', A('LDH', a='EA0'), A('EXM', a='IMM2', **_bd1), _sec)
R('AM_TR', A('TR1', a='EA0', b='TS1'), A('TR2', a='TS2', b='TS3', d='X1D'), _sec)
R('AM_PR', A('STH', b='X1DL'), A('STR', b='X1D', d='EA0', last=1))
R('AM_PS', A('STH', b='X1DL', mem='ST', **_ea0), A('STL', b='X1D', mem='ST', last=1, **_ea4))
R('AM_SR', A('STR', b='X1DL', d='EA0', last=1))
R('AM_ST', A('STH', b='X1DL', mem='ST', **_ea0), A('STL', b='X1DL', mem='ST', last=1, **_ea4))
R('AM_SM', A('MSK', a='X1D', b='X1DL', ag='FEA', agw='T11'),
  A('MRH', b='LD', mem='RMW', ag='BASED', agb='T11', const=0, msz='L'),
  A('MRL', b='LD', mem='RMW', last=1, **_ea4))

# ----------------------------------------------------------------- 68080, integer (rtl/ap68080_x080.sv picks the routine)
# E and B registers are in the wide file.  An instruction that names one or two of them works on T4 (the record's register wx)
# and T5 (wy) instead: PRE_* loads them, goes on at the instruction's routine, and POST_* writes back behind its last word
def W(reg, write, src=None):
    return U(op='AM', sz='L', cond=AC['EX1' if write else 'STR'], wide=1, const='xy'.index(reg),
             **{'a' if write else 'd': src or 'T%d' % (4 + 'xy'.index(reg))})


# FMOVE.D and the others with a double in Dn: its upper half (register x, const bit 1), its lower half in the integer file.
# T0 has the old upper half until the FPU has the result: a store that traps writes that one back
def WU(sub, **kw):
    return U(op='AM', sz='L', cond=AC[sub], wide=1, const=2, **kw)


R('FPU_K_LDQ',  WU('STH', d='T0'), FLAST(a='T0', b='DY'))
R('FPU_K_OUTQ', WU('STH', d='T0'), FCHK(), F('DISP', d='T0'), F('GET', a='CONST', const=4, d='DY'),
  A('LDH', a='T0'), WU('EXM', a='DY'), F('END', last=1))


def _last(u):
    u.f['last'] = 1
    return u


R('AM_MT', A('TR2', a='TS2', b='TS3'), A('TR1', a='EA0', b='TS1', d='X1D', last=1))    # MINTERM
# LOADI, STOREI: the register's number out of the unit; ap68080_issue.sv puts it into the record, as if it had come with
# the instruction.  An and Bn have 32 bits: STOREI writes 0 above them, and for a number without a register.
_ixn = U(op='LATCH', cond=1, sz='L', a='X1DL')
R('AM_LI', _ixn, U(jc='IX_WAIT', jt='AM_LI.1'), U(jc='EA0_MEM', jt='AM_M.0'), A('EX1', a='EA0', **_bd))
R('AM_LQ', _ixn, U(jc='IX_WAIT', jt='AM_LQ.1'), U(jc='ALWAYS', jt='AM_Q.0'))
R('AM_SI', _ixn, U(jc='IX_WAIT', jt='AM_SI.1'), U(jc='IX_Q', jt='AM_SI.13'), U(jc='IX_A', jt='AM_SI.7'), U(jc='IX_B', jt='AM_SI.9'),
  U(op='MOV', sz='L', a='ZERO', d='T5'), U(jc='ALWAYS', jt='AM_SI.10'),
  U(op='MOV', sz='L', a='X1R', d='T5'), U(jc='ALWAYS', jt='AM_SI.10'),
  W('y', 0),
  U(jc='EA0_MEM', jt='AM_SI.15'), A('LDH', a='ZERO'), A('EXM', a='T5', d='X1D', last=1),
  U(jc='EA0_MEM', jt='AM_ST.0'), A('STR', b='X1DL', d='EA0', last=1),
  U(op='MOV', sz='L', a='ZERO', mem='ST', **_ea0), U(op='MOV', sz='L', a='T5', mem='ST', last=1, **_ea4))
# LSW=16: these routines instead, at the same addresses (rtl/gen/ap68080_ucode_w.svh): 8 bytes are one access, `ld_w` and `st_w`, and the
# operand's address is used once.  STH and STR with a PACK are one step for both halves; an STL for memory is a store of 8 bytes, of a PACK from the
# unit's latch, so no other AMMX step may come between the two
WIDE = {
    'AM_M':  [A('EXM', a='EA0', msz='Q', mfc='EAP', **_bd),
              A('EXM', a='EA0', msz='Q', mfc='EAP', const=1, last=1)],       # 128 bits: VLOADM of one register, which is StartReg, not D:d
    'AM_BM': [A('BSM', a='EA0', b='X1DL', msz='Q', mfc='EAP'), A('BS2', **_bs2)],
    'AM_2M': [A('EXM', a='EA0', msz='Q', mfc='EAP', **_bd1), _sec],
    'AM_PR': [A('STR', a='X1DL', b='X1D', d='EA0', last=1)],
    'AM_PS': [A('STH', a='X1DL', b='X1D'), A('STL', d='EA0', msz='Q', last=1)],
    'AM_ST': [A('STL', b='X1DL', d='EA0', msz='Q', last=1),
              A('MSK', a='X1D', b='X1DL', d='EA0', msz='Q', last=1)],        # 128 bits: STOREMask, the store and its mask in one
    'FPU_K_LD8':  [FLAST(a='EA0', msz='Q')],
    'FPU_K_OUT8': _kout(1, 'Q'),
}
R('PRE_X',   W('x', 0), U(jc='RT2'))
R('PRE_Y',   W('y', 0), U(jc='RT2'))
R('PRE_XY',  W('x', 0), W('y', 0), U(jc='RT2'))
R('POST_X',  _last(W('x', 1)))
R('POST_Y',  _last(W('y', 1)))
R('POST_XY', W('x', 1), _last(W('y', 1)))
# DBcc with an E register writes it back before the branch
R('DBCC_E',  U(op='DBCC', cond='CC', b='T5', d='T4'), W('y', 1, 'T4'), U(op='DBCC', cond='CC', b='T5', br='COND', last=1))
R('MOVIW',   U(op='MOV', a='IMM', b='EA1R', d='EA1', ccr='NZVC', last=1))
R('MOVE_B',  U(op='MOV', a='DY', b='EA1R', d='EA1', ccr='NZVC', last=1))
R('MOVEA_B', U(op='MOV', a='EA0', d='DX', last=1))
R('LEA_B',   U(ag='LEA0', agw='T5', last=1))
R('LEA_BA',  U(op='MOV', a='DY', d='AX', last=1))
R('QUICK_B', U(op='EOP', a='QUICK', b='DY', d='DY', last=1))
R('CMP_B',   U(op='CMP', a='DY', b='DX', ccr='NZVC', last=1))
R('TOUCH',   U(last=1))
# PERM takes bytes of a and b by the selectors in the record's ext1; so do MOVEX and MOVEH, whose selectors D2 makes.
# cond 1: the flags are those of the upper half
R('PERM',    U(op='PERM', a='EA0', b='X1R', d='X1R', last=1))
_pm = dict(op='PERM', sz='L', msz='S')
R('MX_L',    U(a='EA0', b='X1R', d='X1R', ccr='NZVC', last=1, **_pm))
R('MX_LA',   U(a='EA0', d='T0', **_pm), U(op='MOV', sz='L', sxw='SW', a='T0', d='X1R', last=1))
R('MX_S',    U(a='X1R', b='EA0R', d='EA0', ccr='NZVC', last=1, **_pm))
R('MX_SA',   U(a='X1R', d='T0', **_pm), U(op='MOV', sz='L', sxw='SW', a='T0', d='EA0', last=1))
R('MH_L',    U(cond=1, a='EA0', b='X1R', d='X1R', ccr='NZVC', last=1, **_pm))
R('MH_LA',   U(a='EA0', b='X1R', d='X1R', last=1, **_pm))
# MOVE2, CLR8, CLR16: the address to T11.  Loads go to T0 and T1, and the registers get them when both are there, for the second
# may have a bus error and the first may load An; An moves in front of the loaded registers, for stores last
_fea = U(ag='FEA', agw='T11')
_m2 = dict(op='MOV', ag='BASED', agb='T11')


def _m2l(r, an, t, **kw):
    if an:
        return U(sz='L', msz='S', sxw='SW', a='LD', d=t, mfc='EAP', **_m2, **kw)
    return U(a='LD', b=r, d=t, mfc='EAP', **_m2, **kw)


_MVA = (dict(ccr='NZVC'), dict(sz='L'))              # to Dn, to An
for _n, _x, _y in (('DD', 0, 0), ('DA', 0, 1), ('AD', 1, 0), ('AA', 1, 1)):
    R('M2L_' + _n, _fea, _m2l('X1R', _x, 'T0'), _m2l('X2R', _y, 'T1', dsel='SZB'),
      U(op='MOV', a='T0', d='X1R', ag='FUPD', **_MVA[_x], **({} if _x else dict(b='X1R'))),
      U(op='MOV', a='T1', d='X2R', last=1, **_MVA[_y], **({} if _y else dict(b='X2R'))))
R('M2S', _fea, U(a='X1R', mem='ST', **_m2), U(a='X2R', mem='ST', dsel='SZB', ccr='NZVC', **_m2), U(ag='FUPD', last=1))
R('NBCD',    U(op='EOP', b='EA0', d='EA0', ccr='CCR', last=1))       # (as UNARY, whose other operations are the ALU's: they may go in a pair)
for _n in (8, 16):
    R('CLR%d' % _n, _fea, *[U(sz='L', msz='L', a='ZERO', mem='ST', const=_k, **_m2) for _k in range(0, _n, 4)],
      U(ag='FUPD', last=1))

# AMMX128: VMOVE8, VMOVE16 and the counted ones to memory.  The first step leaves the operand in the unit (ap68080_ammxv.sv, r; no register is
# written), which has it after the word in between.  No address register moves before the store, so what stops the store
# finds all of them as they were.  const bit 3: the store takes what the unit has left; its bytes: MSK.  VMV_8: 8 bytes, by the 64-bit form
_vmv = [U(), A('MSK', a='X1D', d='EA1', msz='Q', const=8), U(ag='FUPD', last=1)]
_vld = dict(a='LD', mem='LD', msz='Q', mfc='EAP', ag='FEA', agw='T11')
R('VMV_M',   A('EXM', locke=1, **_vld), *_vmv)
R('VMV_R',   A('EX1', a='EA0'), *_vmv[:1], _last(A('MSK', a='X1D', d='EA1', msz='Q', const=8)))
R('VMV_8',   A('EXM', **_vld), *_vmv[:1], A('STL', d='EA1', msz='Q', const=8), _vmv[2])

# AMMX128: TEX, REX.  The byte at An + X + Y * Dm; X and Y are the upper words of Ax and Ay (ap68080_dlane.sv: EA1R and X2R), Dn is DX.
# Not documented by Apollo, our choice: X and Y are signed (LSR: not), and TEX keeps bits 31-8 of Dn (b='ZERO', sz='L': clears them)
_tex = [U(op='ASR', sz='L', a='CONST', const=16, b='EA1R', d='T1'), U(op='ASR', sz='L', a='CONST', const=16, b='X2R', d='T0'),
        U(op='MUL', cond=0, sz='L', a='T0', b='X1DL', d='T0'), U(op='ADD', sz='L', a='AY', b='T1', d='T1')]
_txa = dict(op='MOV', sz='B', msz='B', ag='ADDT0', agb='T1', last=1)
R('AM_TEX',  *_tex, U(a='LD', b='DX', d='DX', mem='LD', **_txa))
R('AM_REX',  *_tex, U(a='DX', mem='ST', **_txa))

# ------------------------------------------------------------ entry params
EOP = {
    'OR': 'OR', 'AND': 'AND', 'SUB': 'SUB', 'ADD': 'ADD', 'EOR': 'EOR',
    'CMP': 'CMP', 'NEGX': 'NEGX', 'CLR': 'CLR', 'NEG': 'NEG', 'NOT': 'NOT',
    'NBCD': 'NBCD', 'ADDX': 'ADDX', 'SUBX': 'SUBX', 'ABCD': 'ABCD',
    'SBCD': 'SBCD', 'BTST': 'BTST', 'BCHG': 'BCHG', 'BCLR': 'BCLR',
    'BSET': 'BSET', 'PACK': 'PACK', 'UNPK': 'UNPK', 'ADDA': 'ADD',
    'SUBA': 'SUB', 'MULU': 'MUL', 'MULS': 'MUL', 'DIVU': 'DIV', 'DIVS': 'DIV',
    'ASL': 'ASL', 'ASR': 'ASR', 'LSL': 'LSL', 'LSR': 'LSR', 'ROL': 'ROL',
    'ROR': 'ROR', 'ROXL': 'ROXL', 'ROXR': 'ROXR', 'ASLW': 'ASL',
    'ASRW': 'ASR', 'LSLW': 'LSL', 'LSRW': 'LSR', 'ROLW': 'ROL', 'RORW': 'ROR',
    'ROXLW': 'ROXL', 'ROXRW': 'ROXR', 'ORSR': 'CCRLOG', 'ANDSR': 'CCRLOG',
    'EORSR': 'CCRLOG',
}
ECCR = {
    'ADD': 'XNZVC', 'SUB': 'XNZVC', 'ADDX': 'XNZVC', 'SUBX': 'XNZVC',
    'NEG': 'XNZVC', 'NEGX': 'XNZVC', 'ABCD': 'XNZVC', 'SBCD': 'XNZVC',
    'NBCD': 'XNZVC', 'ASL': 'XNZVC', 'ASR': 'XNZVC', 'LSL': 'XNZVC',
    'LSR': 'XNZVC', 'ROXL': 'XNZVC', 'ROXR': 'XNZVC', 'ASLW': 'XNZVC',
    'ASRW': 'XNZVC', 'LSLW': 'XNZVC', 'LSRW': 'XNZVC', 'ROXLW': 'XNZVC',
    'ROXRW': 'XNZVC',
    'ROL': 'NZVC', 'ROR': 'NZVC', 'ROLW': 'NZVC', 'RORW': 'NZVC',
    'OR': 'NZVC', 'AND': 'NZVC', 'EOR': 'NZVC', 'NOT': 'NZVC', 'CLR': 'NZVC',
    'CMP': 'NZVC', 'MULU': 'NZVC', 'MULS': 'NZVC', 'DIVU': 'NZVC',
    'DIVS': 'NZVC', 'ADDA': 'NONE', 'SUBA': 'NONE',
}
# signed multiply/divide and the CCR/SR logic variant ride in the cond field
ECOND = {'MULS': 1, 'DIVS': 1, 'ORSR': 1, 'ANDSR': 0, 'EORSR': 2}

# imm kind encoding for D1
IMMK = {None: 0, 'z': 1, 'B': 2, 'W': 3, 'L': 4, 'bcc': 5, 'trapcc': 6,
        'fbcc': 7}
SZC = {'B': 0, 'W': 1, 'L': 2, 'U': 2, 'z': 3, 'Z': 3}

# ---------------------------------------------------------------- assemble
ROM = []
ENTRY = {}


def resolve_jumps():
    for name in ORDER:
        while len(ROM) % ALIGN.get(name, 1):
            ROM.append(('pad', 0, U(last=1)))
        ENTRY[name] = len(ROM)
        ROM.extend((name, k, u) for k, u in enumerate(ROUTINES[name]))


def val(u, name):
    f = u.f
    jt = 0
    if f['jt'] is not None:
        rn, k = f['jt'].split('.')
        jt = ENTRY[rn] + int(k)
    op = f['op']
    op_inst = 1 if op == 'EOP' else 0
    opc = 0 if op in (None, 'EOP') else OPS[op]
    cond = f['cond']
    cond_inst = 7 if f['wide'] else CSRC.get(cond, 0) if not isinstance(cond, int) else 0
    condc = cond if isinstance(cond, int) else 0
    ccr = f['ccr']
    ccr_inst = 1 if ccr == 'CCR' else 0
    ccrc = 0 if ccr in (None, 'CCR') else CCR[ccr]
    v = dict(
        op_inst=op_inst, op=opc, sz=SZ[f['sz']], msz=SZ[f['msz']],
        cond_inst=cond_inst, cond=condc, ccr_inst=ccr_inst, ccr=ccrc,
        a=sel(f['a']), b=sel(f['b']), d=sel(f['d']), sxw=SXW[f['sxw']],
        ag=AGM[f['ag'] or 'NONE'], agb=sel(f['agb']), agw=sel(f['agw']),
        dsel=DSEL[f['dsel']], cval=f['const'] & 0xFFFF,
        mem=MEM[f['mem']], mfc=MFC[f['mfc']], lock=f['lock'], locke=f['locke'], wi=f['wi'],
        br=BR[f['br']],
        last=f['last'], ser=f['ser'], noupd=f['noupd'], upd2=f['upd2'],
        jc=JC[f['jc']], jt=jt, loop=f['loop'], dyn=f['dyn'], dynk=f['dynk'])
    return v


LAYOUT = [('op_inst', 1), ('op', 7), ('sz', 2), ('msz', 3), ('cond_inst', 3),
          ('cond', 4), ('ccr_inst', 1), ('ccr', 5), ('a', 6), ('b', 6),
          ('d', 6), ('sxw', 2), ('ag', 4), ('agb', 6), ('agw', 6),
          ('dsel', 3), ('cval', 16), ('mem', 2), ('mfc', 3), ('lock', 1),
          ('locke', 1), ('wi', 1),
          ('br', 3), ('last', 1), ('ser', 1), ('noupd', 1), ('upd2', 1),
          ('jc', 6), ('jt', 10), ('loop', 1), ('dyn', 3), ('dynk', 5)]
WIDTH = sum(w for _, w in LAYOUT)


def pack(v):
    x = 0
    for n, w in LAYOUT:
        assert 0 <= v[n] < (1 << w), (n, v[n])
        x = (x << w) | v[n]
    return x


def emit():
    os.makedirs(OUT, exist_ok=True)
    resolve_jumps()
    assert len(ROM) <= 1024, len(ROM)

    # shared definitions
    with open(os.path.join(OUT, 'ap68040_upkg.sv'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write('package ap68040_upkg;\n')
        f.write('localparam int UW = %d;\n' % WIDTH)
        f.write('typedef struct packed {\n')
        for n, w in LAYOUT:
            f.write('\tlogic [%d:0] %s;\n' % (w - 1, n))
        f.write('} uword_t;\n')
        for n, i in SYMI.items():
            f.write('localparam logic [5:0] S_%s = 6\'d%d;\n' % (n, i))
        for n, i in AGM.items():
            f.write('localparam logic [3:0] AGM_%s = 4\'d%d;\n' % (n, i))
        for n, i in DSEL.items():
            f.write('localparam logic [2:0] DS_%s = 3\'d%d;\n' % (n, i))
        for n, i in JC.items():
            f.write('localparam logic [5:0] JC_%s = 6\'d%d;\n' % (n, i))
        for n in ['EXC_FMT0', 'EXC_FMT2', 'EXC_FMT7', 'EXC_RESET', 'EXC_IRQ', 'EXC_IRQM', 'EXC_RESUME', 'RTE', 'RTE7',
                  'DEC_EXC', 'BCC', 'BSR', 'DBCC', 'FBCC', 'FNOP', 'FDBCC', 'FPU_GEN',
                  'TRAP', 'ILLEGAL', 'MOVEM_RM', 'MOVEM_MR',
                  'MULL', 'MACL', 'CAS', 'M16U', 'M16S', 'M16L', 'M16UA', 'M16SA', 'M16LA', 'MOVEC_RD', 'MOVEC_WR', 'JSR', 'JSR_K', 'JMP', 'RTS', 'UNARY',
                  'FPU_K_LD1', 'FPU_K_LD2', 'FPU_K_LD4', 'FPU_K_LD8', 'FPU_K_LD12', 'FPU_K_LDQ', 'FPU_K_OUTQ',
                  'FPU_K_IMM8', 'FPU_K_IMM12', 'FPU_K_OUTD', 'FPU_K_OUT1', 'FPU_K_OUT2',
                  'FPU_K_OUT4', 'FPU_K_OUT8', 'FPU_K_OUT12', 'FPU_KMV', 'FPU_K_CR',
                  'SR_LOG', 'MOVE_FROM_SR', 'AM_GEN', 'AM_PM', 'AM_R', 'AM_M', 'AM_Q', 'AM_BR', 'AM_BM', 'AM_BQ', 'AM_SR', 'AM_ST', 'AM_SM',
                  'AM_2R', 'AM_2M', 'AM_2Q', 'AM_TR', 'AM_PR', 'AM_PS', 'AM_MT', 'AM_LI', 'AM_LQ', 'AM_SI',
                  'PRE_X', 'PRE_Y', 'PRE_XY', 'POST_X', 'POST_Y', 'POST_XY', 'DBCC_E', 'MX_L', 'MX_LA', 'MX_S', 'MX_SA', 'MH_L', 'MH_LA',
                  'M2L_DD', 'M2L_DA', 'M2L_AD', 'M2L_AA', 'M2S', 'CLR8', 'CLR16', 'VMV_M', 'VMV_R', 'VMV_8', 'AM_TEX', 'AM_REX']:
            f.write('localparam logic [9:0] UA_%s = 10\'d%d;\n' % (n, ENTRY[n]))
        f.write('// the predecoder table word (tools/ucode.py emit_pdrom)\n')
        f.write('typedef struct packed {\n\tlogic [1:0] kind;\n\tlogic [4:0] alt;\n\tlogic [8:0] ent;\n'
                '\tlogic [1:0] szc;\n\tlogic [1:0] nfix;\n\tlogic [2:0] immk;\n\tlogic ea0v;\n\tlogic ea1v;\n'
                '\tlogic fpg;\n\tlogic leg1;\n\tlogic [4:0] leg0;\n} pdw_t;\n')
        f.write("localparam logic [8:0] PD_NOENT = 9'd511;\n")
        f.write('endpackage\n')

    # ROM
    with open(os.path.join(OUT, 'ap68040_ucode_rom.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write('function automatic uword_t ucode_rom(input logic [9:0] a);\n')
        f.write('\tcase (a)\n')
        for i, (name, k, u) in enumerate(ROM):
            f.write("\t\t10'd%d: ucode_rom = %d'h%x;  // %s.%d\n" %
                    (i, WIDTH, pack(val(u, name)), name, k))
        f.write("\t\tdefault: ucode_rom = '0;\n\tendcase\nendfunction\n")

    # the same ROM as memory initialization (useq reads it from block RAM)
    with open(os.path.join(OUT, 'ap68040_ucode_init.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write('for (int i = 0; i < 1024; i++) urom[i] = \'0;\n')
        for i, (name, k, u) in enumerate(ROM):
            f.write("urom[%d] = %d'h%x;  // %s.%d\n" %
                    (i, WIDTH, pack(val(u, name)), name, k))

    # LSW=16: over it
    with open(os.path.join(OUT, 'ap68080_ucode_w.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        for name, us in WIDE.items():
            assert len(us) <= len(ROUTINES[name]), name
            for k, u in enumerate(us):
                f.write("urom[%d] = %d'h%x;  // %s.%d\n" % (ENTRY[name] + k, WIDTH, pack(val(u, name)), name, k))

    # decoder: parallel match of every pattern, each excluded by the more
    # specific patterns that overlap it (one-hot), then OR trees
    ents = list(T)
    def fixed(e):
        return sum(c in '01' for c in e.pat)
    def inter(x, y):
        return all(not (a in '01' and b in '01' and a != b) for a, b in zip(x.pat, y.pat))
    def mv(e):
        m = v = 0
        for i, c in enumerate(e.pat):
            bit = 15 - i
            if c in '01':
                m |= 1 << bit
                if c == '1':
                    v |= 1 << bit
        return m, v
    with open(os.path.join(OUT, 'ap68040_dec_pla.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write('// Operation word decoder: every pattern is matched in parallel and\n')
        f.write('// excluded by the more specific patterns overlapping it, so exactly\n')
        f.write('// one entry (or none) is selected; attributes are OR trees.\n')
        f.write('localparam int NENT = %d;\n' % len(ents))
        f.write('typedef struct packed {\n\tlogic match;\n\tlogic [8:0] ent;\n\tlogic [9:0] rt;\n'
                '\tlogic [6:0] eop;\n\tlogic [3:0] econd;\n\tlogic econd_v;\n'
                '\tlogic [4:0] ccr;\n'
                '\tlogic [1:0] szc;\n\tlogic [11:0] ea0m;\n\tlogic [11:0] ea1m;\n'
                '\tlogic [1:0] nfix;\n\tlogic [2:0] immk;\n\tlogic priv;\n'
                '\tlogic [5:0] jc0;\n\tlogic [9:0] jt0;\n\tlogic ea0v;\n\tlogic ea1v;\n\tlogic [1:0] fea;\n\tlogic t0;\n'
                '} pla_t;\n')
        # entry selection
        f.write('function automatic logic [NENT-1:0] dec_sel(input logic [15:0] op);\n')
        f.write('\tlogic [NENT-1:0] m, s;\n')
        for i, e in enumerate(ents):
            m, v = mv(e)
            zc = " && (op[7:6] != 2'b11)" if e.sz == 'z' else ''
            f.write("\tm[%d] = ((op & 16'h%04x) == 16'h%04x)%s;  // %s %s\n" % (i, m, v, zc, e.name, e.rt))
        for i, e in enumerate(ents):
            ex = [j for j, x in enumerate(ents) if x is not e and fixed(x) > fixed(e) and inter(e, x)]
            if ex:
                f.write('\ts[%d] = m[%d] & ~(%s);\n' % (i, i, ' | '.join('m[%d]' % j for j in ex)))
            else:
                f.write('\ts[%d] = m[%d];\n' % (i, i))
        f.write('\tdec_sel = s;\nendfunction\n\n')
        f.write('// a 68080 instruction, not one of the 68040 (whether its operands are legal or not)\n')
        f.write('function automatic logic x080_only(input logic [15:0] op);\n\tx080_only = ')
        f.write(' ||\n\t            '.join("(op & 16'h%04x) == 16'h%04x" % mv(e) for e in ents if e.x080))
        f.write(';\nendfunction\n\n')
        # attributes of an entry index
        lits = []
        f.write('function automatic pla_t ent_attr(input logic [8:0] ent, input logic hit);\n')
        f.write("\tent_attr = '0;\n\tcase (ent)\n")
        for i, e in enumerate(ents):
            mask0 = 0 if e.ea0 is None else sum(1 << k for k, mm in enumerate(MODES) if mm in e.ea0)
            mask1 = 0 if e.ea1 is None else sum(1 << k for k, mm in enumerate(MODES) if mm in e.ea1)
            eop = OPS[EOP[e.name]] if e.name in EOP else 0
            ec = ECOND.get(e.name)
            ccr = CCR[ECCR.get(e.name, 'NONE')]
            u0 = ROUTINES[e.rt][0].f
            jc0 = JC[u0['jc']]
            jt0 = 0
            if u0['jt'] is not None:
                rn, k = u0['jt'].split('.')
                jt0 = ENTRY[rn] + int(k)
            lit = ("'{1'b1, 9'd%d, 10'd%d, 7'd%d, 4'd%d, 1'b%d, 5'h%x, 2'd%d, 12'h%03x, 12'h%03x, 2'd%d, 3'd%d, 1'b%d, 6'd%d, 10'd%d, 1'b%d, 1'b%d, 2'd%d, 1'b%d}"
                   % (i, ENTRY[e.rt], eop, ec or 0, 1 if ec is not None else 0,
                      ccr, SZC[e.sz], mask0, mask1, e.nfix, IMMK[e.imm],
                      1 if e.priv else 0, jc0, jt0, e.ea0 is not None,
                      e.ea1 is not None, e.fea, e.rt in T0_RT))
            lits.append((lit, e.name, e.rt))
            f.write("\t\t9'd%d: ent_attr = %s;  // %s %s\n" % (i, lit, e.name, e.rt))
        f.write("\t\tdefault: ;\n\tendcase\n\tif (!hit) ent_attr = '0;\nendfunction\n\n")
        # the same from the one-hot selection: every attribute bit an OR of
        # the selecting entries (no index encode and table lookup in series)
        f.write('function automatic pla_t ent_attr_oh(input logic [NENT-1:0] s);\n')
        f.write("\tpla_t a;\n\ta = '0;\n")
        for i, (lit, nm, rt) in enumerate(lits):
            # (the packed struct's bits: the fields concatenated)
            f.write("\tif (s[%d]) a = a | %s;  // %s %s\n" % (i, lit[1:], nm, rt))
        f.write('\tent_attr_oh = a;\nendfunction\n\n')
        # the same table as a clocked case: the ROM inference pattern (block RAM)
        with open(os.path.join(OUT, 'ap68040_attr_rom.svh'), 'w') as g:
            g.write('// generated by tools/ucode.py - do not edit\n')
            g.write('// D1\'s attribute ROM contents (block RAM initialization)\n')
            g.write("for (int i = 0; i < 512; i++) attr_rom[i] = '0;\n")
            for i, (lit, nm, rt) in enumerate(lits):
                g.write("attr_rom[%d] = %s;  // %s %s\n" % (i, lit[1:], nm, rt))
        # one-hot -> index
        f.write('function automatic logic [8:0] sel_index(input logic [NENT-1:0] s);\n')
        f.write("\tlogic [8:0] x;\n\tx = '0;\n")
        f.write('\tfor (int i = 0; i < NENT; i++) if (s[i]) x = x | 9\'(i);\n')
        f.write('\tsel_index = x;\nendfunction\n')
        # the decode as a whole, for code that wants the old interface
        f.write('function automatic pla_t dec_pla(input logic [15:0] op);\n')
        f.write('\tlogic [NENT-1:0] s;\n\ts = dec_sel(op);\n')
        f.write('\tdec_pla = ent_attr(sel_index(s), |s);\nendfunction\n')
    # expected decode of every operation word for the exhaustive bench:
    # entry index + 1 (0 = illegal) of the hardware's rule (pattern, then EA)
    from isa import bits_match, ea_legal
    idx = {id(e): i for i, e in enumerate(ents)}
    os.makedirs(os.path.join(HERE, '..', 'tb', 'build'), exist_ok=True)
    with open(os.path.join(HERE, '..', 'tb', 'build', 'dec_expect.hex'), 'w') as f:
        for op in range(65536):
            e = bits_match(op)
            if e is None:
                f.write('000\n')
            else:
                f.write('%03x\n' % ((idx[id(e)] + 1) | (0x400 if ea_legal(e, op) else 0)))
    emit_pdrom(ents, idx, bits_match)
    emit_pair(ents)
    emit_predec(bits_match)
    emit_predec(bits_match, '_v')
    print('ucode: %d words of %d bits, %d routines' % (len(ROM), WIDTH, len(ORDER)))


# The predecoder's table (rtl/gen/ap68040_pd_rom.svh, block RAM): one word
# per operation word bits 15:3 -- the entry (ent), and what the predecoder
# needs to size the instruction and check its EAs: szc, nfix, immk, ea0v,
# ea1v, fpg (an FPU general instruction: a slow immediate), leg1 (EA1 legal:
# its mode and register are in bits 15:6), leg0 (EA0 legal: bit 0 for modes
# 0-6, bits r for mode 7's registers r = 0..4).  Where the entry depends on
# the register field (bits 2:0) too, the word names an alternate: kind 1,
# register 4 takes alternate word alt (ORI/ANDI/EORI to CCR/SR, CAS2,
# ILLEGAL), but with alt = 31 register 7 does (VPERM); kind 2, registers 2, 3, 4 take alt, alt + 1, alt + 2 (TRAPcc,
# FTRAPcc); kind 3, register r takes alt + r (the $4E7x and $4E7A/B groups).
# The alternates are a small table in logic (rtl/gen/ap68040_pd_alt.svh).
# ent 511 is "no entry".
def emit_pdrom(ents, idx, bits_match):
    from isa import ea_name
    NOENT = 511
    def word(e, hi, md):
        if e is None:
            return (NOENT, 0, 0, 0, 0, 0, 0, 0, 0)
        ea0v = e.ea0 is not None
        ea1v = e.ea1 is not None
        m1, r1 = (hi >> 0) & 7, (hi >> 3) & 7          # bits 8:6 and 11:9 of the opword
        leg1 = 1 if (not ea1v or (ea_name(m1, r1) is not None and ea_name(m1, r1) in e.ea1)) else 0
        if md < 7:
            ok = 1 if (not ea0v or MODES[md] in e.ea0) else 0
            leg0 = 0x1F if ok else 0
        else:
            leg0 = 0
            for r in range(5):
                if not ea0v or ea_name(7, r) in e.ea0:
                    leg0 |= 1 << r
        return (idx[id(e)], SZC[e.sz], e.nfix, IMMK[e.imm], int(ea0v), int(ea1v),
                1 if e.rt in ('FPU_GEN', 'AM_GEN', 'AM_PM') else 0, leg1, leg0)
    def pack25(w):
        ent, szc, nfix, immk, ea0v, ea1v, fpg, leg1, leg0 = w
        return (ent << 16) | (szc << 14) | (nfix << 12) | (immk << 9) | (ea0v << 8) | (ea1v << 7) | (fpg << 6) | (leg1 << 5) | leg0
    own = [e for e in ents if e.x080 != 2]   # the AP68040's table: what it has
    alts = []                       # alternate words, in order
    altk = {}                       # a run of words -> its first code
    def alt_run(ws):
        key = tuple(ws)
        if key not in altk:
            altk[key] = len(alts)
            alts.extend(ws)
        return altk[key]
    vp = None                       # the word of code 31
    rom = {}
    nk = [0, 0, 0, 0]
    for hi in range(1024):
        for md in range(8):
            es = [bits_match((hi << 6) | (md << 3) | r, own) for r in range(8)]
            ws = [word(e, hi, md) for e in es]
            base, kind, alt = ws[0], 0, 0
            if len(set(ws)) == 1:
                pass
            elif md == 7 and ws[0] == ws[1] == ws[2] == ws[3] == ws[5] == ws[6] == ws[7] and ws[4] != ws[0]:
                kind, alt = 1, alt_run([ws[4]])
            elif md == 7 and len(set(ws[:7])) == 1:
                assert vp in (None, ws[7])
                kind, alt, vp = 1, 31, ws[7]
            elif md == 7 and ws[0] == ws[1] == ws[5] == ws[6] == ws[7] and ws[2] != ws[0]:
                kind, alt = 2, alt_run(ws[2:5])
            else:
                kind, alt = 3, alt_run(ws)
            nk[kind] += 1
            rom[(hi << 3) | md] = (kind << 30) | (alt << 25) | pack25(base)
    emit_pdrom80(ents, bits_match, word, pack25)
    assert len(alts) <= 31, len(alts)
    alts += [alts[0]] * (31 - len(alts)) + [vp]
    dflt = pack25(word(None, 0, 0))
    with open(os.path.join(OUT, 'ap68040_pd_rom.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write('// the predecoder table: pd_rom[{op[15:6], op[5:3]}] (block RAM initialization)\n')
        # (two loops: Quartus elaborates at most 5000 iterations of one)
        f.write("for (int i = 0; i < 4096; i++) pd_rom[i] = 32'h%08x;\n" % dflt)
        f.write("for (int i = 4096; i < 8192; i++) pd_rom[i] = 32'h%08x;\n" % dflt)
        for a in sorted(rom):
            if rom[a] != dflt:
                f.write("pd_rom[%d] = 32'h%08x;\n" % (a, rom[a]))
    with open(os.path.join(OUT, 'ap68040_pd_alt.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write('// the predecoder table\'s alternate words (selected by the register field)\n')
        f.write("function automatic logic [24:0] pd_alt(input logic [4:0] k);\n\tcase (k)\n")
        for i, w in enumerate(alts):
            nm = ents[w[0]].name if w[0] != NOENT else '-'
            f.write("\t\t5'd%d: pd_alt = 25'h%07x;  // %s\n" % (i, pack25(w), nm))
        f.write("\t\tdefault: pd_alt = 25'h%07x;\n\tendcase\nendfunction\n" % dflt)
    print('pd_rom: %d rows with alternates (kinds 1/2/3: %d/%d/%d), %d alternate words' % (sum(nk[1:]), nk[1], nk[2], nk[3], len(alts)))


# The same table for ap68080_decode, without kind, alt and fpg.  Where the entry depends on the register field, the table has
# the most frequent word and a function of the whole operation word the others: decoder and block RAM work at the same time.
def emit_pdrom80(ents, bits_match, word, pack25):
    def pack24(w):
        x = pack25(w)
        return ((x >> 7) << 6) | (x & 0x3F)
    dflt = pack24(word(None, 0, 0))
    others = {}                     # word -> operation words
    with open(os.path.join(OUT, 'ap68080_pd_rom.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write("for (int i = 0; i < 4096; i++) pd_rom[i] = 24'h%06x;\n" % dflt)
        f.write("for (int i = 4096; i < 8192; i++) pd_rom[i] = 24'h%06x;\n" % dflt)
        for hi in range(1024):
            for md in range(8):
                row = (hi << 3) | md
                ws = [pack24(word(bits_match((row << 3) | r), hi, md)) for r in range(8)]
                base = max(ws, key=ws.count)
                if base != dflt:
                    f.write("pd_rom[%d] = 24'h%06x;\n" % (row, base))
                for r in range(8):
                    if ws[r] != base:
                        others.setdefault(ws[r], []).append((row << 3) | r)
    with open(os.path.join(OUT, 'ap68080_pd_alt.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write("function automatic logic [24:0] pd_other(input logic [15:0] op);   // {this word instead of the table's, word}\n\tcase (op)\n")
        for w in sorted(others):
            f.write('\t\t%s: pd_other = {1\'b1, 24\'h%06x};\n' % (', '.join("16'h%04x" % o for o in others[w]), w))
        f.write("\t\tdefault: pd_other = '0;\n\tendcase\nendfunction\n")
    print('ap68080: %d operation words beside the table, %d words' % (sum(map(len, others.values())), len(others)))


# The predecoder of the fetch unit (ap68080_predec.sv): what the operation word alone says about the length (pdl_t).  Block RAM
# has a word for bits 15:6 with, for each output, which pattern over the operand address it has (the few there are, numbered); the
# column codes of bits 5:0 and these numbers give the output in one or two levels of logic.
#
# To change it:
# Inputs    predec(op, e): op the operation word, e its entry in tools/isa.py (None: illegal, which counts as one word); nothing else is known here.
#           b2 b1 b0 = words without the index extensions, l0* l1* = those of EA0 and EA1, one = lane1(op).
# Files     python3 tools/ucode.py writes ap68080_predec.svh (PW, pcol, ppat) and ap68080_predec_rom.svh (the 1024 words).  They belong together.
# AMMX128=1 has a second pair, ap68080_predec_v*: opcodes that are no entry of isa.py (the moves from a V register) are two words there.
# Proof     tb/run_unit.sh predec: all 65,536 words in both places, PIPES 1 and 2, X080 0 and 1, against tb/unit/predec_ref.sv, which
#           must learn the new lengths by itself and not from this file; +bad: a planted fault must be found.  Then tb/build_decode.sh (lane 1).
# Room      none free: 1024 words of 36 bits are one RAMB36 with two ports, and the assert below stops at 37 bits.  But the numbers in it have
#           room: b1 25 and b0 24 of 32 patterns; b2 x0 x1 l0h l1h l1l 3 of 4; l0l and br 4 of 4, fpg and imm 2 of 2 (one more: one bit
#           more); column codes c 16 of 16, co 8 of 8, cb 3 of 4. (Without the V moves.)
def lane1(o):
    """What lane 1 of D2 (ap68080_dlane, LONG=0) can do.  A superset of what may go in a group of two (emit_pair); none of them can
    take an exception in D2, is an FPU or AMMX instruction, or has a B register (tb/tb_decode.sv compares it with lane 0)."""
    b = lambda n: o >> n & 1
    s3, bn = (o >> 6 & 3) == 3, (o >> 3 & 7) == 1
    rr = b(8) and not o >> 4 & 3                                    # Dx,Dy or -(Ax),-(Ay)
    r, k = o >> 9 & 7, o >> 12
    if k == 0:       return not bn if b(8) else r != 7 and (o & 63) != 0x3C and (not s3 or r == 4)
    if k == 1:       return not bn and (o >> 6 & 7) != 1
    if k in (2, 3, 6): return True
    if k == 4:       return ((not b(8) and not s3 and (not b(11) or (o >> 8 & 15) == 10)) or          # NEGX, CLR, NEG, NOT, TST
                             o >> 3 in (0x4840 >> 3, 0x49C0 >> 3) or                                  # SWAP, EXTB
                             (o >> 7 == 0x4880 >> 7 and not o >> 3 & 7) or ((o >> 6 & 7) == 7 and o >> 4 & 3 != 0) or     # EXT, LEA
                             o >> 7 == 0x4E80 >> 7 or o == 0x4E75)                                    # JSR, JMP, RTS
    if k == 5:       return (o >> 3 & 31) != 1 and not ((o >> 3 & 31) == 31 and o >> 1 & 3)
    if k == 7:       return not b(8)
    if k in (8, 12): return not s3 and not rr
    if k in (9, 13): return s3 or not rr
    if k == 11:      return s3 or not (b(8) and bn)
    return False


PD_F = ('br', 'fpg', 'imm', 'x0', 'x1', 'b2', 'b1', 'b0', 'l0h', 'l0l', 'l1h', 'l1l', 'one')


def predec(op, e):
    """pdl_t of an operation word, e its entry; the fields of PD_F (amw is bit 8 of the word)."""
    from isa import ea_legal, ea_name
    n0, n1 = ea_name(op >> 3 & 7, op & 7), ea_name(op >> 6 & 7, op >> 9 & 7)
    o3 = op >> 3
    br = (op >> 12 == 6 or op >> 7 == 0x4E80 >> 7 or op in (0x4E74, 0x4E75, 0x4E77) or (op >> 12 == 5 and o3 & 31 == 25) or
          op >> 7 == 0xF280 >> 7 or o3 == 0xF248 >> 3)
    d = dict.fromkeys(PD_F, 0)
    d['br'], d['b0'] = int(br), 1               # an illegal word: one word, and D2's exception
    if e is None or not ea_legal(e, op):
        return d
    l = (op >> 6 & 3) == 2 if SZC[e.sz] == 3 else SZC[e.sz] == 2
    k = IMMK[e.imm]
    n = [0, 1 + l, 1, 1, 2, {0: 1, 255: 2}.get(op & 255, 0), {2: 1, 3: 2}.get(op & 7, 0), 2 if op & 64 else 1][k]
    xl = lambda m: {'Ad16': 1, 'absW': 1, 'pc16': 1, 'Ax': 1, 'pcx': 1, 'absL': 2, 'imm': 1 + l}.get(m, 0)
    m0, m1 = n0 if e.ea0 is not None else None, n1 if e.ea1 is not None else None
    w, l0, l1 = 1 + e.nfix + n, xl(m0), xl(m1)
    d.update(fpg=e.rt == 'FPU_GEN', imm=e.rt in ('FPU_GEN', 'AM_GEN') and m0 == 'imm', x0=m0 in ('Ax', 'pcx'), x1=m1 in ('Ax', 'pcx'),
             b2=w >> 2 & 1, b1=w >> 1 & 1, b0=w & 1, l0h=l0 >> 1, l0l=l0 & 1, l1h=l1 >> 1, l1l=l1 & 1,
             one=lane1(op) and m0 not in ('pc16', 'pcx'))     # (lane 1 has no adder for a PC-relative operand)
    return {k: int(v) for k, v in d.items()}


def emit_predec(bits_match, v=''):     # '_v': the tables for AMMX128=1, where a move from a V register has two words
    d = [predec(op, bits_match(op)) for op in range(65536)]
    if v:
        from v128 import VMOVE
        for op in {m[1] << 6 | r for m in VMOVE for r in range(8)}:
            d[op].update(b1=1, b0=0)
    row = {f: [tuple(d[r << 6 | c][f] for c in range(64)) for r in range(1024)] for f in PD_F}
    def classes(fs):                # the values of bits 5:0 that no output of fs tells apart
        key, code = {}, []
        pats = [sorted(set(row[f])) for f in fs]
        for c in range(64):
            code.append(key.setdefault(tuple(p[c] for ps in pats for p in ps), len(key)))
        return code, len(key)
    groups = (('c', [f for f in PD_F if f not in ('br', 'one')], 4), ('cb', ['br'], 2), ('co', ['one'], 3))
    word, pos, funcs, regs = [0] * 1024, 0, [], []
    for g, fs, w in groups:
        code, n = classes(fs)
        assert n <= 1 << w, (g, n)
        regs.append((g, w, code))
        for f in fs:
            pats = sorted(set(row[f]))
            first = [code.index(c) for c in range(n)]                  # a value of bits 5:0 for each code
            if f == 'one':                                             # the pattern itself: eight codes, eight bits
                ib = n
                num = {p: sum(p[first[c]] << c for c in range(n)) for p in pats}
                funcs.append((f, None, pos, ib, g, w))
            else:
                ib = max(1, (len(pats) - 1).bit_length())
                num = {p: i for i, p in enumerate(pats)}
                t = 0
                for p in pats:
                    for c in range(n):
                        t |= p[first[c]] << (num[p] << w | c)
                funcs.append((f, t, pos, ib, g, w))
            for r in range(1024):
                word[r] |= num[row[f][r]] << pos
            pos += ib
    assert pos == 36, pos                       # one RAMB36 with two ports (ap68080_predec.sv has the 36)
    with open(os.path.join(OUT, 'ap68080_predec%s.svh' % v), 'w') as f:
        f.write('// generated by tools/ucode.py (emit_predec) - do not edit\n')
        f.write('localparam int PW = %d;\n' % pos)
        f.write('typedef struct packed { %s} pcol_t;     // codes of bits 5:0 of the operation word\n' %
                ''.join('logic [%d:0] %s; ' % (w - 1, g) for g, w, _ in regs))
        f.write('function automatic pcol_t pcol(input logic [5:0] ea);    // (a case ends Quartus 20.1 with an internal error)\n')
        cols = [(g, i, sum((code[c] >> i & 1) << c for c in range(64))) for g, w, code in regs for i in range(w)]
        for g, i, t in cols:
            f.write("\tlocalparam logic [63:0] C_%s%d = 64'h%x;\n" % (g.upper(), i, t))
        for g, i, t in cols:
            f.write('\tpcol.%s[%d] = C_%s%d[ea];\n' % (g, i, g.upper(), i))
        f.write('endfunction\n')
        f.write('function automatic pdl_t ppat(input logic [PW-1:0] r, input pcol_t k);   // r: the word of bits 15:6\n')
        fld = {'b2': 'b[2]', 'b1': 'b[1]', 'b0': 'b[0]', 'l0h': 'l0[1]', 'l0l': 'l0[0]', 'l1h': 'l1[1]', 'l1l': 'l1[0]'}
        for n, t, p, ib, g, w in funcs:
            if t is not None:
                f.write("\tlocalparam logic [%d:0] T_%s = %d'h%x;\n" % ((1 << ib + w) - 1, n.upper(), 1 << ib + w, t))
        f.write("\tppat = '0;\n")
        for n, t, p, ib, g, w in funcs:
            if t is None:
                f.write('\tppat.%s = r[%d + 32\'(k.%s)];\n' % (fld.get(n, n), p, g))
            else:
                f.write('\tppat.%s = T_%s[{r[%d:%d], k.%s}];\n' % (fld.get(n, n), n.upper(), p + ib - 1, p, g))
        f.write('endfunction\n')
    with open(os.path.join(OUT, 'ap68080_predec%s_rom.svh' % v), 'w') as f:
        f.write('// generated by tools/ucode.py (emit_predec) - do not edit\n')
        for r in range(1024):
            f.write("rom[%d] = %d'h%x;\n" % (r, pos, word[r]))


# What a group of two needs to know about an instruction (ap68080_issue.sv), from the microcode: only routines of one uop that every
# operation of theirs can do in the ALU's one clock, with the selectors that the second slot has (ap68080_iuop.sv, S1).
PAIR_OPS = set('MOV ADD SUB CMP AND OR EOR NOT NEG NEGX CLR EXT EXTB SWAP BTST BCHG BCLR BSET SCC EA BCC DBCC ADDX SUBX'.split())
PAIR_SEL = {None, 'EA0', 'EA0R', 'EA1', 'EA1R', 'DX', 'DY', 'AX', 'AY', 'IMM', 'QUICK', 'MOVEQ', 'NPC', 'LD', 'OPW', 'ZERO'}
PAIR_LAST = {'MOVE.2', 'PEA.0'}      # two uops, whose second one may have the next instruction beside it (`lu`): the first one writes T0 and an address register at most
PAIR_F = ['ok', 's1', 'e0', 'y', 'ya', 'e1', 'x', 'xa', 'w0', 'wy', 'w1', 'wx', 'ag', 'sp', 'frd', 'cc', 'fwr', 'br', 'eop', 'v0', 'av', 'lu']


def emit_pair(ents):
    first = {}                      # address of a first uop -> operations
    for e in ents:
        u0 = ROUTINES[e.rt][0].f
        ks = [ENTRY[e.rt]]
        if u0['jc'] != 'NEVER':
            rn, k = u0['jt'].split('.')
            ks = [ENTRY[e.rt] + 1, ENTRY[rn] + int(k)]
        for k in ks:
            first.setdefault(k, set()).add(EOP.get(e.name))
    first[ENTRY['JSR_K']] = {'MOV'}  # (ap68080_dlane.sv)
    rows = {}
    for k in sorted(first):
        name, i, u = ROM[k]
        f = u.f
        lu = '%s.%d' % (name, i) in PAIR_LAST
        if lu:
            f = ROM[k + 1][2].f
        ops = first[k] if f['op'] == 'EOP' else {f['op'] or 'MOV'}
        used = [f['a'], f['b'], f['d'], f['agb'], f['agw']]
        if not (f['last'] and f['jc'] == 'NEVER' and ops <= PAIR_OPS and set(used[:3]) <= PAIR_SEL | ({'T0'} if lu else set()) and set(used[3:]) <= {None, 'AX', 'AY'} and
                f['ag'] in (None, 'PUSH', 'POP', 'ADDV', 'ADDC', 'VAL0', 'LEA0') and f['cond'] in (None, 'CC') and f['br'] != 'B' and
                not any(f[n] for n in ('mfc', 'lock', 'locke', 'wi', 'ser', 'noupd', 'loop', 'dyn', 'dynk', 'wide', 'const')) and (lu or not f['upd2'])) or name in ('ILLEGAL', 'TRAP', 'AM_GEN'):
            continue
        ea0 = 'EA0' in used or 'EA0R' in used or f['ag'] in ('ADDV', 'VAL0', 'LEA0') or f['dsel'] == 'NIMM' or (lu and name == 'MOVE')
        s1 = not lu and not (ops & {'BTST', 'BCHG', 'BCLR', 'BSET', 'SCC'}) and f['dsel'] != 'NIMM' and f['sxw'] is None
        r = dict(ok=not lu, lu=lu, s1=s1, e0=ea0, y='DY' in used or 'AY' in used, ya='AY' in used, e1='EA1' in used or 'EA1R' in used,
                 x='DX' in used or 'AX' in used, xa='AX' in used, w0=f['d'] == 'EA0', wy=f['d'] in ('DY', 'AY') or f['agw'] == 'AY',
                 w1=f['d'] == 'EA1', wx=f['d'] in ('DX', 'AX') or f['agw'] == 'AX', ag=f['ag'] is not None, sp=f['ag'] in ('PUSH', 'POP'),
                 frd=bool(ops & {'SCC', 'BCC', 'DBCC'}), cc=f['cond'] == 'CC' and f['br'] is not None, fwr=f['ccr'] is not None, br=f['br'] is not None, eop=f['op'] == 'EOP', v0=f['ag'] == 'VAL0', av=f['ag'] == 'ADDV')
        assert not (r['x'] and r['e1']) and not (r['y'] and r['e0']), name
        rows[k] = (''.join(str(int(r[n])) for n in PAIR_F), '%s.%d' % (name, i))
    with open(os.path.join(OUT, 'ap68080_pair.svh'), 'w') as f:
        f.write('// generated by tools/ucode.py - do not edit\n')
        f.write('// ok: one uop that may go in a group of two; s1: also in slot 1, whose ALU and I2 are smaller.  Its registers: of EA0 (e0), op[2:0] (y, ya: An), of EA1 (e1), op[11:9] (x, xa); w*: written.\n'
                '// ag: uses the address stage besides operands; sp: of the stack.  frd, fwr: reads (cc: by its condition), writes flags; eop: so may its operation.  v0, av: MOVEA, ADDA of EA0; lu: not ok, but its second and last uop may be in slot 0\n')
        f.write('typedef struct packed {\n\tlogic %s;\n} pairt_t;\n' % ', '.join(PAIR_F))
        f.write('function automatic pairt_t pair_tab(input logic [9:0] rt);\n\tcase (rt)\n')
        for k, (b, n) in rows.items():
            f.write("\t\t10'd%d: pair_tab = %d'b%s;  // %s\n" % (k, len(PAIR_F), b, n))
        f.write("\t\tdefault: pair_tab = '0;\n\tendcase\nendfunction\n")
    print('pairs: %d of %d first uops' % (len(rows), len(first)))


if __name__ == '__main__':
    emit()
