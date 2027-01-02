; SPDX-License-Identifier: GPL-2.0-or-later
; Loops over 512 KB in fast RAM, copyback (T045): a measurement.  It needs DEFS=+define+MEM_AW=24 (tb/build_sim.sh).  Every loop starts with an empty,
; clean data cache; the lines that are still dirty at its end are not in its time.  Each loop checks what it did.
;   1  read, one long word of each line	2  read, MOVE.L (A0)+		3  read, LOAD (A0)+,E0
;   4  write, one long word of each line	5  write, MOVE.L D0,(A0)+	6  write, STORE E0,(A0)+
;   7  copy, MOVE.L (A0)+,(A1)+		8  copy, LOAD and STORE		9  a texture: 65536 pixels of 16 bits, turned by 34 degrees,
;  10 the same, not turned						   out of 512 x 512, into 128 KB
SIZE	equ	$80000
SRC	equ	$100000
DST	equ	$210000
FAILREG	equ	$0100F100
DONEREG	equ	$0100F102
STAMP	equ	$0100F108

open	macro
	dc.w	$F478			; cpusha dc
	lea	(SRC).l,a0
	lea	(DST).l,a1
	nop
	move.w	#\1,(STAMP).l
	nop
	endm
clos	macro
	nop
	move.w	#\1,(STAMP).l
	nop
	endm
ok	macro
	beq.s	.ok\@
	move.w	#\1,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
.ok\@:
	endm

	org	0
	dc.l	$7F0000
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$0000C020,d0
	movec	d0,dtt0			; 0-16 MB copyback
	move.l	#$0100C040,d0
	movec	d0,dtt1			; the same memory again, not cached: the registers
	lea	(SRC).l,a0
	move.l	#SIZE/4,d1
	moveq	#0,d0
.i:	move.l	d0,(a0)+
	addq.l	#1,d0
	subq.l	#1,d1
	bne.s	.i

	open	1
	moveq	#0,d5
	move.w	#SIZE/64/8-1,d1
.l1:	rept	8
	add.l	(a0),d5
	lea	64(a0),a0
	endr
	dbra	d1,.l1
	clos	$101
	cmp.l	#16*(8191*4096),d5
	ok	1

	open	2
	moveq	#0,d5
	move.w	#SIZE/64-1,d1
.l2:	rept	16
	move.l	(a0)+,d0
	endr
	add.l	d0,d5
	dbra	d1,.l2
	clos	$102
	cmp.l	#SIZE/4-1,d0
	ok	2

	open	3
	move.w	#SIZE/64-1,d1
.l3:	rept	8
	dc.w	$FE18,$0801		; load (a0)+,e0
	endr
	dbra	d1,.l3
	clos	$103
	lea	($8000).l,a2
	dc.w	$FE12,$8004		; store e0,(a2)
	move.l	4(a2),d0
	cmp.l	#SIZE/4-1,d0
	ok	3

	open	4
	move.w	#SIZE/64/8-1,d1
	moveq	#4,d0
.l4:	rept	8
	move.l	d0,(a1)
	lea	64(a1),a1
	endr
	dbra	d1,.l4
	clos	$104
	dc.w	$F478
	cmp.l	(DST|$01000000).l,d0
	ok	4

	open	5
	move.w	#SIZE/64-1,d1
	moveq	#5,d0
.l5:	rept	16
	move.l	d0,(a1)+
	endr
	dbra	d1,.l5
	clos	$105
	bsr	chkd
	ok	5

	open	6
	move.l	#$00060006,(a2)
	move.l	(a2),4(a2)
	move.w	#SIZE/64-1,d1
	dc.w	$FE12,$0801		; load (a2),e0
	move.l	(a2),d0
.l6:	rept	8
	dc.w	$FE19,$8004		; store e0,(a1)+
	endr
	dbra	d1,.l6
	clos	$106
	bsr	chkd
	ok	6

	open	7
	move.w	#SIZE/64-1,d1
