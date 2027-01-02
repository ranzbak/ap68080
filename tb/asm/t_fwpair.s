; SPDX-License-Identifier: GPL-2.0-or-later
; T087 (LSW=16): a load of 8 bytes whose halves come from two stores, or from a store and the cache, and the wait for stores that are too near.
; Part 1, 400 turns of 3 rounds: one to three stores (MOVE.B, .W, .L, FMOVE.D, STORE), gaps of 0 to 3 clocks between them, 0 to 7 clocks, then FMOVE.D, LOAD or MOVE.L.  Three of four turns have whole
; halves only, in any order, also the same half twice; the others anything that lies within 7 bytes.  The operand anywhere in a line or over its end; every fourth turn over the end, with a MOVE.L to the next line's start as the last store.  Copyback; write-through, then the unit behind the cache
; (EXT_WRITER) writes beside the operand at some clock.  Before some rounds the lines are thrown out.  The second and third round are those with a load that has been too near.
; Part 2, 150 turns: one half is stored, the read of the other ends in a bus error: one fault, its address, the right value after RTE.
; Part 3, with LSW=16 and two pipes: the clocks of a store pair or a wide store and the load behind it, not above the limits in `lim`.
; Failure: 1 the loaded value	2 memory	3 a fault too many or too few	4 its address	5 the value after it	100 + row: clocks.  Logged: turn, store/load words.
W	equ	8
VEC_AE	equ	h_ae
VEC_IRQ	equ	unexp
	include	"t_path.i"
SH	equ	CW+$8800
M	equ	CA+$20FC0
COD	equ	CW+$9000
DAT	equ	EXP			; 3 x 8 bytes: what the stores write
LOADS	equ	EXP+32			; what the load must give
CLOCK	equ	$F2AC
TURNS	equ	400
ERRS	equ	150

	begin	CB
	moveq	#0,d5
turn:	move.w	d5,d0
	and.w	#1,d0
	lsl.w	#5,d0
	ext.l	d0
	add.l	#WT,d0
	nop
	movec	d0,dtt0
	cinva	dc
	bsr	newmem
; the sequence
	bsr	rnd
	moveq	#63,d3
	and.l	d0,d3
	btst	#8,d0
	beq.s	.o
	and.w	#15,d3
	add.w	#40,d3
.o:	add.w	#24,d3			; d3: the load, 24 to 87
	moveq	#6,d1
	and.l	d5,d1
	subq.w	#6,d1
	bne.s	.x1
	moveq	#0,d3			; every fourth turn: over the line's end, 57 to 63, and the last store is a MOVE.L to the next line's start
	move.w	d0,d3
	divu	#7,d3
	swap	d3
	ext.l	d3
	add.w	#57,d3
.x1:
	move.w	d3,(ldo).l
	lea	(COD).l,a0
	lea	(todo).l,a1
	bsr	rnd
	move.l	d0,d4			; d4: this turn's choices
	moveq	#3,d2
	and.l	d4,d2
	bne.s	.n
	moveq	#2,d2
.n:	subq.w	#1,d2			; stores - 1
	moveq	#0,d6			; the store's number
.s:	bsr	rnd
	tst.w	d2
	bne.s	.x2
	moveq	#6,d1
	and.l	d5,d1
	subq.w	#6,d1
	bne.s	.x2
	moveq	#2,d1
	moveq	#64,d7
	bra.s	.put
.x2:	btst	#4,d4
	bne.s	.half
	btst	#5,d4
	beq.s	.any
.half:	moveq	#2,d1			; MOVE.L to one half
	moveq	#1,d7
	and.w	d0,d7
	lsl.w	#2,d7
	add.w	d3,d7
	bra.s	.put
.any:	moveq	#0,d1
	move.w	d0,d1
	divu	#5,d1
	swap	d1
	ext.l	d1			; the kind
	moveq	#0,d7
	swap	d0
	move.w	d0,d7
	divu	#15,d7
	swap	d7
	subq.w	#7,d7
	add.w	d3,d7
	swap	d0
