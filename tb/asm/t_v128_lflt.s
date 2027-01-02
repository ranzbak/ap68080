; SPDX-License-Identifier: GPL-2.0-or-later
; T087: a bus error in any long word of a register list that is loaded (ADDRLDM, DATALDM, VLOADM).  The instruction starts again after the handler, so a base or an
; index that is on the list, and A7, must still have their old values then: every register has to end as without the error.
; Not for LOCK=1: the model loads no register of a list that fails, the core those in front of the error, as MOVEM does
; Failure number: 100 x the case + 1 not one error	2 its frame is not on the old stack	3 a register (logged: 175 - its place in the results, want, have; at 1 the long word, 1, the errors)
W	equ	16
VEC_AE	equ	h_ae
VEC_IRQ	equ	unexp
	include	"t_path.i"
M	equ	$20000			; not cached: each long word has an access of its own
INI	equ	CW+$8000		; registers before
R	equ	CW+$9000		; ... behind: D0-D7, A0-A7, B0-B7, D8-D31, V0-V31
REF	equ	CW+$A000		; ... without an error
NR	equ	176

	begin	CB
	lea	(INI).l,a0
	move.l	#NR,d2
	bsr	fillm
	lea	(M).l,a0		; every value may be a stack
	move.l	#CW+$6000,d0
	moveq	#63,d1
.m:	move.l	d0,(a0)+
	add.l	#16,d0
	dbra	d1,.m
	clr.l	(cno).l
cases:	move.l	#-1,(k).l		; without an error first
runs:	moveq	#0,d0
	move.l	(k).l,d1
	bmi.s	.n
	move.l	d1,d0
	lsl.l	#2,d0
	add.l	#M,d0
.n:	move.l	d0,($F2E0).l
	nop
	clr.l	(nf).l
	lea	(INI+64).l,a0
	addrldm	inc+0,8,8
	dataldm	inc+0,8,24
	vloadm	inc+0,0,32
	lea	(tab).l,a0
	move.l	(cno).l,d0
	lsl.l	#3,d0
	move.l	(a0,d0.l),(go).l
	movem.l	(INI).l,d0-d7/a0-a6
	move.l	(go).l,-(sp)
	rts
done:	movem.l	d0-d7/a0-a7,(R).l
	lea	(STK).l,sp
	lea	(R+64).l,a0
	addrstm	8,8,inc+0
	datastm	8,24,inc+0
	vstorem	0,32,inc+0
	lea	(R).l,a0
	lea	(REF).l,a1
	move.w	#NR-1,d1
	move.l	(cno).l,d7
	addq.l	#1,d7
	mulu.w	#100,d7
	tst.l	(k).l
	bpl.s	.cmp
.cp:	move.l	(a0)+,(a1)+
	dbra	d1,.cp
	addq.l	#1,d7
	tst.l	(nf).l
	bne	fail
	bra.s	.next
.cmp:	addq.l	#1,d7
	move.l	(nf).l,d3
	moveq	#1,d2
	move.l	(k).l,d1
	cmp.l	d2,d3
	bne	bad
	addq.l	#2,d7
.c:	move.l	(a1)+,d2
	move.l	(a0)+,d3
	cmp.l	d2,d3
	bne	bad
	dbra	d1,.c
.next:	addq.l	#1,(k).l
	lea	(tab).l,a0
	move.l	(cno).l,d0
	lsl.l	#3,d0
	move.l	4(a0,d0.l),d0
	cmp.l	(k).l,d0
	bne	runs
	addq.l	#1,(cno).l
	cmp.l	#(tab_e-tab)/8,(cno).l
	bne	cases
	bra	pass
bad:	move.l	d1,(LOGREG).l
	move.l	d2,(LOGREG).l
	move.l	d3,(LOGREG).l
	bra	fail

h_ae:	addq.l	#1,(nf).l
	move.l	#0,($F2E0).l
	nop
	cmp.l	#STK-60,sp		; (format 7: 60 bytes)
	beq.s	.r
	moveq	#2,d7
	bra	fail
.r:	rte

c1:	lea	(M).l,a0
	addrldm	ind+0,0,8
	jmp	(done).l
c2:	lea	(M).l,a3
	addrldm	inc+3,0,8
	jmp	(done).l
c3:	lea	(M+32).l,a3
	addrldm	dec+3,0,8
	jmp	(done).l
c4:	lea	(M-100).l,a2
	addrldm	dis+2,0,16,100
	jmp	(done).l
c5:	lea	(M-32).l,a1
	move.l	#32,a4
	addrldm	idx+1,0,8,$C800		; 0(a1,a4.l)
	jmp	(done).l
c6:	lea	(M-64).l,a0
	moveq	#64,d3
	dataldm	idx+0,0,16,$3800	; 0(a0,d3.l)
	jmp	(done).l
c7:	lea	(M).l,a0
	vloadm	inc+0,3,4
	jmp	(done).l
c8:	lea	(M+32).l,a0
	vloadm	dec+0,30,2
	jmp	(done).l
c9:	lea	(pt).l,a0
	addrldm	ind+0,10,1		; b2
	addrldm	ahi+ind+2,8,8
	jmp	(done).l
c10:	lea	(pt).l,a0
	addrldm	ind+0,10,1
	addrldm	ahi+inc+2,6,10
	jmp	(done).l
c11:	lea	(pt+4).l,a0
	addrldm	ind+0,10,1
	addrldm	ahi+dec+2,8,8
	jmp	(done).l
c12:	lea	(M).l,a0
	dataldm	ind+0,4,28
	jmp	(done).l
	cnop	0,4
pt:	dc.l	M,M+32
tab:	dc.l	c1,8,c2,8,c3,8,c4,16,c5,8,c6,16,c7,16,c8,8,c9,8,c10,10,c11,8,c12,28
tab_e:
cno:	dc.l	0
k:	dc.l	0
nf:	dc.l	0
go:	dc.l	0
