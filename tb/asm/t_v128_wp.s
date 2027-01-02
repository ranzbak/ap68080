; SPDX-License-Identifier: GPL-2.0-or-later
; T087: masked 16-byte stores into a region that DTT1 protects (doc/ISA.md 3.2a): STOREMask, VMOVE16.bm, VMOVE16.wm, VMOVE16C, and VMOVE16 (A0),(A1), with bytes written only behind
; the first protected long word, only in front of it, or nowhere.  The frame has the first protected long word of the 16 bytes, as for a VSTORE; nothing is written.
; Failure number: 100 x the instruction + 1 no access error	2 the fault address	3 the SSW	4 an address register	5 memory
; Logged: the offset from the border, the mask, want, have
W	equ	16
VEC_AE	equ	h_ae
VEC_IRQ	equ	unexp
	include	"t_path.i"
BORD	equ	$03000000
OPEN	equ	$0200C020		; DTT0
PROT	equ	$0300C024		; DTT1: $03xxxxxx
SRC	equ	CW+$8000
VBRC	equ	CW+$9C00

	begin	CB
	lea	(0).w,a0		; (the region's memory is that at 0)
	lea	(VBRC).l,a1
	move.w	#255,d1
.v:	move.l	(a0)+,(a1)+
	dbra	d1,.v
	move.l	#VBRC,d0
	movec	d0,vbr
	clr.l	(ino).l
inst:	lea	offs(pc),a3
offl:	lea	masks(pc),a4
maskl:	move.w	(a3),d0
	ext.l	d0
	move.l	#BORD,a2
	add.l	d0,a2			; the operand
	move.l	a2,d5			; the address in the frame, its SSW: a write of a long word, ATC
	move.w	#$0405,d6
	tst.l	d0
	bpl.s	.in
	neg.l	d0			; the first long word with a byte behind the border
	lsr.l	#2,d0
	lsl.l	#2,d0
	add.l	d0,d5
	move.l	d5,d1
	and.w	#3,d1
	beq.s	.in
	or.w	#$0800,d6		; MA
.in:	move.w	(a4),d7			; STOREMask's mask; what VMOVE16.bm, .wm and VMOVE16C leave out is made from it
	lea	(SRC).l,a0
	moveq	#15,d1
.s:	moveq	#0,d2
	btst	d1,d7
	beq.s	.s0
	moveq	#$55,d2
.s0:	move.b	d2,(a0)+
	dbra	d1,.s
	lea	(SRC+16).l,a0		; (the same for .wm: a pixel of $F81F where the first of its two bits is 0)
	moveq	#14,d1
.p:	move.w	#$F81F,d2
	btst	d1,d7
	beq.s	.p0
	move.w	#$1234,d2
.p0:	move.w	d2,(a0)+
	subq.w	#2,d1
	bpl.s	.p
	moveq	#0,d4
	move.w	d7,d4
	lsr.w	#8,d4
	lsr.w	#4,d4			; VMOVE16C's count: 0 to 15
	setcr	$0300C020,dtt1		; memory there, its value now
	move.l	#$A1A2A3A4,d2
	lea	-16(a2),a0
	moveq	#11,d1
.m:	move.l	d2,(a0)+
	dbra	d1,.m
	cpusha	dc
	setcr	OPEN,dtt0
	setcr	PROT,dtt1
	moveq	#0,d2
	move.l	d2,(nf).l
	lea	(SRC).l,a0
	move.l	a2,a1
	vloadm	ind+0,1,1
	move.l	(ino).l,d2
	lea	itab(pc),a5
	move.l	(a5,d2.l*4),a5
	jmp	(a5)
back:	nop
	move.l	(nf).l,d1
	moveq	#1,d2
	moveq	#1,d3
	cmp.l	d1,d3
	bne	bad
	moveq	#2,d2
	move.l	(fa).l,d1
	move.l	d5,d3
	cmp.l	d1,d3
	bne	bad
	moveq	#3,d2
	moveq	#0,d1
	move.w	(ssw).l,d1
	moveq	#0,d3
	move.w	d6,d3
	cmp.l	d1,d3
	bne	bad
	moveq	#4,d2
	move.l	a1,d1
	move.l	a2,d3
	cmp.l	d1,d3
	bne	bad
	setcr	$0300C020,dtt1
	moveq	#5,d2
	lea	-16(a2),a0
	move.l	#$A1A2A3A4,d3
	moveq	#11,d4
.c:	move.l	(a0)+,d1
	cmp.l	d1,d3
	bne	bad
	dbra	d4,.c
	addq.l	#2,a4
	cmp.l	#masks_e,a4
	bne	maskl
	addq.l	#2,a3
	cmp.l	#offs_e,a3
	bne	offl
	addq.l	#1,(ino).l
	cmp.l	#(itab_e-itab)/4,(ino).l
	bne	inst
	bra	pass
bad:	move.w	(a3),(LOGREG).l
	move.w	(a4),(LOGREG).l
	move.l	d3,(LOGREG).l
	move.l	d1,(LOGREG).l
	move.l	(ino).l,d7
	addq.l	#1,d7
	mulu.w	#100,d7
	add.w	d2,d7
	bra	fail

; the store is not done again: on with the program
h_ae:	addq.l	#1,(nf).l
	move.l	$14(sp),(fa).l
	move.w	$C(sp),(ssw).l
	move.l	#back,2(sp)
	rte

i1:	storemask	1,7,ind+1
	bra	back
i2:	storemask	1,7,inc+1
	bra	back
i3:	vmove16bm	ind+0,ind+1
	bra	back
i4:	lea	16(a0),a0
	vmove16wm	ind+0,inc+1
	bra	back
i5:	vmove16c	4,ind+0,ind+1
	bra	back
i6:	dc.w	$0ED0,$5411		; VMOVE16 (A0),(A1)
	bra	back
	cnop	0,4
itab:	dc.l	i1,i2,i3,i4,i5,i6
itab_e:
offs:	dc.w	-15,-13,-12,-8,-5,-4,-1,0,1,7,16
offs_e:
masks:	dc.w	$FFFF,0,1,$8000,$0100,$0FF0,$C003
masks_e:
	cnop	0,4
ino:	dc.l	0
nf:	dc.l	0
fa:	dc.l	0
ssw:	dc.w	0
	cnop	0,4
