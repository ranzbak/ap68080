; SPDX-License-Identifier: GPL-2.0-or-later
; T087: TEX and REX with a bus error at their byte, traced, and with an interrupt at every clock.  A handler sees the registers as they were in front of the
; instruction or as they must be behind it, never anything in between; a TEX whose load failed starts again.
; Failure number: 100 x the case + 1 the result without anything	2 no bus error, no trace or no interrupt	3 another result than without it
; 4 a register in a handler	5 PC or the address in the frame of the bus error
W	equ	16
VEC_AE	equ	h_ae
VEC_IRQ	equ	h_irq
	include	"t_path.i"
NT	equ	62			; turns: 0 nothing, 1 a bus error, 2 a trace, 3 ... the clock of the interrupt + 2
AT	equ	$20023			; the byte
R	equ	CW+$8000		; d0, d1, d17, d30, the long word in memory
REF	equ	CW+$8020		; what they must be
S	equ	CW+$8040

	begin	CB
	move.l	#h_tr,($24).l
	clr.l	(cno).l
cases:	clr.l	(turn).l
turns:	move.l	(cno).l,d0
	lsl.l	#4,d0
	lea	(tab).l,a4
	add.l	d0,a4			; the code, the code behind it, the byte of REF that changes and its value, the region
	move.l	(a4),(insn).l
	move.l	12(a4),a3
	lea	(AT&-4)(a3),a5
	move.l	#$11223344,(a5)
	cpusha	dc
	lea	(ini).l,a0
	lea	(REF).l,a1
	moveq	#4,d1
.f:	move.l	(a0)+,(a1)+
	dbra	d1,.f
	lea	(REF).l,a1
	move.w	8(a4),d1
	move.b	11(a4),(a1,d1.w)
	lea	(ini).l,a0
	dataldm	inc+0,0,2
	dataldm	inc+0,17,1
	dataldm	ind+0,30,1
	clr.l	(nev).l
	move.l	(insn).l,a6
	lea	(AT+21-5)(a3),a0	; (X 5, Y -3, Dm 7)
	move.l	#$00051234,a1
	move.l	#$FFFD8321,a2
	move.w	#$2000,d2
	move.l	(turn).l,d3
	beq.s	.go
	subq.l	#2,d3
	bhi.s	.irq
	beq.s	.trc
	move.l	a5,($F2E0).l
	nop
	bra.s	.go
.trc:	move.w	#$A000,d2
	bra.s	.go
.irq:	move.w	d3,(IRQIN).l
.go:	move.w	d2,sr
	jmp	(a6)
done:	nop
	move.w	#$2000,sr
	moveq	#0,d2
.w:	cmp.l	#3,(turn).l		; (the interrupt may still be to come)
	bcs.s	.c
	tst.l	(nev).l
	bne.s	.c
	addq.w	#1,d2
	cmp.w	#500,d2
	bne.s	.w
.c:	move.w	#$2700,sr
	move.l	#0,($F2E0).l
	nop
	tst.l	(turn).l
	beq.s	.n
	moveq	#2,d7
	cmp.l	#1,(nev).l
	bne	bad
.n:	moveq	#3,d7
	tst.l	(turn).l
	bne.s	.n3
	moveq	#1,d7
.n3:	lea	(R).l,a1
	bsr	saved
	lea	(R).l,a1
	lea	(REF).l,a0
	move.l	16(a0),16(a1)
	cmp.l	#1,(turn).l		; (a store that fails is over: the model and the bench differ in whether its byte is there)
	bne.s	.r
	cmp.w	#16,8(a4)
	bcc.s	.y
.r:	move.l	(a5),16(a1)
.y:
	moveq	#4,d1
.l:	move.l	(a0)+,d2
	move.l	(a1)+,d3
	cmp.l	d2,d3
	bne	badv
	dbra	d1,.l
	addq.l	#1,(turn).l
	cmp.l	#NT,(turn).l
	bne	turns
	addq.l	#1,(cno).l
	cmp.l	#(tab_e-tab)/16,(cno).l
	bne	cases
	bra	pass
badv:	move.l	d1,(LOGREG).l
	move.l	d2,(LOGREG).l
	move.l	d3,(LOGREG).l
bad:	move.l	(turn).l,(LOGREG).l
	move.l	(cno).l,d1
	addq.l	#1,d1
	mulu.w	#100,d1
	add.l	d1,d7
	bra	fail

; d0, d1, d17, d30 to (a1)
saved:	move.l	a0,-(sp)
	move.l	a1,a0
	datastm	0,2,inc+0
	datastm	17,1,inc+0
	datastm	30,1,ind+0
	move.l	(sp)+,a0
	rts
; the registers in a handler (behind five saved registers): as in front of the instruction, or behind it
state:	lea	(S).l,a1
	bsr	saved
	lea	(ini).l,a0
	move.l	2+24(sp),d2
	cmp.l	(insn).l,d2
	beq.s	.c
	cmp.l	#done,d2		; (done lies behind .go, the instructions behind both)
	bcs.s	.c
	lea	(REF).l,a0
.c:	moveq	#3,d1
.l:	cmpm.l	(a0)+,(a1)+
	dbne	d1,.l
	beq.s	.k
	moveq	#4,d7
	bra	bad
.k:	rts
SR5	reg	d1-d2/a0-a1/a6
h_ae:	movem.l	SR5,-(sp)
	move.l	#0,($F2E0).l
	nop
	addq.l	#1,(nev).l
	bsr	state
	moveq	#5,d7
	move.l	$14+20(sp),d2		; the address
	lea	(AT)(a3),a0
	cmp.l	a0,d2
	bne	bad
	btst	#0,$C+20(sp)		; the SSW: a read?
	beq.s	.e
	move.l	2+20(sp),d2
	cmp.l	(insn).l,d2
	bne	bad
.e:	movem.l	(sp)+,SR5
	rte
h_irq:	movem.l	SR5,-(sp)
	move.w	#0,(IPLREG).l
	addq.l	#1,(nev).l
	bsr	state
	movem.l	(sp)+,SR5
	rte
h_tr:	movem.l	SR5,-(sp)
	bsr	state
	move.l	2+20(sp),d2
	cmp.l	4(a4),d2
	bne.s	.e
	addq.l	#1,(nev).l
	and.w	#$7FFF,20(sp)
.e:	movem.l	(sp)+,SR5
	rte

c1:	tex	0,1,2,0,1
c1e:	jmp	(done).l
c2:	tex	0,1,2,17,30
c2e:	jmp	(done).l
c3:	rex	1,0,1,2,17
c3e:	jmp	(done).l
c4:	rex	30,0,1,2,0
c4e:	jmp	(done).l
	cnop	0,4
ent	macro
	dc.l	\1,\1e
	dc.w	\2,\3
	dc.l	\4
	endm
tab:	ent	c1,7,$44,0
	ent	c2,15,$44,0
	ent	c3,19,$7D,0
	ent	c4,19,$96,0
	ent	c1,7,$44,CA
	ent	c3,19,$7D,CA
tab_e:
cno:	dc.l	0
turn:	dc.l	0
insn:	dc.l	0
nev:	dc.l	0
ini:	dc.l	7,$5A6B7C7D,7,$69788796,$11223344
