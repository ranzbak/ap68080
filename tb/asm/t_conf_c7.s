; SPDX-License-Identifier: GPL-2.0-or-later
; doc/ISA.md C7: branches with an odd displacement.  68040: address error at the branch (format $2, the target without its bit 0
; in the frame), taken or not, nothing pushed or counted.  68080: Bcc, BRA and BSR go 128 bytes further ($FF is the long form on
; both); DBcc goes to the even address and counts with 32 bits.
	include	"asm/conf.i"
base	equ	BUF+$400		; the branch; everything round it is ILLEGAL
in	set	0			; D1 before it, and behind it on a 68080
cnt	set	0
; three words, how many bytes the branch has, SR, the address in the 68040's address error frame minus the branch's (0: no
; address error, both do the same), as a 68080: format and vector, stacked PC minus the branch's address, bytes pushed
br	macro
	dc.w	\1,\2,\3,\4,\5,\6,\7,\8,\9
	dc.l	in,cnt
	endm
TKN	equ	$84			; TRAP #1, at the target

start:	lea	tab(pc),a6
next:	tst.w	(a6)
	beq	pass
	addq.w	#1,(num).l
	lea	(BUF).l,a0
	move.w	#$3FF,d0
.f:	move.w	#$4AFC,(a0)+
	dbf	d0,.f
	lea	(base).l,a1
	move.w	14(a6),d0
	move.w	#$4E41,-2(a1,d0.w)
	move.l	(a6),(a1)
	move.w	4(a6),4(a1)
	move.w	6(a6),d0
	move.w	#$4E40,(a1,d0.w)
	cpusha	bc
	lea	(USTK).l,a0
	move.l	a0,usp
	clr.l	-4(a0)
	move.l	18(a6),d1
	move.l	#back,(ret).l
	lea	(SSTK).l,sp
	clr.w	-(sp)
	move.l	a1,-(sp)
	move.w	8(a6),-(sp)
	rte
back:	moveq	#0,d2			; D2: this core has an address error here
	tst.w	(x80).l
	bne.s	.n
	move.w	10(a6),d2
.n:	moveq	#0,d0
	moveq	#0,d1
	move.w	(fsr).l,d0
	move.w	8(a6),d1
	bsr	same
	move.w	(fvec).l,d0
	move.w	12(a6),d1
	tst.w	d2
	beq.s	.v
	move.w	#$200C,d1
.v:	bsr	same
	move.l	(fpc).l,d0
	sub.l	#base,d0
	move.w	14(a6),d1
	ext.l	d1
	tst.w	d2
	beq.s	.p
	moveq	#0,d1
.p:	bsr	same
	move.l	(regs+4).l,d0
	move.l	22(a6),d1
	tst.w	(x80).l
	bne.s	.d
	move.l	18(a6),d1
.d:	bsr	same
	move.l	(rusp).l,d0
	moveq	#0,d1
	move.w	16(a6),d1
	tst.w	d2
	beq.s	.s
	moveq	#0,d1
.s:	neg.l	d1
	add.l	#USTK,d1
	bsr	same
	cmp.l	#USTK,d0
	beq.s	.e
	move.l	(USTK-4).l,d0
	moveq	#0,d1
	move.w	6(a6),d1
	add.l	#base,d1
	bsr	same
.e:	tst.w	d2
	beq.s	.x
	move.l	(fea).l,d0
	move.w	d2,d1
	ext.l	d1
	add.l	#base,d1
	bsr	same
.x:	lea	26(a6),a6
	bra	next
same:	cmp.l	d1,d0
	bne	fail
	rts

F	equ	$4AFC
tab:	br	$6001,F,F,2,$0000,2,TKN,$84,0		; BRA, the four ends
	br	$607F,F,F,2,$0000,$80,TKN,$102,0
	br	$6081,F,F,2,$001F,-$7E,TKN,-$FC,0
	br	$60FD,F,F,2,$0000,-2,TKN,-$80,0
	br	$6135,F,F,2,$0004,$36,TKN,$B8,4		; BSR
	br	$61C3,F,F,2,$0000,-$3C,TKN,-$BA,4
	br	$6101,F,F,2,$4000,2,$2024,$82,4		; ... with T0: the trace has the target
	br	$6601,F,F,2,$4004,2,RAN,4,0		; BNE not taken, with T0: no trace
	br	$6701,F,F,2,$8004,2,$2024,$82,0		; BEQ taken, with T1
; each condition, taken and not
cc	macro
	br	$6001+(\1<<8),F,F,2,\2,2,TKN,$84,0
	br	$60FD+(\1<<8),F,F,2,\3,-2,RAN,4,0
	endm
	cc	2,0,1
	cc	3,4,0
	cc	4,0,1
	cc	5,1,0
	cc	6,0,4
	cc	7,4,0
	cc	8,0,2
	cc	9,2,0
	cc	10,0,8
	cc	11,8,0
	cc	12,10,8
	cc	13,2,0
	cc	14,0,12
	cc	15,4,0
	; DBcc
in	set	$00010000
cnt	set	$0000FFFF
	br	$51C9,$0021,F,4,0,$22,TKN,$24,0		; the low half ends, the register does not
in	set	0
cnt	set	-1
	br	$51C9,$0021,F,4,0,$22,RAN,6,0
in	set	1
cnt	set	0
	br	$51C9,$FFE1,F,4,$1F,-$1E,TKN,-$1C,0
in	set	$80000000
cnt	set	$7FFFFFFF
	br	$56C9,$0009,F,4,4,$A,TKN,$C,0		; DBNE, not true
in	set	$12340000
cnt	set	$12340000
	br	$57C9,$0009,F,4,4,$A,RAN,6,0		; DBEQ, true: not counted
	; the same on both: odd displacements of 16 and 32 bits, $FF, even ones
in	set	0
cnt	set	0
	br	$60FF,0,$21,6,0,0,$200C,0,0
	br	$6000,$0021,F,4,0,0,$200C,0,0
	br	$6100,$0021,F,4,0,0,$200C,0,0
	br	$6700,$0021,F,4,0,0,$200C,0,0		; not taken
	br	$60FF,0,$20,6,0,0,TKN,$24,0
	br	$6120,F,F,2,0,0,TKN,$24,4
	dc.w	0
