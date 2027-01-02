; SPDX-License-Identifier: GPL-2.0-or-later
; T087: accesses to a line that is on its way, and beside it, while wide loads of other lines keep the cache busy.
; Failure number: the turn; logged: access, delay, got, expected.
; A byte of the line F is read: it comes in, the 16 bytes that hold this byte first.  Then come 0 to 63 loads of W bytes at any address of
; the lines G, which are here, sometimes one clock more, and then the access; 12 more such loads follow.  Odd turns: the fill begins with the line's second 16 bytes, so its first come last.
; The accesses, in turn:
;  0 LOAD the last 8 bytes of F	1 STORE there	2 STORE the first 8 bytes of F	3 FMOVE.D from the last	4 FMOVE.D to them
;  5 long word store, then LOAD	6 STORE over the end of F, the next line is here	7 STORE into G, then LOAD from there
; (7: G+165, which the other loads leave alone)
;  8 STORE, then LOAD of F's last 8 bytes (one over its first half)	(W = 16: 16 bytes in place of 8)
; All lines in write-through mode, then all in copyback mode.  The sum of all loads, the lines and then memory must be right.
; tb/tools/path_met.py counts the clocks between the fill's end and the access: MOVEA.L A5,A5 marks it.
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
F	equ	CA+$21000		; 64 bytes, the next line is G's first
G	equ	CA+$21040		; 256 bytes
SH	equ	CW+$8800		; the copy of F and G
SUMS	equ	CW+$9000
DEL	equ	64
OPN	equ	9
NT	equ	DEL*OPN
sum	equ	12			; the loads add up here
sum2	equ	14			; ... and here
wl	macro				; load number K of the chain
	op3	$11,vaddw,dis+3,sum,sum,16+((KK*29)&(127-W))
KK	set	KK+1
	endm
wl2	macro				; the same: eight, one a clock, from two chains, then eight, one in two clocks
	ifeq	KK&9
	op3	$11,vaddw,dis+3,sum2,sum2,16+((KK*29)&(127-W))
KK	set	KK+1
	else
	wl
	endc
	endm

	begin	WT
	lea	(F-CA).l,a0
	moveq	#320/4,d2
	bsr	fillm
	lea	(F-CA).l,a0
	lea	(SH).l,a1
	moveq	#320/4-1,d1
.c:	move.l	(a0)+,(a1)+
	dbra	d1,.c
; what the loads add up to: SUMS + 16 n for a delay of n
	lea	(SH+64).l,a3
	immq	sum,0,0,0,0
KK	set	0
	rept	12
	wl
	nop
	endr
	lea	(SUMS).l,a1
	storeq	sum,ind+1
	lea	16(a1),a1
KK	set	DEL
	rept	DEL
KK	set	KK-1
	wl
KK	set	KK-1
	nop
	storeq	sum,ind+1
	lea	16(a1),a1
	endr
	moveq	#0,d5
turn:	move.w	d5,d7
	cmp.w	#NT,d5
	bne.s	.m
	nop
	setcr	CB,dtt0
.m:	moveq	#0,d3
	move.w	d5,d3
	divu	#NT,d3
	swap	d3
	ext.l	d3
	divu	#OPN,d3
	move.w	d3,d4			; d4: the loads
	swap	d3			; d3: the access
	lea	(EXP).l,a0
	moveq	#4,d2
	bsr	fillm
	lea	(F).l,a0
	lea	(G+128).l,a3
	lea	(SH).l,a1
	lea	CW+what,a4
	move.w	(a4,d3.w*8),d0		; where its store goes
	lea	(a1,d0.w),a2
	move.w	2(a4,d3.w*8),d1		; how many bytes
	beq.s	.nc
	lea	(EXP).l,a5
	subq.w	#1,d1
.cp:	move.b	(a5)+,(a2)+
	dbra	d1,.cp
.nc:	cpushl	dc,(a0)
	tst.l	-128(a3)		; G and the line behind it are here
	tst.l	-64(a3)
	tst.l	(a3)
	tst.l	64(a3)
	loadq	8,absl
	dc.l	EXP
	fmove.d	(EXP).l,fp1
	move.l	(EXP).l,d2
	immq	sum,0,0,0,0
	immq	13,0,0,0,0
	immq	sum2,0,0,0,0
	lea	(G).l,a1
	move.l	4(a4,d3.w*8),a5
	moveq	#0,d0
	move.w	d4,d0
	muls.w	#-6,d0
	add.l	#chend,d0
	move.l	d0,a4
	moveq	#0,d0
	btst	#0,d5
	beq.s	.ev
	moveq	#16,d0
.ev:	lea	back(pc),a6
	moveq	#1,d1
	and.l	(EXP).l,d1
	lea	(a1),a3
	nop
	bra.w	.go
	cnop	0,16