.put:	move.w	d7,(a1)+		; offset, kind, number
	move.w	d1,(a1)+
	move.w	d6,(a1)+
	lea	(ops).l,a2
	move.w	d1,d0
	lsl.w	#3,d0
	add.w	d0,a2
	move.w	d6,d0
	muls.w	2(a2),d0
	add.w	(a2),d0
	move.w	d0,(a0)+
	tst.w	4(a2)
	beq.s	.w1
	move.w	d6,d0
	muls.w	6(a2),d0
	add.w	4(a2),d0
	move.w	d0,(a0)+
.w1:	move.w	d7,(a0)+
	bsr	rnd
	and.w	#3,d0
	bra.s	.g1
.g:	move.w	#$DC86,(a0)+		; add.l d6,d6
.g1:	dbra	d0,.g
	addq.w	#1,d6
	dbra	d2,.s
	move.w	#-1,2(a1)
	bsr	rnd
	and.w	#7,d0
	bra.s	.h1
.h:	move.w	#$DC86,(a0)+
.h1:	dbra	d0,.h
	move.l	d4,d0
	lsr.l	#8,d0
	and.w	#3,d0
	move.w	d0,(ldk).l		; 0 LOAD, 1 MOVE.L, 2, 3 FMOVE.D
	bne.s	.l1
	move.l	#$FE280A01,(a0)+
	bra.s	.l2
.l1:	subq.w	#1,d0
	bne.s	.l3
	move.w	#$2228,(a0)+
	bra.s	.l2
.l3:	move.l	#$F2285680,(a0)+
.l2:	move.w	d3,(a0)+
	move.w	#$4ED6,(a0)+		; jmp (a6)
	nop
	cinva	ic
	moveq	#2,d4
round:	lea	(DAT).l,a0
	moveq	#6,d2
	bsr	fillm
; the copy
	lea	(todo).l,a1
.c:	move.w	(a1)+,d7
	move.w	(a1)+,d1
	bmi.s	.ce
	move.w	(a1)+,d6
	lea	(DAT).l,a2
	lsl.w	#3,d6
	add.w	d6,a2
	lea	(SH).l,a3
	add.w	d7,a3
	moveq	#8,d0
	subq.w	#3,d1
	bcc.s	.cb
	neg.w	d1			; 3 B, 2 W, 1 L ...
	lea	(sizes).l,a4
	moveq	#0,d0
	move.b	(a4,d1.w),d0
	addq.l	#4,a2
	sub.l	d0,a2
.cb:	move.b	(a2)+,(a3)+
	subq.w	#1,d0
	bne.s	.cb
	bra.s	.c
.ce:	lea	(SH).l,a3
	add.w	(ldo).l,a3
	lea	(LOADS).l,a2
	moveq	#7,d0
.cl:	move.b	(a3)+,(a2)+
	dbra	d0,.cl
; the lines; what writes beside the operand
	bsr	rnd
	lea	(M).l,a0
	btst	#0,d0
	beq.s	.ke
	bsr	push
	btst	#1,d0
	beq.s	.ke
	tst.b	64(a0)
.ke:	btst	#0,d5			; (write-through only)
	bne.s	.np
	btst	#2,d0
	beq.s	.np
	move.l	(OPTS).l,d7
	btst	#12,d7			; EXT_WRITER
	beq.s	.np
	move.w	(ldo).l,d1
	sub.w	#16,d1
	and.w	#$FFFC,d1
	move.l	d0,d2
	and.l	#$3F3F3F3F,d2
	add.l	#$10101010,d2
	lea	(SH).l,a3
	move.l	d2,(a3,d1.w)
	move.l	d2,(POKED).l
	move.l	d0,d2
	lsr.l	#7,d2
	and.w	#$1F,d2
	lsl.w	#8,d2
	addq.w	#1,d2			; the unit's write, ext_stb
	btst	#3,d0
	beq.s	.sn
	addq.w	#2,d2			; ... and snoop_stb
