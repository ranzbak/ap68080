; SPDX-License-Identifier: GPL-2.0-or-later
; T087: a load behind stores that it overlaps, in every way.  Failure number: the turn; logged: load x 8 + store x 64 + gap, offset of the store, of the load, got, expected.
; Each store of 1, 2, 4 and W bytes (with a mask) and FMOVE.D in front of each load of these sizes, 0 to 6 dependent instructions between: 175 sequences (252 with W = 16), 4 rounds (5).
; The load lies anywhere from just in front of the store's bytes to just behind them, both anywhere in a line or over its end.  Sometimes an older
; store of W bytes overlaps them too, sometimes up to 5 stores to other lines fill the store buffer.  Rounds in turn: copyback, write-through.
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
SH	equ	CW+$8800
M	equ	CA+$20FC0		; 128 bytes are used, lines over 4 KB
SCR	equ	CA+$22200		; the stores that fill the buffer
	ifeq	W-8
KINDS	equ	5
ROUNDS	equ	4
	else
KINDS	equ	6
ROUNDS	equ	5
	endc
N	equ	KINDS*KINDS*7*ROUNDS	; a multiple of 35

lab	macro
sq\<SN>:
	endm
tabs	macro
	dc.w	sq\<SN>-seqtab
	endm
; \1 kind of the store, \2 of the load, \3 the gap
stl	macro
	cnop	0,16
	lab
SN	set	SN+1
	ifeq	\1-0
	move.b	d2,(a0)
	endc
	ifeq	\1-1
	move.w	d2,(a0)
	endc
	ifeq	\1-2
	move.l	d2,(a0)
	endc
	ifeq	\1-3
	w64	$05,ind+0,12,2		; STOREM e4,d2,(a0)
	endc
	ifeq	\1-4
	fmove.d	fp1,(a0)
	endc
	ifeq	\1-5
	storemask	v8,2,ind+0
	endc
	rept	\3
	add.l	d6,d6
	endr
	ifeq	\2-0
	move.b	(a1),d1
	endc
	ifeq	\2-1
	move.w	(a1),d1
	endc
	ifeq	\2-2
	move.l	(a1),d1
	endc
	ifeq	\2-3
	w64	$01,ind+1,0,13		; LOAD (a1),e5
	endc
	ifeq	\2-4
	fmove.d	(a1),fp2
	endc
	ifeq	\2-5
	vloadm	ind+1,v10,1
	endc
	jmp	(a6)
	endm
seqs	macro				; store, load
	stl	\1,\2,0
	stl	\1,\2,1
	stl	\1,\2,2
	stl	\1,\2,3
	stl	\1,\2,4
	stl	\1,\2,5
	stl	\1,\2,6
	endm
seqt	macro
	seqs	\1,0
	seqs	\1,1
	seqs	\1,2
	seqs	\1,3
	seqs	\1,4
	ifeq	W-16
	seqs	\1,5
	endc
	endm

	begin	CB
	lea	(M-CA).l,a0
	moveq	#192/4,d2
	bsr	fillm
	lea	(M-CA).l,a0
	lea	(SH).l,a1
	moveq	#192/4-1,d1
.c:	move.l	(a0)+,(a1)+
	dbra	d1,.c
	moveq	#0,d5
turn:	move.w	d5,d7
	move.l	d5,d0			; the sequence
	divu	#KINDS*KINDS*7,d0
	move.w	d0,d1
	swap	d0
	move.w	d0,(snum).l
	moveq	#0,d2
	and.w	#1,d1
	bne.s	.cb
	moveq	#$20,d2
.cb:	add.l	#WT,d2
	nop
	movec	d2,dtt0
	moveq	#0,d3
	move.w	d0,d3
	divu	#7,d3
	and.l	#$FFFF,d3
	divu	#KINDS,d3		; store; load in the upper word
	lea	CW+size,a5
	moveq	#0,d2
	move.b	(a5,d3.w),d2		; bytes of the store
	moveq	#-1,d0			; of STOREM and STOREMASK, every other time, only some
	cmp.w	#3,d3
	beq.s	.hm
	cmp.w	#5,d3
	bne.s	.nm