.go:	tst.b	(a0,d0.l)
	tst.w	d1
	bne.s	.x1
	jmp	(a4)
	cnop	0,16
.x1:	add.l	d1,d1
	jmp	(a4)
	cnop	0,16
KK	set	0
	rept	DEL
	wl2
	endr
chend:	jmp	(a5)
mk	macro
	move.l	a5,a5
	endm
; the store goes to F + the first word, second: bytes, then the code
what:	dc.w	0,0
	dc.l	x0
	dc.w	64-W,W
	dc.l	x1
	dc.w	0,W
	dc.l	x2
	dc.w	0,0
	dc.l	x3
	dc.w	56,8
	dc.l	x4
	dc.w	56,4
	dc.l	x5
	dc.w	61,W
	dc.l	x6
	dc.w	64+165,W
	dc.l	x7
	dc.w	64-W,W
	dc.l	x8
	cnop	0,16
x0:	mk
	loadq	13,dis+0,64-W
	bra	rest
	cnop	0,16
x1:	mk
	storeq	8,dis+0,64-W
	bra	rest
	cnop	0,16
x2:	mk
	storeq	8,ind+0
	bra	rest
	cnop	0,16
x3:	mk
	fmove.d	56(a0),fp2
	bra	rest
	cnop	0,16
x4:	mk
	fmove.d	fp1,56(a0)
	bra	rest
	cnop	0,16
x5:	mk
	move.l	d2,56(a0)
	loadq	13,dis+0,64-W
	bra	rest
	cnop	0,16
x6:	mk
	storeq	8,dis+0,61
	bra	rest
	cnop	0,16
x7:	mk
	storeq	8,dis+1,165
	loadq	13,dis+1,165
	bra	rest
	cnop	0,16
x8:	mk
	storeq	8,dis+0,64-W
	loadq	13,dis+0,64-W-W/2
	bra	rest
	cnop	0,16
rest:
KK	set	0
	rept	12
	wl2
	endr
	jmp	(a6)

; what the access read, or the place it wrote
back:	storeq	13,absl
	dc.l	RES
	op3	$11,vaddw,sum2,sum,sum
	storeq	sum,absl
	dc.l	RES+32
	cmp.w	#3,d3
	bne.s	.nf
	fmove.d	fp2,(RES).l
.nf:	moveq	#W,d2
	lea	(SH+64-W).l,a1
	tst.w	d3
	beq.s	.x
	cmp.w	#5,d3
	beq.s	.x
	cmp.w	#3,d3
	beq.s	.x3
	cmp.w	#7,d3
	beq.s	.x7
	cmp.w	#8,d3
	bne.s	.lines
	lea	(SH+64-W-W/2).l,a1
	bra.s	.x
.x3:	lea	(SH+56).l,a1
	moveq	#8,d2
	bra.s	.x
.x7:	lea	(SH+64+165).l,a1
.x:	lea	(RES).l,a2
.xl:	move.b	(a2)+,d0
	move.b	(a1)+,d1
	cmp.b	d0,d1
	bne	bad
	subq.l	#1,d2
	bne.s	.xl
; F and the two lines behind it, as the cache has them
.lines:	lea	(F).l,a2
	lea	(SH).l,a1
	moveq	#192/4-1,d2
.l:	move.l	(a2)+,d0
	move.l	(a1)+,d1
	cmp.l	d0,d1
	bne	bad
	dbra	d2,.l
; the sum
	lea	(SUMS).l,a3
	moveq	#0,d0
	move.w	d4,d0
	lsl.l	#4,d0
	add.l	d0,a3
	movem.l	(a3),d0-d2/a0
	movem.l	d0-d2/a0,(RES+48).l
	movem.l	(RES+32).l,d0-d2/a0
	cmp.l	(RES+48).l,d0
	bne	bads
	cmp.l	(RES+52).l,d1
	bne	bads
	ifeq	W-16
	cmp.l	(RES+56).l,d2
	bne	bads
	cmp.l	(RES+60).l,a0
	bne	bads
	endc
	addq.l	#1,d5			; memory, every 8th
	moveq	#7,d0
	and.l	d5,d0
	bne	turn
	nop
	cpusha	dc
	lea	(F-CA).l,a2
	lea	(SH).l,a1
	moveq	#320/4-1,d2
.l2:	move.l	(a2)+,d0
	move.l	(a1)+,d1
	cmp.l	d0,d1
	bne	bad
	dbra	d2,.l2
	cmp.w	#NT*2,d5
	bne	turn
	bra	pass
bads:	move.l	(RES+48).l,d1
bad:	move.w	d3,(LOGREG).l
	swap	d3
	move.w	d4,d3
	move.l	d3,(LOGREG).l
	move.l	d0,(LOGREG).l
	move.l	d1,(LOGREG).l
	bra	fail