.sn:	move.w	d2,(POKEC).l
	lea	(a0,d1.w),a4
	nop
	move.l	a4,(POKEA).l
.np:	movem.l	(DAT).l,d0-d3		; the stores' data
	fmove.d	(DAT).l,fp1
	fmove.d	(DAT+8).l,fp2
	fmove.d	(DAT+16).l,fp3
	w64	$01,absl,0,12
	dc.l	DAT
	w64	$01,absl,0,13
	dc.l	DAT+8
	w64	$01,absl,0,14
	dc.l	DAT+16
	move.l	d4,-(sp)
	move.l	d2,d3
	move.l	d0,d2
	move.l	(DAT+16).l,d4
	lea	.r(pc),a6
	jmp	(COD).l
.r:	move.l	(sp)+,d4
	lea	(RES).l,a2
	lea	(LOADS).l,a3
	move.w	(ldk).l,d0
	bne.s	.r1
	w64	$04,ind+2,10,0
	bra.s	.r2
.r1:	subq.w	#1,d0
	bne.s	.r3
	move.l	d1,(a2)
	move.l	4(a3),4(a2)
	bra.s	.r2
.r3:	fmove.d	fp5,(a2)
.r2:	moveq	#1,d7
	cmpm.l	(a2)+,(a3)+
	bne	bad
	cmpm.l	(a2)+,(a3)+
	bne	bad
	nop				; (the other write is over)
	moveq	#40,d0
.wt:	dbra	d0,.wt
	bsr	same
	dbra	d4,round
	bsr	push
	bsr	same
	addq.l	#1,d5
	cmp.l	#TURNS,d5
	bne	turn
	setcr	CB,dtt0

; part 2
	setcr	WT,dtt0
errs:	nop
	cinva	dc
	bsr	newmem
	bsr	rnd
	move.l	d0,d4
	moveq	#$3C,d3
	and.l	d0,d3
	add.w	#24,d3
	lea	(M).l,a0
	add.l	d3,a0
	lea	(SH).l,a1
	add.l	d3,a1
	moveq	#0,d6
	btst	#8,d4
	beq.s	.e1
	moveq	#4,d6			; the half that is stored
.e1:	move.l	#$3A3B3C3D,d2
	move.l	d2,(a1,d6.l)
	eor.w	#4,d6
	lea	(a0,d6.l),a2
	eor.w	#4,d6
	clr.w	(nf).l
	move.l	a2,(f_w).l
	lea	(a0,d6.l),a3
	move.l	a2,($F2E0).l		; every access to it ends in a bus error
	nop
	btst	#9,d4
	beq.s	.e2
	move.l	d2,(a3)
	fmove.d	(a0),fp5
	bra.s	.e3
.e2:	move.l	d2,(a3)
	w64	$01,ind+0,0,10
	w64	$04,absl,10,0
	dc.l	RES
	bra.s	.e4
.e3:	fmove.d	fp5,(RES).l
.e4:	moveq	#3,d7
	cmp.w	#1,(nf).l
	bne	bad
	moveq	#4,d7
	move.l	(f_fa).l,d0
	cmp.l	(f_w).l,d0
	bne	bad
	moveq	#5,d7
	lea	(RES).l,a2
	cmpm.l	(a2)+,(a1)+
	bne	bad
	cmpm.l	(a2)+,(a1)+
	bne	bad
	bsr	same
	addq.l	#1,d5
	cmp.l	#TURNS+ERRS,d5
	bne	errs

; part 3: a loop of 128 rounds, its clocks / 128 against the limit (in halves)
	move.l	(OPTS).l,d0
	btst	#18,d0
	beq	pass
	btst	#2,d0
	beq	pass
	setcr	CB,dtt0
	move.l	#$30000,d0		; the unit's last write is long ago (2**EXT_IDLE clocks): before that every store is write-through
.id:	subq.l	#1,d0
	bne.s	.id
	lea	(M).l,a0
	lea	(lim).l,a5
	move.l	#$3FF80000,d0
	move.l	#$12345678,d1
	move.l	d0,(a0)
	move.l	d1,4(a0)
	fmove.d	(a0),fp1
	moveq	#100,d7
	moveq	#0,d3