.l7:	rept	16
	move.l	(a0)+,(a1)+
	endr
	dbra	d1,.l7
	clos	$107
	bsr	chkc
	ok	7

	bsr	clear
	open	8
	move.w	#SIZE/64-1,d1
.l8:	rept	4
	dc.w	$FE18,$0801		; load (a0)+,e0
	dc.w	$FE18,$0901		; load (a0)+,e1
	dc.w	$FE19,$8004		; store e0,(a1)+
	dc.w	$FE19,$9004		; store e1,(a1)+
	endr
	dbra	d1,.l8
	clos	$108
	bsr	chkc
	ok	8

	open	9
	move.l	#0,d2			; u, 9.16 bits
	move.l	#0,d3			; v
	move.l	#$0000D43A,d4		; cos 34 degrees
	move.l	#$00008F28,d5		; sin
	bsr	texture
	clos	$109
	bsr	chkt
	ok	9

	open	10
	moveq	#0,d2
	moveq	#0,d3
	move.l	#$00010000,d4
	moveq	#0,d5
	bsr	texture
	clos	$10A
	bsr	chkt
	ok	10

	move.w	#$600D,(DONEREG).l
	stop	#$2700

; 65536 pixels, 256 rows of 256; the texel is ((v >> 16) & 511) * 1024 + ((u >> 16) & 511) * 2
texture:
	move.w	#255,d7
.y:	move.w	#255,d6
	move.l	d2,a4
	move.l	d3,a5
.x:	move.l	d3,d0
	clr.w	d0
	lsr.l	#6,d0			; v * 1024
	move.l	d2,d1
	swap	d1
	and.l	#$7FC00,d0
	and.l	#$1FF,d1
	add.l	d1,d1
	add.l	d1,d0
	add.l	d4,d2
	add.l	d5,d3
	move.w	(a0,d0.l),(a1)+
	dbra	d6,.x
	move.l	a4,d2
	move.l	a5,d3
	sub.l	d5,d2
	add.l	d4,d3
	dbra	d7,.y
	rts
; the last pixel of each row, from memory: right?  Z
chkt:	dc.w	$F478
	lea	(DST|$01000000).l,a1
	move.l	d4,d6
	lsl.l	#8,d6			; u, v at the end of the first row: 255 steps
	sub.l	d4,d6
	move.l	d5,d7
	lsl.l	#8,d7
	sub.l	d5,d7
	move.w	#255,d3
.r:	move.l	d6,d0
	swap	d0
	and.l	#$1FF,d0
	add.l	d0,d0
	move.l	d7,d1
	clr.w	d1
	lsr.l	#6,d1
	and.l	#$7FC00,d1
	add.l	d1,d0
	move.w	(a0,d0.l),d0
	cmp.w	510(a1),d0
	bne.s	.e
	lea	512(a1),a1
	sub.l	d5,d6
	add.l	d4,d7
	dbra	d3,.r
	moveq	#0,d0
.e:	rts

; all of DST is d0?  Z
chkd:	dc.w	$F478
	lea	(DST|$01000000).l,a1
	move.w	#SIZE/64-1,d1
.c:	cmp.l	(a1),d0
	bne.s	.e
	cmp.l	60(a1),d0
	bne.s	.e
	cmp.l	20(a1),d0
	bne.s	.e
	lea	64(a1),a1
	dbra	d1,.c
	moveq	#0,d1
.e:	rts
; DST is a copy of SRC?  Z
chkc:	dc.w	$F478
	lea	(DST|$01000000).l,a1
	moveq	#0,d0
	move.w	#SIZE/64-1,d1
.c:	rept	16
	cmp.l	(a1)+,d0
	bne.s	.e
	addq.l	#1,d0
	endr
	dbra	d1,.c
	moveq	#0,d1
.e:	rts
clear:	lea	(DST).l,a1
	move.l	#SIZE/4-1,d1
.c:	clr.l	(a1)+
	subq.l	#1,d1
	bpl.s	.c
	rts

unexp:	move.w	#$99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
