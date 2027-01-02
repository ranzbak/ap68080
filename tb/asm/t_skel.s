; SPDX-License-Identifier: GPL-2.0-or-later
; T012: the instruction forms of the skeleton core, with every result in one checksum (d7).
;
; The body runs six times: twice with the caches off, then with them on, so that it also comes from the instruction cache
; and with its branches predicted.  The checksum was taken from the AP68040 (tb/ref040) and is compared at the end;
; the branches are also checked where they are, so that a wrong path cannot pass by luck.
FAILREG	equ	$F100
DONEREG	equ	$F102
PRINT	equ	$F104

sum	macro
	add.l	\1,d7
	rol.l	#3,d7
	endm
; the flags N Z V C X as a number: Scc changes none of them
flg	macro
	scs	d6
	add.b	d6,d6
	smi	d6
	sum	d6
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	moveq	#0,d7
	moveq	#5,d5
again:	cmp.w	#3,d5
	bne.s	body
	move.l	#$80008000,d0
	movec	d0,cacr
body:	bsr	block
	dbf	d5,again

	move.l	d7,PRINT
	moveq	#1,d0
	cmp.l	#$E7DD7B0E,d7
	bne	bad
	move.w	#$600D,DONEREG
stop:	bra.s	stop

unexp:	moveq	#99,d0
bad:	move.w	d0,FAILREG
fail:	move.w	#$BAD0,DONEREG
	bra.s	fail

;---------------------------------------------------------------------------
block:	move.l	d5,-(sp)
; MOVE, MOVEQ, ADD, SUB, CMP, AND in three sizes; a result used by the next instruction
	moveq	#-7,d0
	move.l	#$12345678,d1
	add.l	d0,d1
	sum	d1
	add.w	d1,d1
	sum	d1
	add.b	d0,d1
	sum	d1
	flg
	move.l	d1,d2
	sub.l	d0,d2
	sub.w	#$7001,d2
	sub.b	d1,d2
	sum	d2
	flg
	and.l	#$0FF0FF0F,d2
	and.w	d1,d2
	sum	d2
	cmp.l	d1,d2
	flg
	cmp.b	#$48,d2
	flg
	moveq	#0,d3
	move.b	d2,d3
	move.w	d3,d4
	sum	d3

; every way to address memory
	lea	data,a0
	lea	work,a1
	move.l	(a0)+,d0
	sum	d0
	move.w	(a0)+,d0
	sum	d0
	move.b	(a0)+,d0
	sum	d0
	move.b	(a0)+,d0
	sum	d0
	move.l	d0,(a1)+
	move.l	-4(a1),d1		; the store in front
	sum	d1
	move.w	d7,(a1)
	move.w	(a1)+,d1
	sum	d1
	move.l	a1,d2
	sum	d2
	move.l	-(a0),d0
	sum	d0
	move.b	-(a0),-(a1)
	move.w	-1(a1),d0		; two stores in one word
	and.l	#$FFFF,d0
	sum	d0
	moveq	#4,d1
	move.l	2(a0,d1.w),d0
	sum	d0
	move.l	#$0001FFFC,d1
	move.w	2(a0,d1.w*1),d0		; negative index
	sum	d0
	moveq	#2,d1
	move.l	1(a0,d1.l*4),d0
	sum	d0
	move.l	data+6,d0
	sum	d0
	move.w	($1000+data-$1000).w,d0
	sum	d0
	move.l	d0,work+8
	add.l	d1,work+8		; read, change, write
	sub.w	#5,work+10
	add.l	work+8,d0
	sum	d0
	move.l	data(pc),d0
	sum	d0
	lea	12(a0),a2
	lea	0(a0,d1.l),a3
	lea	table(pc),a4
	sub.l	a0,a2
	move.l	a2,d0
	sum	d0
	move.l	a3,d0
	sum	d0
	move.l	line-2,d0		; across two cache lines
	sum	d0
	move.l	d0,line+62
	move.l	line+60,d0
	sum	d0
	move.l	line+64,d0
	sum	d0