.hm:	tst.l	(seed).l
	bmi.s	.nm
	move.l	(seed).l,d0
	lsr.l	#8,d0
.nm:	move.l	d0,(mask).l
	swap	d3
	moveq	#0,d4
	move.b	(a5,d3.w),d4		; ... of the load
	move.l	d4,(llen).l
; new values
	lea	(EXP).l,a0
	move.l	d2,d3
	moveq	#8,d2
	bsr	fillm
	move.l	d3,d2
; the store's offset: 16 to 79; the load's: that - d4 to that + d2
	move.l	(seed).l,d0
	rndd0
	move.l	d0,(seed).l
	moveq	#63,d3
	and.l	d0,d3
	btst	#8,d0
	beq.s	.o
	and.w	#15,d3			; every other one around the line's end
	add.w	#40,d3
.o:	add.w	#16,d3			; d3: the store
	move.l	d0,d6
	lsr.l	#8,d6
	lsr.l	#4,d6
	and.l	#$FFF,d6
	move.w	d2,d1
	add.w	d4,d1
	addq.w	#1,d1
	divu	d1,d6
	swap	d6
	ext.l	d6
	add.l	d3,d6
	sub.l	d4,d6			; d6: the load
	movem.l	d3/d6,-(sp)
	lea	(M).l,a0
	lea	(a0,d6.l),a1
; the older store
	move.l	a0,a2
	btst	#28,d0
	beq.s	.n
	move.l	d0,d1
	rol.l	#4,d1
	and.l	#7,d1
	add.l	d6,d1
	subq.l	#4,d1
	lea	(a2,d1.l),a2
	lea	(SH).l,a4
	add.l	d1,a4
	lea	(EXP+16).l,a3
	moveq	#W-1,d1
.k:	move.b	(a3)+,(a4)+
	dbra	d1,.k
	moveq	#1,d1
	move.l	d1,a3
	bra.s	.n1
.n:	sub.l	a3,a3
.n1:	add.l	d3,a0
; the copy, the expected bytes
	lea	(SH).l,a4
	add.l	d3,a4
	lea	(EXP).l,a5
	move.l	d2,d1
	move.l	(mask).l,d0		; the first byte's bit on top
	cmp.w	#16,d2
	beq.s	.p2
	lsl.l	#8,d0
.p2:	swap	d0
.p:	add.l	d0,d0
	bcc.s	.p1
	move.b	(a5),(a4)
.p1:	addq.l	#1,a5
	addq.l	#1,a4
	subq.l	#1,d1
	bne.s	.p
	lea	(SH).l,a4
	add.l	d6,a4
	lea	(EXP+32).l,a5
	move.l	d4,d1
.q:	move.b	(a4)+,(a5)+
	subq.l	#1,d1
	bne.s	.q
; registers
	w64	$01,absl,0,12
	dc.l	EXP
	fmove.d	(EXP).l,fp1
	ifeq	W-16
	vloadm	absl,v8,1,EXP
	endc
	loadq	9,absl
	dc.l	EXP+16
	moveq	#0,d3			; the value of b, w, l: its first bytes
	move.l	(EXP).l,d6
	cmp.w	#4,d2
	bcc.s	.v
	rol.l	#8,d6
	cmp.w	#1,d2
	beq.s	.v
	rol.l	#8,d6
.v:	cmp.w	#8,d2
	bcs.s	.v2
	move.l	(mask).l,d6
.v2:	move.l	d6,d2
	moveq	#0,d1
	moveq	#1,d6
	lea	seqtab(pc),a5
	moveq	#0,d3
	move.w	(snum).l,d3
	add.l	d3,d3
	add.w	(a5,d3.l),a5
	lsr.l	#1,d3
	divu	#7,d3
	and.l	#$FFFF,d3
	divu	#KINDS,d3
	swap	d3			; the load
	move.w	d3,(knum).l
	lea	back(pc),a6
	lea	(SCR).l,a4
	move.l	(seed).l,d4		; 0 to 5 stores in front
	lsr.l	#8,d4
	and.l	#$FFFF,d4
	divu	#6,d4
	swap	d4
	ext.l	d4
	muls.w	#-6,d4
	add.l	#fend,d4
	move.l	a3,d3
	move.w	(M+20).l,d0		; (the lines are here)
	move.w	(M+84).l,d0
	nop
	tst.l	d3
	beq.s	.no
	storeq	9,ind+2
