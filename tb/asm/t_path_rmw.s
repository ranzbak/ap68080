; SPDX-License-Identifier: GPL-2.0-or-later
; T087: every kind of instruction that reads and writes memory in one access, over a line's end, with the lines in every state (t_path_state.i): one of NI instructions,
; 5 offsets, 11 states, all combinations; the pair of lines (one ends 16 KB, one 4 KB) and the mode (copyback, write-through) by chance, +cap=<n> gives others.
; Expected is what the same instruction does to the same bytes in the middle of a line.  The second operand (CAS2, -(An) of ADDX, MOVE) lies around the end of the line behind.
; Failure number: the turn + 1; logged: which of d0-d5, flags, a0, a4 (0 to 8) or $10, $20 (first, second operand in the cache), $11, $21 (in memory), the instruction, offset, state, got, expected.
W	equ	8
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
TAG	equ	$4000
NI	equ	43			; instructions, a prime above 11
N	equ	NI*55
SH	equ	CW+$8800		; 256 bytes for each pair of lines: 32 in front of them, 128, 96 behind
SCR	equ	CW+$9000		; the operands in the middle of a line, and 64 behind it
REF	equ	CW+$9100		; d0-d6, a0, a4 afterwards
GOT	equ	CW+$9140

; four long words from a2 to a3
win	macro
	move.l	(a2)+,(a3)+
	move.l	(a2)+,(a3)+
	move.l	(a2)+,(a3)+
	move.l	(a2)+,(a3)+
	endm
; \1 the instruction, \2 flags count (2: Z in front of it too), \3 bytes that -(An) takes off first
i	macro
	cnop	0,8
i\<NOPS>:
	ifnb	\3
	lea	\3(a0),a0
	lea	\3(a4),a4
	endc
	ifeq	\2-2
	move	d6,ccr
	endc
	\1
	ifeq	\2
	moveq	#0,d6
	else
	move	ccr,d6
	endc
	jmp	(a6)
NOPS	set	NOPS+1
	endm

	begin	CB
	lea	bases(pc),a5
	lea	(SH).l,a1
	moveq	#3,d5
.c:	move.l	(a5)+,a0
	sub.l	#CA+32,a0
	moveq	#256/4,d2
	bsr	fillm
	lea	-256(a0),a0
	moveq	#256/4-1,d1
.d:	move.l	(a0)+,(a1)+
	dbra	d1,.d
	dbra	d5,.c
	clr.l	(turnn).l

turn:	move.l	(seed).l,d0
	rndd0
	move.l	d0,(seed).l
	move.l	#CB,d1
	btst	#20,d0
	beq.s	.cb
	move.l	#WT,d1
.cb:	movec	d1,dtt0			; (all lines are pushed)
	moveq	#3,d1
	and.l	d0,d1
	lea	CW+bases,a5
	move.l	(a5,d1.w*4),a1
	lsl.l	#8,d1
	lea	(SH+32).l,a6
	add.l	d1,a6			; the copy of line A
	move.l	(turnn).l,d2
	divu	#5,d2
	swap	d2
	lea	CW+offs,a5
	moveq	#0,d4
	move.b	(a5,d2.w),d4
	lea	(a1,d4.l),a0		; the operand
	lsr.l	#8,d0
	moveq	#7,d5
	and.l	d0,d5
	add.l	#96+28,d5
	lea	(a1,d5.l),a4		; the second one
	move.l	a0,(pa).l
	move.l	a4,(pb).l
	moveq	#3,d1			; as far from a multiple of 4 as it is in the lines
	and.l	d4,d1
	sub.l	d1,d4
	add.l	#SCR+4,d1
	move.l	d1,(ra).l
	lea	-4(a6,d4.l),a2
	move.l	a2,(ca).l
	lea	(SCR).l,a3
	win
	moveq	#3,d1
	and.l	d5,d1
	sub.l	d1,d5
	add.l	#SCR+68,d1
	move.l	d1,(rb).l
	lea	-4(a6,d5.l),a2
	move.l	a2,(cb).l
	lea	(SCR+64).l,a3
	win
; the instruction, the state
	move.l	(turnn).l,d0
	divu	#NI,d0
	swap	d0
	lea	CW+itab,a5
	moveq	#0,d1
	move.w	(a5,d0.w*2),d1
	add.l	d1,a5
	move.l	(turnn).l,d0
	divu	#11,d0
	swap	d0
	lea	CW+states,a2
	move.w	(a2,d0.w*2),d1
	ext.l	d1
	add.l	d1,a2
	move.l	a2,(st).l
; what the registers hold
	move.l	(seed).l,d0
	lsr.l	#3,d0
	move.w	d0,d6
	and.w	#$1F,d6
	mulu.l	#$41C64E6D,d0
	move.l	d0,d1
	mulu.l	#$2C9277B5,d1
	addq.l	#7,d1
	move.l	(ra).l,a0
	move.l	(rb).l,a4
	move.l	(a0),d2
	move.l	(a4),d3
	move.l	d2,d4
	swap	d4
	move.l	d3,d5
	swap	d5
	movem.l	d0-d6,(regs).l
	lea	.ref(pc),a6
	move	d6,ccr
	jmp	(a5)
.ref:	sub.l	(ra).l,a0
	sub.l	(rb).l,a4
	movem.l	d0-d6/a0/a4,(REF).l
	move.l	(pa).l,a0
	move.l	(pb).l,a4
	lea	64(a1),a2
	lea	TAG(a1),a3
	lea	.got(pc),a6
	movem.l	(regs).l,d0-d6
	nop
	move	d6,ccr			; (the states leave X)
	move.l	(st).l,-(sp)
	rts