; instructions of 6, 7 and 11 words: they come from the fetch unit in two or three parts
	lea	data,a0
	lea	work+16,a1
	moveq	#4,d1
	move.l	#$C0DE1234,($10004.l,a1,d1.l)
	move.l	($10004.l,a1,d1.l),d0
	sum	d0
	move.l	($10008.l,a0,d1.l),($10010.l,a1,d1.l)
	move.l	($10010.l,a1,d1.l),d0
	sum	d0
	sum	d1
	move.l	a0,($10020.l,a1)
	move.l	a1,($10024.l,a1)
	move.l	([$10020.l,a1],$00000006.l),([$10024.l,a1],$00010014.l)
	move.l	($10014.l,a1),d0
	sum	d0
	move.l	#leaf1-6,($10020.l,a1)
	jsr	([$10020.l,a1],$00000006.l)	; 6 words: the return address
	sum	d0
	fmove.x	#1.5,fp1
	fmove.l	#100,fp0
	fmul.x	fp0,fp1
	fmove.l	fp1,d0
	sum	d0

; branches
	moveq	#10,d2
	moveq	#0,d0
.l1	add.l	d2,d0
	btst	#0,d2
	beq.s	.even
	add.l	#$100,d0
.even	subq.l	#1,d2
	bne.s	.l1
	sum	d0
	moveq	#2,d0
	bcs	bad			; (C is clear)
	bmi	bad
	bpl.s	.ok1
	bra	bad
.ok1	moveq	#3,d0
	cmp.l	#4,d0
	bge	bad
	bhi	bad
	blt.w	.ok2
	bra	bad
.ok2	sum	d0

; calls: BSR, JSR (An), nested, RTS
	bsr	leaf1
	sum	d0
	lea	leaf2,a2
	jsr	(a2)
	sum	d0
	moveq	#3,d3
.l2	move.l	(a4,d3.w*4),a2
	jsr	(a2)
	sum	d0
	dbf	d3,.l2
	move.l	sp,d0
	sum	d0

; one of each unit
	move.l	#$1234FEDC,d0
	mulu	#$8765,d0
	sum	d0
	flg
	fmove.l	#1234567,fp0
	fadd.l	d0,fp0
	fmove.l	fp0,d1
	sum	d1
	move.l	#$01FF7F80,d0
	move.l	#$02027F81,d1
	bsr.w	paddb			; (as long as the PADDB itself: the checksum has addresses in it)
	sum	d2
	lsl.l	#5,d0
	sum	d0
	flg
	divu	#123,d1
	sum	d1
; ... and their results as an address, at once
	moveq	#3,d1
	mulu	#4,d1
	move.l	(a0,d1.w),d0
	sum	d0
	moveq	#64,d1
	lsr.l	#4,d1
	add.l	-4(a0,d1.l),d0
	sum	d0
	moveq	#17,d1
	divu	#2,d1			; remainder 1, quotient 8
	move.l	(a0,d1.w),d0
	sum	d0
	movem.l	d0-d2/a0,-(sp)
	movem.l	(sp)+,d3-d4/a2-a3
	sum	d3
	sum	d4
	move.l	a3,d0
	sum	d0

