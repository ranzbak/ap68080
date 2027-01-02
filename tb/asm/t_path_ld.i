; SPDX-License-Identifier: GPL-2.0-or-later
; T087: loads of W bytes at every offset of a line, with the lines in every state.  Failure number: the turn; logged: state, offset, got, expected.
; Turn n: offset n mod 64, state n mod 11, instruction n mod 7, so each offset meets each state, each state each instruction.
; The line A holds the first byte, B is the next one.  The states:
;  0 none here  1 A, and the line 16 KB in front of B  2 B  3 both, and that one  4 both, and lines of other tags in front of and between them  5 A, B on its way  6 B, A on its way (its far end first)
;  7 A on its way (its first bytes first)  8 both sets full of other tags  9 both, then A's set filled up behind them  10 both on their way
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
TAG	equ	$4000
N	equ	64*11

	begin	CB
	lea	bases(pc),a5		; every pair of lines, and those with the same sets
	moveq	#3,d5
.b:	moveq	#4,d6
	move.l	(a5)+,a0
	sub.l	#CA,a0
.t:	moveq	#128/4,d2
	bsr	fillm
	lea	TAG-128(a0),a0
	dbra	d6,.t
	dbra	d5,.b
	immq	9,0,0,0,0
	immq	10,$0100,$0100,$0100,$0100
	immq	11,-1,-1,-1,-1
	moveq	#-24,d6			; an index
	moveq	#0,d5			; the turn

turn:	move.w	d5,d7
	move.l	d5,d0
	lsr.l	#6,d0
	add.w	(CAP).l,d0
	and.w	#3,d0
	lea	CW+bases,a5
	move.l	(a5,d0.w*4),a1		; line A
	moveq	#63,d4
	and.l	d5,d4
	lea	(a1,d4.l),a0		; the operand
	lea	64(a1),a2		; line B
; what is there, byte by byte, before the lines are thrown out
	move.l	a0,a3
	sub.l	#CA-CW,a3
	lea	(EXP).l,a4
	moveq	#W-1,d1
.e:	move.b	(a3)+,(a4)+
	dbra	d1,.e
	moveq	#4,d1
	move.l	a1,a3
	move.l	a2,a4
.i:	cinvl	dc,(a3)
	cinvl	dc,(a4)
	lea	TAG(a3),a3
	lea	TAG(a4),a4
	dbra	d1,.i
	move.l	#$55555555,(RES).l
	move.l	d5,d0
	divu	#7,d0
	swap	d0
	lea	ops(pc),a5
	add.w	(a5,d0.w*2),a5
	move.l	d5,d0
	divu	#11,d0
	swap	d0
	lea	states(pc),a4
	add.w	(a4,d0.w*2),a4
	lea	TAG(a1),a3
	move.l	a0,d3
	nop
	jmp	(a4)

s1:	tst.l	64-TAG(a1)
	tst.l	(a1)
	bra.s	s0
s2:	tst.l	(a2)
	bra.s	s0
s4:	tst.l	(a3)
	tst.l	64+TAG(a3)
s3:	tst.l	64-TAG(a1)
	tst.l	(a1)
	tst.l	(a2)
	bra.s	s0
s8:	bsr.s	full
	bra.s	s0
s9:	tst.l	(a1)
	tst.l	(a2)
	tst.l	(a3)
	tst.l	TAG(a3)
s0:	nop
	jmp	(a5)
s5:	tst.l	(a1)
	nop
	tst.b	63(a2)
	jmp	(a5)
s6:	tst.l	(a2)
	nop
	tst.b	63(a1)
	jmp	(a5)
s7:	nop
	tst.b	(a1)
	jmp	(a5)
s10:	nop
	tst.b	(a1)
	tst.b	(a2)
	jmp	(a5)
full:	moveq	#3,d1
.f:	tst.l	(a3)
	tst.l	64(a3)
	lea	TAG(a3),a3
	dbra	d1,.f
	rts
states:	dc.w	s0-states,s1-states,s2-states,s3-states,s4-states,s5-states,s6-states,s7-states,s8-states,s9-states,s10-states
ops:	dc.w	o0-ops,o1-ops,o2-ops,o3-ops,o4-ops,o5-ops,o6-ops

	cnop	0,16
o0:	loadq	8,ind+0			; LOAD
	bra	got
o1:	op3	$10,vaddb,inc+0,9,24		; PADDB (a0)+, 0
	storeq	24,dis+7,RES-STK
	add.l	#W,d3
	bra	got2
o2:	lea	W(a0),a0
	op3	$18,vmul88,dec+0,10,8		; PMUL88 -(a0), 1.0
	bra	got
o3:	lea	-100(a0),a0
	sub.l	#100,d3
	op3	$29,bsel,dis+0,11,8,100	; BSEL 100(a0), all ones
	bra	got
	ifeq	W-8
o4:	fmove.d	(a0)+,fp0
	addq.l	#8,d3
	fmove.d	fp0,(RES).l
	bra	got2
o5:	loadq	2,idx+0,$6818		; LOAD 24(a0,d6.l),d2, and used by the integer side
	move.l	d2,d1
	storeq	2,dis+7,RES-STK
	cmp.l	(RES+4).l,d1
	bne	bad
	bra	got2
o6:	op3	$1D,vaddw,ind+0,9,12		; BFLYW (a0), 0: a and -a
	storeq	12,dis+7,RES-STK
	op3	$11,vaddw,12,13,13		; (0)
	storeq	13,dis+7,RES-STK+16
	tst.l	(RES+16).l
	bne	bad
	tst.l	(RES+20).l
	bne	bad
	bra	got2
	else
o4:	vaddusb	ind+0,9,8		; VADDus.B
	bra	got
o5:	veor	idx+0,9,8,$6818	; VEOR 24(a0,d6.l)
	bra	got
o6:	unpackbusw	ind+0,12		; UNPACKBUSW (a0), d:d+1, and PACKUSWB back (order: d, then b)
	packuswb	13,12,8
	bra	got
	endc
got:	storeq	8,dis+7,RES-STK
got2:	cmp.l	a0,d3
	bne	bad
	movem.l	(EXP).l,d0-d3
	cmp.l	(RES).l,d0
	bne	bad
	cmp.l	(RES+4).l,d1
	bne	bad
	ifeq	W-16
	cmp.l	(RES+8).l,d2
	bne	bad
	cmp.l	(RES+12).l,d3
	bne	bad
	endc
	addq.l	#1,d5
	cmp.l	#N,d5
	bne	turn
	bra	pass
bad:	move.l	d5,d0
	divu	#11,d0
	move.l	d0,(LOGREG).l
	move.l	d4,(LOGREG).l
	lea	(RES).l,a0
	lea	(EXP).l,a1
	moveq	#W/4-1,d1
.l:	move.l	(a0)+,(LOGREG).l
	move.l	(a1)+,(LOGREG).l
	dbra	d1,.l
	bra	fail
	cnop	0,4
bases:	dc.l	CA+$20000,CA+$20040,CA+$20FC0,CA+$23FC0	; an even and an odd set first; over 4 KB; over the end of a way (16 KB)