.got:	sub.l	(pa).l,a0
	sub.l	(pb).l,a4
	movem.l	d0-d6/a0/a4,(GOT).l
; compare
	lea	(GOT).l,a2
	lea	(REF).l,a3
	moveq	#0,d2
.r:	move.l	(a2)+,d0
	move.l	(a3)+,d1
	cmp.l	d1,d0
	bne	bad
	addq.l	#1,d2
	cmp.l	#9,d2
	bne.s	.r
	moveq	#$10,d2
	move.l	(pa).l,a2
	lea	(SCR).l,a3
	bsr	cmpw
	moveq	#$20,d2
	move.l	(pb).l,a2
	lea	(SCR+64).l,a3
	bsr	cmpw
	move.l	a1,a3
	moveq	#11,d0
.q:	cpushl	dc,(a3)
	lea	16(a3),a3
	dbra	d0,.q
	nop
	moveq	#$11,d2
	move.l	(pa).l,a2
	sub.l	#CA,a2
	lea	(SCR).l,a3
	bsr	cmpw
	moveq	#$21,d2
	move.l	(pb).l,a2
	sub.l	#CA,a2
	lea	(SCR+64).l,a3
	bsr	cmpw
	lea	(SCR).l,a2		; the copy
	move.l	(ca).l,a3
	win
	lea	(SCR+64).l,a2
	move.l	(cb).l,a3
	win
	addq.l	#1,(turnn).l
	cmp.l	#N,(turnn).l
	bne	turn
	bra	pass
; the four long words around it
cmpw:	move.l	a2,d0
	and.w	#-4,d0
	move.l	d0,a2
	subq.l	#4,a2
	rept	4
	move.l	(a2)+,d0
	move.l	(a3)+,d1
	cmp.l	d1,d0
	bne.s	bad
	endr
	rts
bad:	move.l	d2,(LOGREG).l
	move.l	(turnn).l,d7
	move.l	d7,d3
	divu	#NI,d3
	swap	d3
	move.l	d3,(LOGREG).l
	move.l	d7,d3
	divu	#5,d3
	swap	d3
	move.l	d3,(LOGREG).l
	move.l	d7,d3
	divu	#11,d3
	swap	d3
	move.l	d3,(LOGREG).l
	move.l	d0,(LOGREG).l
	move.l	d1,(LOGREG).l
	addq.l	#1,d7
	bra	fail
	cnop	0,4
	include	"t_path_state.i"
offs:	dc.b	63,61,62,63,60
	cnop	0,4
bases:	dc.l	CA+$20000,CA+$20100+64,CA+$20FC0,CA+$23FC0
turnn:	dc.l	0
ra:	dc.l	0			; the operands in the middle of a line
rb:	dc.l	0
pa:	dc.l	0
pb:	dc.l	0
ca:	dc.l	0
cb:	dc.l	0
st:	dc.l	0
regs:	ds.l	7
; d0, d1 anything; d2, d3 the operands, d4, d5 their first words
ent	macro
	dc.w	i\<NOPS>-itab
NOPS	set	NOPS+1
	endm
NOPS	set	0
itab:
	rept	NI
	ent
	endr
NOPS	set	0
	i	<add.w d1,(a0)>,1
	i	<sub.w d1,(a0)+>,1
	i	<and.w d1,(a0)>,1
	i	<or.w d1,-(a0)>,1,2
	i	<eor.w d1,(a0)>,1
	i	<addi.w #$7234,(a0)>,1
	i	<addq.w #3,(a0)+>,1
	i	<neg.w (a0)>,1
	i	<negx.w (a0)>,2
	i	<not.w (a0)>,1
	i	<asl.w (a0)>,1
	i	<roxr.w (a0)+>,1
	i	<lsr.w -(a0)>,1,2
	i	<rol.w (a0)>,1
	i	<addx.w -(a4),-(a0)>,2,2
	i	<add.l d1,(a0)>,1
	i	<sub.l d1,(a0)+>,1
	i	<and.l d1,-(a0)>,1,4
	i	<or.l d1,(a0)>,1
	i	<eor.l d1,(a0)>,1
	i	<subi.l #$12345678,(a0)>,1
	i	<subq.l #5,(a0)>,1
	i	<neg.l (a0)>,1
	i	<negx.l (a0)>,2
	i	<not.l (a0)+>,1
	i	<addx.l -(a4),-(a0)>,2,4
	i	<subx.l -(a4),-(a0)>,2,4
	i	<cas.w d4,d0,(a0)>,1
	i	<cas.w d1,d0,(a0)+>,1
	i	<cas.l d2,d0,(a0)>,1
	i	<cas.l d1,d0,(a0)>,1
	i	<cas2.l d2:d3,d0:d1,(a0):(a4)>,1
	i	<cas2.l d2:d1,d0:d3,(a0):(a4)>,1
	i	<cas2.w d4:d5,d0:d1,(a0):(a4)>,1
	i	<bfins d1,(a0){5:32}>,1
	i	<bfset (a0){3:30}>,1
	i	<bfclr (a0){12:25}>,1
	i	<bfchg (a0){7:10}>,1
	i	<movep.l d1,0(a0)>,0
	i	<movep.l 1(a0),d1>,0
	i	<move.l (a4)+,(a0)+>,1
	i	<tas (a0)>,1
	i	<dc.w $06D0,$1234>,1	; ADDIW.L #$1234,(a0)
	ifne	NOPS-NI
	fail	NI is not the number of instructions
	endc