.no:	move.l	d4,a3
	jmp	(a3)
	storeq	9,dis+4,0
	storeq	9,dis+4,68
	storeq	9,dis+4,136
	storeq	9,dis+4,204
	storeq	9,dis+4,272
fend:	jmp	(a5)

back:	lea	(RES).l,a2
	move.w	(knum).l,d3
	subq.w	#3,d3
	beq	.q
	subq.w	#1,d3
	beq	.f
	subq.w	#1,d3
	beq	.v
	moveq	#4,d0			; b, w, l: to the left
	sub.l	(llen).l,d0
	lsl.l	#3,d0
	lsl.l	d0,d1
	move.l	d1,(a2)
	bra	.cmp
.q:	w64	$04,ind+2,13,0
	bra	.cmp
.f:	fmove.d	fp2,(a2)
	bra	.cmp
.v:
	ifeq	W-16
	vstorem	v10,1,ind+2
	endc
.cmp:	lea	(EXP+32).l,a3
	move.l	(llen).l,d1
	movem.l	(sp)+,d3/d6
.b:	cmpm.b	(a2)+,(a3)+
	bne	bad
	subq.l	#1,d1
	bne.s	.b
; the 32 bytes around the store, and now and then everything in memory
	lea	(M-16).l,a0
	lea	(SH-16).l,a1
	moveq	#-4,d0
	and.l	d3,d0
	add.l	d0,a0
	add.l	d0,a1
	moveq	#8+W/8-1,d2
.r:	move.l	(a0)+,d0
	move.l	(a1)+,d1
	cmp.l	d0,d1
	bne	bad2
	dbra	d2,.r
	addq.l	#1,d5
	move.l	d5,d0
	divu	#35,d0
	swap	d0
	tst.w	d0
	bne	turn
	nop
	cpusha	dc
	lea	(M-CA).l,a0
	lea	(SH).l,a1
	moveq	#192/4-1,d2
.m:	move.l	(a0)+,d0
	move.l	(a1)+,d1
	cmp.l	d0,d1
	bne	bad2
	dbra	d2,.m
	cmp.l	#N,d5
	bne	turn
	bra	pass
bad2:	move.l	a0,(LOGREG).l
	move.l	d0,(LOGREG).l
	move.l	d1,(LOGREG).l
	bra.s	bad3
bad:	move.l	(RES).l,(LOGREG).l
	move.l	(RES+4).l,(LOGREG).l
	move.l	(EXP+32).l,(LOGREG).l
	move.l	(EXP+36).l,(LOGREG).l
bad3:	moveq	#0,d0
	move.w	(snum).l,d0
	divu	#7,d0
	moveq	#0,d1
	move.w	d0,d1
	divu	#KINDS,d1		; store
	moveq	#0,d2
	move.w	d1,d2
	lsl.l	#3,d2
	swap	d1
	add.w	d1,d2
	lsl.l	#3,d2
	swap	d0
	add.w	d0,d2
	move.l	d2,(LOGREG).l		; 64 x store + 8 x load + gap
	move.l	d3,(LOGREG).l
	move.l	d6,(LOGREG).l
	bra	fail
	cnop	0,4
llen:	dc.l	0
mask:	dc.l	0
snum:	dc.w	0
knum:	dc.w	0
size:	dc.b	1,2,4,8,8,16
	cnop	0,4
; the sequences, and where each begins
SN	set	0
	seqt	0
	seqt	1
	seqt	2
	seqt	3
	seqt	4
	ifeq	W-16
	seqt	5
	endc
seqtab:
SN	set	0
	rept	KINDS*KINDS*7
	tabs
SN	set	SN+1
	endr