rows	macro				; number, gap
	moveq	#127,d4
	nop
	move.l	(CLOCK).l,d5
	cnop	0,16
.q\@:
	ifeq	\1-3
	fmove.d	fp1,(a0)
	endc
	ifeq	\1-4
	w64	$04,ind+0,9,0
	endc
	iflt	\1-3
	move.l	d0,(a0)
	move.l	d1,4(a0)
	endc
	rept	\2
	addq.l	#1,d3
	endr
	ifeq	\1-1
	fmove.d	(a0),fp2
	endc
	ifeq	\1-2
	w64	$01,ind+0,0,10
	endc
	ifeq	\1-3
	fmove.d	(a0),fp2
	endc
	ifeq	\1-4
	w64	$01,ind+0,0,10
	endc
	dbra	d4,.q\@
	nop
	sub.l	(CLOCK).l,d5
	neg.l	d5
	lsr.l	#6,d5
	cmp.b	(a5)+,d5
	bhi	bad
	addq.w	#1,d7
	endm
row	macro
	rows	\1,0
	rows	\1,1
	rows	\1,2
	rows	\1,3
	rows	\1,4
	endm
	w64	$01,ind+0,0,9
	row	1
	row	2
	row	3
	row	4
	bra	pass

bad:	move.l	d5,(LOGREG).l
	move.l	(COD).l,(LOGREG).l
	move.l	(COD+4).l,(LOGREG).l
	move.l	(COD+8).l,(LOGREG).l
	move.l	(COD+12).l,(LOGREG).l
	move.l	(RES).l,(LOGREG).l
	move.l	(RES+4).l,(LOGREG).l
	move.l	(LOADS).l,(LOGREG).l
	move.l	(LOADS+4).l,(LOGREG).l
	bra	fail

rnd:	move.l	(seed).l,d0
	rndd0
	move.l	d0,(seed).l
	rts
newmem:	lea	(M-CA).l,a0		; 128 bytes, in memory and in the copy
	moveq	#32,d2
	bsr	fillm
	lea	(M-CA).l,a0
	lea	(SH).l,a1
	moveq	#31,d1
.c:	move.l	(a0)+,(a1)+
	dbra	d1,.c
	rts
push:	nop				; the two lines to memory, out of the cache
	lea	(M).l,a0
	cpushl	dc,(a0)
	lea	64(a0),a0
	cpushl	dc,(a0)
	lea	(M).l,a0
	nop
	rts
same:	lea	(M).l,a0
	lea	(SH).l,a1
	moveq	#31,d0
	moveq	#2,d7
.s:	cmpm.l	(a0)+,(a1)+
	bne.s	.b
	dbra	d0,.s
	rts
.b:	addq.l	#4,sp
	move.l	-(a0),(RES).l
	move.l	-(a1),(LOADS).l
	bra	bad
h_ae:	addq.w	#1,(nf).l
	cmp.w	#4,(nf).l
	bhi	unexp
	move.l	$14(sp),(f_fa).l
	move.l	#0,($F2E0).l
	nop
	rte
	cnop	0,4
f_fa:	dc.l	0
f_w:	dc.l	0
nf:	dc.w	0
ldo:	dc.w	0
ldk:	dc.w	0
todo:	ds.w	12
; opcode, its step for the next register; extension word, its step
ops:	dc.w	$1142,1,0,0
	dc.w	$3142,1,0,0
	dc.w	$2142,1,0,0
	dc.w	$F228,0,$7480,$80
	dc.w	$FE28,0,$C004,$1000
sizes:	dc.b	0,4,2,1
; twice the clocks of a round, and 3 for an interrupt or a miss; without the waits 12 to 14 more
lim:	dc.b	18,18,17,19,21
	dc.b	19,18,17,19,21
	dc.b	23,22,22,21,25
	dc.b	21,20,20,19,21
