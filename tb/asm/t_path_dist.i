; SPDX-License-Identifier: GPL-2.0-or-later
; T087: a store right behind the step that makes its data.  Failure number: the sequence; logged: gap and filler, 4 x producer + store, got, expected.
; 8 producers (9 with W = 16), 4 stores, 0 to 6 clocks between, filled with integer or AMMX instructions: each runs with NOPs between first, then without,
; and must store the same.  The register had another value in front of the producer and gets another one right behind the store; in the last four of the 16
; forms a taken branch in front of the store, predicted wrong the first time, has a path that writes the register and the place.
; tb/tools/path_met.py counts the distances that really came, from the commits (+commits).
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
D	equ	CA+$21000
	ifeq	W-8
PRODS	equ	8
	else
PRODS	equ	9
	endc
NG	equ	16
NS	equ	PRODS*4*NG
; operands: 8, 9 (e0, e1), memory at (a2); the result: 12 (e4), or 21, the second register of a pair
prod	macro
	ifeq	\1-0
	op3	$11,vaddw,8,9,12
	endc
	ifeq	\1-1
	op3	$18,vmul88,8,9,12
	endc
	ifeq	\1-2
	op3	$29,bsel,8,9,12
	endc
	ifeq	\1-3
	loadq	12,ind+2
	endc
	ifeq	\1-4
	op3	$13,vsubw,ind+2,9,12
	endc
	ifeq	\1-5
	op3	$18,vmul88,dis+2,9,12,3
	endc
	ifeq	W-8
	ifeq	\1-6
	w64	$1D,8,9,20		; BFLYW e0,e1,e12:e13; the store takes the second
	endc
	ifeq	\1-7
	w64	$01,2,0,12		; LOAD d2,e4, d2 from the integer side right in front
	endc
	else
	ifeq	\1-6
	mergeb	8,9,20
	endc
	ifeq	\1-7
	splatw	2,12			; d2 from the integer side right in front
	endc
	ifeq	\1-8
	splatb	22,12			; d22, a register of the wide file, made right in front
	endc
	endc
	endm
form	macro				; producer, store
	ifeq	\1-6
fr	set	21
	else
fr	set	12
	endc
	ifeq	\2-0
	storeq	fr,ind+0
	endc
	ifeq	W-8
	ifeq	\2-1
	w64	$05,inc+0,fr,10		; STOREM
	endc
	ifeq	\2-2
	w64	$06,ind+0,fr,11		; PACKUSWB
	endc
	ifeq	\2-3
	w64	$07,ind+0,10,fr		; PACK3216, the new one second
	endc
	else
	ifeq	\2-1
	storemask fr,4,inc+0
	endc
	ifeq	\2-2
	packuswb fr,11,ind+0
	endc
	ifeq	\2-3
	packpix	10,fr,ind+0
	endc
	endc
	endm
late	macro				; what a producer needs from the instruction in front of it
	ifeq	\1-7
	move.l	d3,d2
	endc
	ifeq	\1-8
	w64	$10,23,23,22
	endc
	endm
fillr	macro				; kind, clocks
	rept	\2
	ifeq	\1
	add.l	d6,d6
	else
	op3	$11,vaddw,14,15,15
	endc
	endr
	endm
; \1 producer, \2 store, \3 gap, \4 filler, \5 a wrong path
one	macro
	cnop	0,16
	lab
	jsr	SLOW
	lea	(D).l,a0
	nop
	late	\1
	prod	\1
	fillr	\4,\3
	ifne	\5
	cmp.l	d3,d3
	beq	.t\@
	op3	$0A,veor,12,10,12
	op3	$0A,veor,21,10,21
	storeq	12,dis+0,8
	op3	$11,vaddw,12,12,12
	storeq	12,ind+0
	nop
	endc
.t\@:	form	\1,\2
	op3	$0A,veor,12,10,12
	op3	$0A,veor,20,10,20
	op3	$0A,veor,21,10,21
	jmp	(a6)
	endm
lab	macro
sq\<SN>:
SN	set	SN+1
	endm
tabs	macro
	dc.l	sq\<SN>
	endm
slow	macro
	cnop	0,16
SLOW	set	*
	lea	(D+64).l,a0		; slowly
	nop
	late	\1
	nop
	prod	\1
	nop
	nop
	form	\1,\2
	nop
	nop
	jmp	regs
	endm
gaps	macro				; producer, store
	slow	\1,\2
	one	\1,\2,0,0,0
	one	\1,\2,1,0,0
	one	\1,\2,2,0,0
	one	\1,\2,3,0,0
	one	\1,\2,4,0,0
	one	\1,\2,5,0,0
	one	\1,\2,6,0,0
	one	\1,\2,1,1,0
	one	\1,\2,2,1,0
	one	\1,\2,3,1,0
	one	\1,\2,4,1,0
	one	\1,\2,5,1,0
	one	\1,\2,0,0,1
	one	\1,\2,1,0,1
	one	\1,\2,2,0,1
	one	\1,\2,3,1,1
	endm
prods	macro
	gaps	\1,0
	gaps	\1,1
	gaps	\1,2
	gaps	\1,3
	endm

	begin	CB
	moveq	#1,d6
round:	moveq	#0,d5
turn:	move.w	d5,d7
	lea	(EXP).l,a0
	moveq	#16,d2
	bsr	fillm
	lea	(D).l,a0		; the two places begin with the same bytes
	lea	(D+64).l,a1
	moveq	#5,d2
	move.l	(EXP+60).l,d1
.i:	move.l	d1,(a0)+
	move.l	d1,(a1)+
	dbra	d2,.i
	bsr	regs
	lea	back(pc),a6
	lea	CW+seqtab,a5
	move.l	(a5,d5.w*4),a5
	jmp	(a5)
; the registers as they are at a sequence's start
regs:
	loadq	8,absl
	dc.l	EXP+0
	loadq	10,absl
	dc.l	EXP+5
	loadq	11,absl
	dc.l	EXP+11
	loadq	12,absl
	dc.l	EXP+19
	loadq	14,absl
	dc.l	EXP+21
	loadq	15,absl
	dc.l	EXP+23
	loadq	20,absl
	dc.l	EXP+25
	loadq	21,absl
	dc.l	EXP+27
	loadq	9,absl
	dc.l	EXP+W
	move.l	(EXP+4).l,d3
	move.l	d6,d2
	move.l	(EXP+8).l,d4		; (the mask of STOREMask)
	lsl.l	#3,d4
	w64	$01,3,0,23
	lea	(EXP+16).l,a2
	nop
	rts

back:	lea	(D).l,a0
	lea	(D+64).l,a1
	moveq	#5,d2
.c:	move.l	(a0)+,d0
	move.l	(a1)+,d1
	cmp.l	d0,d1
	bne	bad
	dbra	d2,.c
	addq.l	#1,d5
	cmp.w	#NS,d5
	bne	turn
	subq.w	#1,(rounds).l
	bne	round
	bra	pass
bad:	move.l	d5,d2
	divu	#NG,d2
	move.l	d2,(LOGREG).l
	move.l	d0,(LOGREG).l
	move.l	d1,(LOGREG).l
	bra	fail
rounds:	dc.w	2
	org	$10000
SN	set	0
	prods	0
	prods	1
	prods	2
	prods	3
	prods	4
	prods	5
	prods	6
	prods	7
	ifeq	W-16
	prods	8
	endc
	cnop	0,4
seqtab:
SN	set	0
	rept	NS
	tabs
SN	set	SN+1
	endr
