; SPDX-License-Identifier: GPL-2.0-or-later
; T087: a unit beside the CPU writes one long word (ext_stb: the line is dropped, also between the two passes of an access and during a fill) while loads and
; stores of W bytes work in the same two lines.  Write-through memory, as the core has it where a unit writes.  Without EXT_WRITER nothing is tested.
; By turns: loads over the line's end, of the unit's long word, with stores right beside it; stores over the line's end, with loads of the unit's long word.
; Failure: 1 a byte of the unit's long word that is neither old nor new	2 ... new, then old again in a later load
;  3 memory afterwards	4 the cache afterwards	5 a load of W bytes afterwards	6 in the first loads the word was never old, or in the last ones never new
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
M	equ	$20000			; the lines A = D and B = D + 64
D	equ	CA+M
SH	equ	CW+$8000		; what they must be
TURNS	equ	512
CLOCK	equ	$F2AC

	begin	WT
	move.l	(OPTS).l,d0
	btst	#12,d0
	beq	pass
	lea	(EXP).l,a0
	moveq	#16,d2
	bsr	fillm
	loadq	8,absl
	dc.l	EXP
	loadq	9,absl
	dc.l	EXP+16
	move.w	#TURNS-1,(turn).l
t:	lea	(M).l,a0
	lea	(SH).l,a1
	moveq	#32,d2
	bsr	fillm
	lea	(M).l,a0
	moveq	#31,d1
.c:	move.l	(a0)+,(a1)+
	dbra	d1,.c
	cinva	dc
	move.l	(seed).l,d0
	rndd0
	move.l	d0,(seed).l
	move.l	d0,d5
	move.w	(turn).l,d0		; the clock, and loads or stores: each with each
	moveq	#63,d1
	and.w	d0,d1
	swap	d5
	and.w	#$FFC0,d5
	or.w	d1,d5
	swap	d5
	lsr.w	#4,d0
	and.w	#4,d0
	and.w	#$FFFB,d5
	or.w	d0,d5
	btst	#0,d5			; the lines that are here
	beq.s	.na
	tst.b	(D).l
.na:	btst	#1,d5
	beq.s	.nb
	tst.b	(D+64).l
.nb:	nop
	moveq	#0,d1
	move.w	d5,d1
	lsr.w	#4,d1
	divu.w	#W-4,d1
	swap	d1			; 0 to W - 5
	ext.l	d1
	btst	#2,d5
	bne.s	.v1
	lea	(D+65-W).l,a0		; loads over the end
	lea	(D+60-W).l,a1
	lea	(D+68).l,a2
	lea	(D+60).l,a3
	btst	#3,d5
	beq.s	.v
	lea	(D+68-W).l,a0
	lea	4(a3),a3
.v:	add.l	d1,a0
	bra.s	.go
.v1:	lea	(D+65-W).l,a1		; stores over the end
	add.l	d1,a1
	move.l	a1,a2
	lea	(D+16).l,a3
	btst	#3,d5
	beq.s	.w
	lea	(D+64+40).l,a3
.w:	move.l	a3,a0
	sub.l	d1,a0
.go:	move.l	a1,d0			; the copy, by bytes
	lea	(EXP).l,a4
	bsr	shadow
	move.l	a2,d0
	lea	(EXP+16).l,a4
	bsr	shadow
	move.l	a3,d0
	sub.l	#D-SH,d0
	move.l	d0,a4
	move.l	(a4),d3			; old
	move.l	(seed).l,d4
	and.l	#$0F0F0F0F,d4
	or.l	#$80808080,d4		; new: no byte as before
	move.l	d4,(a4)
	move.l	d4,(POKED).l
	move.l	d5,d0
	swap	d0
	and.w	#$3F,d0			; the clock
	lsl.w	#8,d0
	btst	#22,d5
	beq.s	.ns
	addq.w	#2,d0			; with snoop_stb
.ns:	addq.w	#1,d0
	move.w	d0,(POKEC).l
	nop
	cnop	0,16
	move.l	a3,(POKEA).l
	loadq	12,ind+0
	storeq	8,ind+1
	loadq	13,ind+0
	storeq	9,ind+2
	loadq	14,ind+0
	loadq	15,ind+0
	nop
	lea	(RES).l,a4
	storeq	12,dis+4,0
	storeq	13,dis+4,16
	storeq	14,dis+4,32
	storeq	15,dis+4,48
; the loads: the unit's bytes
	move.l	a3,d0
	sub.l	a0,d0			; where they are in the operand
	add.l	d0,a4
	moveq	#0,d6			; 1: it has been new
	moveq	#3,d2
.l:	move.l	(a4),d0
	cmp.l	d4,d0
	beq.s	.new
	moveq	#2,d7
	tst.w	d6
	bne	bad
	cmp.l	d3,d0
	beq.s	.old
	moveq	#1,d7			; part of it: byte by byte
	movem.l	d2-d4,-(sp)
	moveq	#3,d1
.b:	rol.l	#8,d0
	rol.l	#8,d3
	rol.l	#8,d4
	cmp.b	d3,d0
	beq.s	.bo
	cmp.b	d4,d0
	bne	bad
.bo:	dbra	d1,.b
	movem.l	(sp)+,d2-d4
	addq.l	#1,(nmix).l
	bra.s	.nl
.old:	addq.l	#1,(nold).l
	bra.s	.nl
.new:	moveq	#1,d6
	addq.l	#1,(nnew).l
.nl:	lea	16(a4),a4
	dbra	d2,.l
; afterwards
	move.l	a3,d0
	and.l	#$FFFFF,d0
	move.l	d0,a4
.wait:	cmp.l	(a4),d4
	bne.s	.wait
	move.w	(CLOCK).l,d0
	move.w	(CLOCK).l,d0
	moveq	#3,d7
	lea	(M).l,a4
	bsr	cmp32
	moveq	#4,d7
	lea	(D).l,a4
	bsr	cmp32
	moveq	#5,d7
	loadq	12,ind+0
	storeq	12,absl
	dc.l	RES
	lea	(RES).l,a4
	move.l	a0,d0
	sub.l	#D-SH,d0
	move.l	d0,a5
	moveq	#W-1,d1
.z:	cmpm.b	(a4)+,(a5)+
	bne	bad
	dbra	d1,.z
	subq.w	#1,(turn).l
	bpl	t
	moveq	#6,d7
	move.l	(nold).l,d0
	move.l	d0,(LOGREG).l
	beq	bad
	move.l	(nmix).l,(LOGREG).l
	move.l	(nnew).l,d0
	move.l	d0,(LOGREG).l
	beq	bad
	bra	pass
bad:	move.l	d5,(LOGREG).l
	move.l	a0,(LOGREG).l
	move.l	a1,(LOGREG).l
	move.l	a3,(LOGREG).l
	bra	fail
shadow:	sub.l	#D-SH,d0
	move.l	d0,a5
	moveq	#W-1,d0
.s:	move.b	(a4)+,(a5)+
	dbra	d0,.s
	rts
cmp32:	lea	(SH).l,a5
	moveq	#31,d1
.c:	cmpm.l	(a4)+,(a5)+
	bne	bad
	dbra	d1,.c
	rts
	cnop	0,4
nold:	dc.l	0
nmix:	dc.l	0
nnew:	dc.l	0
turn:	dc.w	0
