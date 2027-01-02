; SPDX-License-Identifier: GPL-2.0-or-later
; T087: VMOVE8, VMOVE16 and the masked and counted ones with a bus error in any long word around source and destination, traced, and with an interrupt at every
; clock.  What a handler sees: in front of the instruction both address registers as they were, behind it as they must be; nothing in between, also where both
; addresses are of one register.  A move whose load failed starts again: all as without the error.  (A store that fails is over: memory is not compared then.)
; Failure number: 100 x the case + 1 a0 or a1 in a handler (logged: PC, a0, a1, what they should be)	2 no trace behind it, or no interrupt
; 3 the result (logged: its place, want, have)	4 a load that failed, but PC is not the instruction's	5 fewer than 3 long words with an error.
; 6 the size in the SSW of a load that failed: a line for a plain VMOVE16 between two places in memory (m1-m8, m20), else a long word
; Not for LOCK=1: the model takes a bus error anywhere in a wide load for one of its first long word
; Logged at a failure: the turn (0 none, 1-32 a bus error, 33 traced, 34 ... the clock of the interrupt + 33).
W	equ	16
VEC_AE	equ	h_ae
VEC_IRQ	equ	h_irq
	include	"t_path.i"
NT	equ	90			; turns
NM	equ	32			; long words of memory
INI	equ	CW+$8000
R	equ	CW+$8200		; a0, a1, v1, memory
REF	equ	CW+$8400

	begin	CB
	move.l	#h_tr,($24).l
	lea	(INI).l,a0
	move.l	#NM+8,d2
	bsr	fillm
	lea	(INI).l,a0		; bytes of 0 and pixels of $F81F for the masks
	moveq	#NM/4+1,d1
.i:	clr.b	1(a0)
	move.w	#$F81F,6(a0)
	clr.b	11(a0)
	move.b	#$F8,13(a0)
	lea	16(a0),a0
	dbra	d1,.i
	clr.l	(cno).l
cases:	clr.l	(turn).l
	clr.l	(errs).l
turns:	move.l	(cno).l,d0
	lsl.l	#4,d0
	lea	(tab).l,a4
	add.l	d0,a4			; the code, the code behind it, a0 and a1 behind it, memory
	move.l	(a4),(insn).l
	move.l	4(a4),(next).l
	move.l	12(a4),a3		; the region
	lea	(INI).l,a0
	move.l	a3,a1
	moveq	#NM-1,d1
.f:	move.l	(a0)+,(a1)+
	dbra	d1,.f
	vloadm	inc+0,1,1
	vloadm	inc+0,20,1
	cpusha	dc
	lea	$21(a3),a0
	lea	$51(a3),a1
	move.l	a0,(old).l
	move.l	a1,(old+4).l
	move.w	8(a4),d0
	lea	(a0,d0.w),a2
	move.l	a2,(new).l
	move.w	10(a4),d0
	lea	(a1,d0.w),a2
	move.l	a2,(new+4).l
	clr.l	(nev).l
	clr.l	(wf).l
	moveq	#11,d0			; the count
	move.l	(insn).l,a6
	move.l	(turn).l,d1
	beq.s	.go
	cmp.w	#33,d1
	bhi.s	.irq
	beq.s	.trc
	move.l	a3,d2			; a bad long word
	lsl.l	#2,d1
	lea	-4(a3,d1.l),a2
	move.l	a2,($F2E0).l
	nop
	bra.s	.go
.irq:	sub.w	#33,d1
	move.w	d1,(IRQIN).l
.go:	move.w	#$2000,sr
	jmp	(a6)
.trc:	move.w	#$A000,sr
	jmp	(a6)
done:	nop
	move.l	a0,(R).l
	move.l	a1,(R+4).l
	lea	(R+8).l,a2
	vstorem	1,1,ind+2
	move.w	#$2000,sr
	moveq	#0,d2
.w:	cmp.w	#34,(turn+2).l		; (the interrupt may still be to come)
	bcs.s	.c
	tst.l	(nev).l
	bne.s	.c
	addq.w	#1,d2
	cmp.w	#500,d2
	bne.s	.w
.c:	move.w	#$2700,sr
	moveq	#2,d7
	cmp.w	#33,(turn+2).l
	bcs.s	.m
	cmp.l	#1,(nev).l
	bne	bad
.m:	move.l	#0,($F2E0).l
	nop
	lea	(R+24).l,a1
	move.l	a3,a0
	moveq	#NM-1,d1
	tst.l	(wf).l
	bne.s	.rn			; (the model leaves other bytes in the long word that failed)
.r:	move.l	(a0)+,(a1)+
	dbra	d1,.r
.rn:
	lea	(R).l,a0
	lea	(REF).l,a1
	moveq	#NM+5,d1
	tst.l	(turn).l
	bne.s	.cmp
.cr:	move.l	(a0)+,(a1)+
	dbra	d1,.cr
	moveq	#1,d7			; a0, a1 without anything
	move.l	(new).l,d2
	cmp.l	(REF).l,d2
	bne	bad
	move.l	(new+4).l,d2
	cmp.l	(REF+4).l,d2
	bne	bad
	bra.s	.nt
.cmp:	moveq	#3,d7
	tst.l	(wf).l
	beq.s	.cl
	moveq	#5,d1			; (the registers only)