; the flags of the units, N and Z too, in every size; and the register
	move.l	#$8001FF01,d0
	moveq	#0,d1
	lsl.b	#1,d0
	bsr	flags
	sum	d0
	lsl.b	#7,d0
	bsr	flags
	sum	d0
	asr.w	#3,d0
	bsr	flags
	sum	d0
	lsr.w	#8,d0
	bsr	flags
	sum	d0
	lsr.w	#8,d0
	bsr	flags
	sum	d0
	asl.l	#4,d0
	bsr	flags
	sum	d0
	ror.l	#5,d0
	bsr	flags
	sum	d0
	rol.b	#3,d0
	bsr	flags
	sum	d0
	roxr.w	#2,d0
	bsr	flags
	sum	d0
	roxl.l	#7,d0
	bsr	flags
	sum	d0
	lsl.l	d1,d0
	bsr	flags
	sum	d0
	roxr.b	d1,d0
	bsr	flags
	sum	d0
	moveq	#40,d1
	asr.l	d1,d0
	bsr	flags
	sum	d0
	moveq	#-3,d0
	asl.w	d1,d0
	bsr	flags
	sum	d0
	moveq	#-3,d0
	lsr.l	d1,d0
	bsr	flags
	sum	d0
	move.l	#$00018765,d0
	move.l	#$00020003,d1
	mulu.w	d1,d0
	bsr	flags
	sum	d0
	muls.w	#$8000,d0
	bsr	flags
	sum	d0
	mulu.w	#0,d0
	bsr	flags
	sum	d0
	move.l	#$87654321,d0
	mulu.l	#3,d0
	bsr	flags
	sum	d0
	muls.l	#-7,d0
	bsr	flags
	sum	d0
	divs.w	#$7000,d0
	bsr	flags
	sum	d0
	divu.l	#10,d0
	bsr	flags
	sum	d0
	moveq	#-100,d0
	divs.w	#7,d0
	bsr	flags
	sum	d0
	divs.l	#1000,d0
	bsr	flags
	sum	d0
	move.w	#4,ccr
	move.l	#$45,d0
	move.l	#$55,d1
	abcd	d1,d0
	bsr	flags
	sum	d0
	sbcd	d1,d0
	bsr	flags
	sum	d0
	nbcd	d0
	bsr	flags
	sum	d0
; DBcc whose condition holds: no count, no branch; and one that ends
	move.l	#$00050000,d0
	move.w	#4,ccr
	dbeq	d0,bad
	bsr	flags
	sum	d0
	move.w	#0,ccr
	dbeq	d0,bad
	bsr	flags
	sum	d0
	move.w	#3,d0
	move.w	#4,ccr
	dbeq	d0,bad
	bsr	flags
	sum	d0
	move.w	#0,ccr
	dbmi	d0,.l3
	bra	bad
.l3:
	bsr	flags
	sum	d0

; the status register: every instruction that writes it refetches, and the flags must survive that
	moveq	#-1,d0
	move.w	#$2700,sr
	bmi	bad
	beq	bad
	bsr	flags
	moveq	#0,d0
	move.w	#$271B,sr
	bpl	bad
	bcc	bad
	bsr	flags
	and.w	#$2715,sr
	bmi	bad
	beq	bad
	bsr	flags
	or.w	#$000A,sr
	bpl	bad
	bsr	flags
	eor.w	#$0011,sr
	bcs	bad
	bsr	flags
	move.w	#$0015,ccr
	bne	bad
	bsr	flags
	and.b	#$1B,ccr
	bcc	bad
	bsr	flags
	or.b	#$04,ccr
	bne	bad
	bsr	flags
	eor.b	#$1F,ccr
	beq	bad
	bsr	flags
	moveq	#-1,d0			; a control register: no flags
	movec	d0,vbr
	bpl	bad
	moveq	#0,d0
	movec	d0,vbr
	bsr	flags
	move.w	#$2719,d1
	move.w	d1,sr
	bpl	bad
	bsr	flags

	move.l	(sp)+,d5
	rts

flags:	move.w	sr,d6
	sum	d6
	move.w	d6,ccr
	rts

leaf1:	moveq	#17,d0
	bsr.s	leaf2
	add.l	d0,d0
	rts
leaf2:	add.l	#$1010,d0
	rts
leaf3:	sub.l	#$33,d0
	bra.s	leaf2
leaf4:	and.l	#$FFFF,d0
	jsr	(leaf2,pc)
	rts

	cnop	0,4
table:	dc.l	leaf1,leaf2,leaf3,leaf4
data:	dc.l	$8091A2B3,$C4D5E6F7,$08192A3B,$4C5D6E7F,$0F1E2D3C,$4B5A6978
	cnop	0,64
	dc.l	$11223344,$55667788
	ds.b	56
line:	dc.l	$99AABBCC
	ds.b	124
work:	ds.b	64

paddb:	move.l	#$0301FE01,d2
	btst	#3,($F2EB).l		; a 68040: the sum as a constant
	beq.s	.n
	dc.w	$FE00,$1210		; PADDB D0,D1,D2 (upper halves: 0)
.n:	rts
