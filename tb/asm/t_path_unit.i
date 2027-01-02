; SPDX-License-Identifier: GPL-2.0-or-later
; T087: a store of W bytes over a line's end, 0 to 23 clocks in front of the store that starts the 3D unit or shows a picture, and another one into the same two lines
; 0 to 7 clocks behind it.  Memory must have what lies in the blocks that this store names: both lines, or with a border of 64 KB between them only the second one
; or only the first (EXT_MAP; without it nothing is tested).
; Each distance with the lines not here, here, and changed, for both units and these three places: 432 turns, each in blocks that have never been named.
; Failure: 1 memory	2 the cache	3 no line was ever in copyback mode.  Logged: turn, both stores' addresses, the address, got, expected.
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
UNIT	equ	$00DFF200
MODE	equ	$00DFF1F4
ADR	equ	$00DFF1EC
SH	equ	CW+$8000
ND	equ	24
TURNS	equ	ND*3*2*3

	begin	$100FC020
	move.l	(OPTS).l,d0
	btst	#16,d0
	beq	pass
	lea	(EXP).l,a0
	moveq	#16,d2
	bsr	fillm
	loadq	8,absl
	dc.l	EXP
	loadq	9,absl
	dc.l	EXP+16
	move.w	#$30,(POKEC).l		; a mode is on, and a picture is named
	move.w	#$0102,(MODE).l
	move.l	#$1FF00000,(ADR).l
	moveq	#0,d0
	move.l	d0,(UNIT+$54).l		; dst, zdst: none; size: the smallest
	move.l	d0,(UNIT+$58).l
	move.l	d0,(UNIT+$60).l
	move.l	d0,(UNIT+$64).l
	nop
	moveq	#0,d5
turn:	move.l	d5,d0			; the lines: a0 as the program sees them, a2 memory
	lsr.l	#8,d0
	mulu.w	#6,d0			; block 3 or 9 of a megabyte
	addq.l	#3,d0
	swap	d0
	move.l	d5,d1
	divu	#ND*6,d1
	move.w	d1,(place).l
	bne.s	.e
	move.l	d5,d1
	mulu.w	#$5C0,d1
	and.l	#$7FC0,d1
	add.l	d1,d0
	bra.s	.in
.e:	add.l	#$FFC0,d0
.in:
	move.l	d0,a2
	moveq	#0,d1
	move.b	d5,d1
	swap	d1
	lsl.l	#4,d1
	add.l	d1,d0
	add.l	#$10000000,d0
	move.l	d0,a4
	move.l	a2,a0
	moveq	#32,d2
	bsr	fillm
	move.l	a2,a0
	lea	(SH).l,a1
	moveq	#31,d1
.c:	move.l	(a0)+,(a1)+
	dbra	d1,.c
	nop
; the state
	move.l	d5,d0
	divu	#ND,d0
	move.l	d0,d7
	swap	d7			; the distance
	ext.l	d0
	divu	#3,d0
	move.l	d0,d4			; bit 0: the unit
	swap	d0
	tst.w	d0
	beq.s	.s
	tst.b	(a4)
	tst.b	64(a4)
	subq.w	#1,d0
	beq.s	.s
	move.l	d5,d1
	not.l	d1
	move.l	d1,4(a4)
	move.l	d1,100(a4)
	nop
	cmp.l	4(a2),d1
	beq.s	.nc
	addq.l	#1,(ncb).l
.nc:	lea	(SH).l,a1
	move.l	d1,4(a1)
	move.l	d1,100(a1)
.s:; the stores
	move.l	(seed).l,d0
	rndd0
	move.l	d0,(seed).l
	moveq	#0,d1
	move.w	d0,d1
	divu	#W-1,d1
	swap	d1
	lea	65-W(a4,d1.w),a0	; over the end
	swap	d0
	moveq	#0,d1
	move.w	d0,d1
	btst	#3,d5
	beq.s	.any
	divu	#W-1,d1			; every other eight turns over the end, too
	swap	d1
	add.w	#65-W,d1
	bra.s	.a1
.any:	divu	#129-W,d1
	swap	d1
.a1:	lea	(a4,d1.w),a1
	move.l	a0,d0
	lea	(EXP).l,a5
	bsr	shadow
	move.l	a1,d0
	lea	(EXP+16).l,a5
	bsr	shadow
	move.l	a4,d3
	clr.w	d3
	move.w	(place).l,d0
	beq.s	.pl
	subq.w	#1,d0
	bne.s	.p2
	add.l	#$10000,d3		; the second line's block
	bra.s	.pl
.p2:	sub.l	#$10000,d3		; up to the first line's: tex names two blocks, a picture is three long
	btst	#0,d4
	beq.s	.pl
	sub.l	#$10000,d3
.pl:
	lea	(ADR).l,a3
	lea	.back(pc),a6
	lea	seqs(pc),a5
	btst	#0,d4
	bne.s	.scr
	move.l	d3,(UNIT+$50).l		; tex: this block and the next one
	move.w	#1,d3
	lea	(UNIT+$5E).l,a3
	lea	ND*4(a5),a5
.scr:	move.l	(a5,d7.w*4),a5
	nop
	jmp	(a5)
.back:	nop
	moveq	#1,d7
	cmp.w	#1,(place).l
	beq.s	.n1
	move.l	a2,a5
	lea	(SH).l,a3
	bsr	cmp16
.n1:	cmp.w	#2,(place).l
	beq.s	.n2
	lea	64(a2),a5
	lea	(SH+64).l,a3
	bsr	cmp16
.n2:	moveq	#2,d7
	move.l	a4,a5
	lea	(SH).l,a3
	bsr	cmp16
	bsr	cmp16
	cpushl	dc,(a4)			; (the next turn has the same memory by another address)
	lea	64(a4),a5
	cpushl	dc,(a5)
	addq.l	#1,d5
	cmp.l	#TURNS,d5
	bne	turn
	moveq	#3,d7
	tst.l	(ncb).l
	beq	fail
	bra	pass
shadow:	sub.l	a4,d0
	lea	(SH).l,a3
	add.l	d0,a3
	moveq	#W-1,d0
.s:	move.b	(a5)+,(a3)+
	dbra	d0,.s
	rts
cmp16:	moveq	#15,d1
.c:	move.l	(a5)+,d0
	cmp.l	(a3)+,d0
	bne.s	.bad
	dbra	d1,.c
	rts
.bad:	move.l	d5,(LOGREG).l
	move.l	a0,(LOGREG).l
	move.l	a1,(LOGREG).l
	subq.l	#4,a5
	move.l	a5,(LOGREG).l
	move.l	d0,(LOGREG).l
	move.l	-(a3),(LOGREG).l
	bra	fail
; \1 size of the naming store, \2 the distance
one	macro
	cnop	0,16
\1\<K>:	storeq	8,ind+0
	rept	\2
	add.l	d6,d6
	endr
	move.\1	d3,(a3)
	rept	(\2)&7
	add.l	d6,d6
	endr
	storeq	9,ind+1
	nop
	jmp	(a6)
	endm
K	set	0
	rept	ND
	one	l,K
K	set	K+1
	endr
K	set	0
	rept	ND
	one	w,K
K	set	K+1
	endr
ent	macro
	dc.l	\1\<K>
	endm
	cnop	0,4
seqs:
K	set	0
	rept	ND
	ent	l
K	set	K+1
	endr
K	set	0
	rept	ND
	ent	w
K	set	K+1
	endr
ncb:	dc.l	0
place:	dc.w	0