.cl:	move.l	(a1)+,d2
	move.l	(a0)+,d3
	cmp.l	d2,d3
	bne	badv
	dbra	d1,.cl
.nt:	addq.l	#1,(turn).l
	cmp.l	#33,(turn).l
	bne.s	.n1
	moveq	#5,d7			; at least the long words of one operand
	cmp.l	#3,(errs).l
	bcs	bad
.n1:	cmp.l	#NT,(turn).l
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

; a0, a1 at the PC in the frame (behind two saved registers)
state:	move.l	2+12(sp),d2
	lea	(old).l,a2
	cmp.l	(insn).l,d2
	beq.s	.o
	cmp.l	#done,d2		; (done lies behind .go, the instructions behind both)
	bcs.s	.o
	lea	(new).l,a2
.o:	cmp.l	(a2),a0
	bne.s	.x
	cmp.l	4(a2),a1
	beq.s	.k
.x:	move.l	d2,(LOGREG).l
	move.l	a0,(LOGREG).l
	move.l	a1,(LOGREG).l
	move.l	(a2),(LOGREG).l
	move.l	4(a2),(LOGREG).l
	moveq	#1,d7
	bra	bad
.k:	rts
h_ae:	movem.l	d2/a2,-(sp)
	move.l	#0,($F2E0).l
	nop
	addq.l	#1,(errs).l
	bsr	state
	btst	#0,$C+8(sp)		; the SSW: a read?
	beq.s	.w
	moveq	#4,d7
	cmp.l	(insn).l,d2
	bne	bad
	moveq	#6,d7
	move.w	$C+8(sp),d2
	and.w	#$60,d2
	cmp.l	#m9,(insn).l
	bcs.s	.ln
	cmp.l	#m20,(insn).l
	beq.s	.ln
	tst.w	d2
	bne	bad
	bra.s	.e
.ln:	cmp.w	#$60,d2
	bne	bad
	bra.s	.e
.w:	move.l	#1,(wf).l
.e:	movem.l	(sp)+,d2/a2
	rte
h_irq:	movem.l	d2/a2,-(sp)
	move.w	#0,(IPLREG).l
	addq.l	#1,(nev).l
	bsr	state
	movem.l	(sp)+,d2/a2
	rte
h_tr:	movem.l	d2/a2,-(sp)
	bsr	state
	cmp.l	(next).l,d2
	bne.s	.e
	addq.l	#1,(nev).l
	and.w	#$7FFF,8(sp)
.e:	movem.l	(sp)+,d2/a2
	rte

mv	macro				; label, instruction, its operands
\1:	\2	\3,\4,\5
\1e:	jmp	(done).l
	endm
mc	macro
\1:	\2	0,\3,\4
\1e:	jmp	(done).l
	endm
	mv	m1,vmove16,inc+0,inc+1
	mv	m2,vmove16,dec+0,dec+1
	mv	m3,vmove16,inc+0,inc+0
	mv	m4,vmove16,dec+0,dec+0
	mv	m5,vmove16,inc+0,dec+0
	mv	m6,vmove16,dec+0,inc+0
	mv	m7,vmove16,ind+0,inc+0
	mv	m8,vmove16,inc+0,ind+0
	mv	m9,vmove8,inc+0,dec+1
	mv	m10,vmove8,dec+0,inc+0
	mv	m11,vmove8,dec+0,dec+0
	mv	m12,vmove16bm,inc+0,inc+1
	mv	m13,vmove16wm,dec+0,ind+1
	mc	m14,vmove16c,ind+0,ind+1
	mc	m15,vmove16cbm,ind+0,ind+1
	mv	m16,vmove16,20,inc+1
	mv	m17,vmove16bm,20,dec+1
	mv	m18,vmove16,inc+0,1
	mv	m19,vmove16,dec+0,1
	mv	m20,vmove16,dis+0,dec+0,16
	cnop	0,4
ent	macro
	dc.l	\1,\1e
	dc.w	\2,\3
	dc.l	\4
	endm
tab:	ent	m1,16,16,$20000
	ent	m2,-16,-16,$20000
	ent	m3,16,0,$20000
	ent	m4,-16,0,$20000
	ent	m5,-16,0,$20000
	ent	m6,16,0,$20000
	ent	m7,16,0,$20000
	ent	m8,16,0,$20000
	ent	m9,8,-8,$20000
	ent	m10,8,0,$20000
	ent	m11,-8,0,$20000
	ent	m12,16,16,$20000
	ent	m13,-16,0,$20000
	ent	m14,0,0,$20000
	ent	m15,0,0,$20000
	ent	m16,0,16,$20000
	ent	m17,0,-16,$20000
	ent	m18,16,0,$20000
	ent	m19,-16,0,$20000
	ent	m20,-16,0,$20000
	ent	m1,16,16,CA+$20000	; copyback
	ent	m5,-16,0,CA+$20000
	ent	m9,8,-8,CA+$20000
	ent	m12,16,16,CA+$20000
tab_e:
cno:	dc.l	0
turn:	dc.l	0
errs:	dc.l	0
insn:	dc.l	0
next:	dc.l	0
old:	dc.l	0,0
new:	dc.l	0,0
nev:	dc.l	0
wf:	dc.l	0
