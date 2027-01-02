; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: pairs whose first instruction is a store, MOVEA.L Rn,An, NEG or NOT, or ends with a store of its own (MOVE from memory to memory, PEA):
; doc/ARCHITECTURE.md section 4, PAIR_ST, PAIR_MA, PAIR_LU, PAIR_UN.  A divide in front of every place lets the instructions behind it gather in the queue;
; every place comes with none and with one more in front, so both ways to pair them are there, and three times, for the caches.
;
;   1-39     an access error of the first one: nothing of either has happened, the stacked PC is the first one's
;   41-59    ... of the second one, or of the one behind the pair: the first has its effect, once; the stacked PC is the second one's
;   61-99    another exception right behind a store: the store has happened, and the exception is that instruction's
;   101-199  a store into the code of the second one (it is not done as it was before), of the next one, and of the one behind that
;   201,202  T1: every instruction of a run of pairs, one exception each, in order; 203 T0: the taken branches behind a store only
;   211,212  an interrupt 1 to 128 clocks after it is asked for, in such a run: the stacked PC, the registers and the memory agree
;   301-399  MOVEA.L beside an address: what An has, as a base, an index and an operand; Rn changed right in front, and by the second one
;   401-499  the store's data for loads behind it, at once and later
;   501-520  values and flags of NEG, NEGX, NOT and of both of a pair
;   601-606  the pairs are there: counted by the bench (its options are in $F2E8)
;   998      an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IPLREG	equ	$F110
IPLDLY	equ	$F148
OPTS	equ	$F2E8
PAIRS	equ	$F2F8
NOMEM	equ	$0AC96B00
WP	equ	$02000100
BUF	equ	$20000
SRC	equ	$20100

full	macro				; the queue fills
	divu.l	d6,d4
	endm

	org	0
	dc.l	$1F000,start
	dc.l	h_acc,h_exc,h_exc,h_exc		; 2 access, 3 address, 4 illegal, 5 divide by zero
	rept	3
	dc.l	unexp
	endr
	dc.l	h_trc				; 9
	rept	16
	dc.l	unexp
	endr
	dc.l	h_irq				; 26
	rept	5
	dc.l	unexp
	endr
	dc.l	h_exc,h_user			; 32, 33
	rept	222
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	cinva	bc
	movec	d0,cacr
	move.l	#$0200C004,d0			; $02xxxxxx is write protected
	movec	d0,dtt1
	moveq	#3,d6
	moveq	#2,d5
again:

;------------------------------------------------ access errors
flt1	macro				; first, second, d1 then, 0 or 1: the one that fails; what must give Z then
	addq.w	#1,d7
	moveq	#11,d1
	moveq	#33,d3
	lea	(NOMEM).l,a0
	lea	(BUF).l,a1
	lea	(WP).l,a2
	lea	(SRC).l,a3
	move.l	#$12345678,(a3)
	clr.l	(a1)
	move.l	a1,a6
	lea	(.p\@,pc),a4
	ifne	\4
	lea	(.q\@,pc),a4
	endc
	lea	(.r\@,pc),a5
	bra	.s\@
	cnop	0,16
.s\@:	full
	ifne	n
	moveq	#44,d2
	endc
.p\@:	\1
.q\@:	\2
	addq.l	#1,d3
	addq.l	#1,d3
	bra	fail
.r\@:	cmp.w	#\3,d1
	bne	fail
	cmp.w	#33,d3
	bne	fail
	\5
	bne	fail
	endm
flt	macro
n	set	0
	flt1	<\1>,<\2>,<\3>,<\4>,<\5>
n	set	1
	flt1	<\1>,<\2>,<\3>,<\4>,<\5>
	endm

	moveq	#0,d7
	flt	<move.l d0,(a2)>,<addq.l #5,d1>,11,0,<cmp.l #WP,a2>
	flt	<move.w d0,-(a2)>,<addq.l #5,d1>,11,0,<cmp.l #WP,a2>
	flt	<addq.b #1,(4,a2)>,<moveq #5,d1>,11,0,<tst.l (a1)>
	flt	<clr.l (a2)+>,<addq.l #4,a3>,11,0,<cmp.l #SRC,a3>
	flt	<move.l (a3)+,(a2)+>,<addq.l #5,d1>,11,0,<cmp.l #SRC,a3>
	flt	<move.l (a3)+,(a2)+>,<addq.l #4,a1>,11,0,<cmp.l #BUF,a1>
	flt	<move.b -(a3),(4,a2)>,<bne fail>,11,0,<cmp.l #SRC,a3>
	flt	<move.l d1,(a2)>,<bne fail>,11,0,<cmp.l #WP,a2>
	flt	<move.l a3,a1>,<move.l d0,(a2)+>,11,1,<cmp.l a1,a3>
	flt	<move.l a3,a1>,<move.l (a0)+,d1>,11,1,<cmp.l a1,a3>
	flt	<neg.l d1>,<move.l (a0),d3>,-11,1,<tst.l (a1)>
	flt	<not.w d1>,<move.l d3,(a2)>,$FFF4,1,<tst.l (a1)>
	move.w	#40,d7
	flt	<addq.l #1,(a1)>,<move.l (a0),d1>,11,1,<cmp.l #1,(a1)>	; (two addresses: the second one goes alone)
	flt	<move.l (a3)+,(a6)+>,<move.l (a0),d1>,11,1,<cmp.l #$12345678,(a1)>
	flt	<move.l d3,(a1)>,<move.l d3,(a2)>,11,1,<cmp.l #33,(a1)>

;------------------------------------------------ another exception behind the store
exc1	macro				; store, exception, its vector, 1: the stacked PC is the next instruction's
	addq.w	#1,d7
	lea	(BUF).l,a2
	lea	(SRC).l,a3
	lea	($33333333).l,a0
	move.l	#$12345678,d3
	move.l	d3,(a3)
	clr.l	(a2)
	moveq	#0,d1
	lea	(.r\@,pc),a5
	bra	.s\@
	cnop	0,16
.s\@:	full
	ifne	n
	moveq	#44,d2
	endc
	\1
.q\@:	\2
	bra	fail
.r\@:	cmp.l	#$12345678,d1			; what the memory had in the handler
	bne	fail
	cmp.w	#4*\3,d0
	bne	fail
	ifne	\3-3
	cmp.l	#.q\@+2*\4,d2
	bne	fail
	endc
	endm
exc	macro
n	set	0
	exc1	<\1>,<\2>,<\3>,<\4>
n	set	1
	exc1	<\1>,<\2>,<\3>,<\4>
	endm
	move.w	#60,d7
	exc	<move.l d3,(a2)>,<trap #0>,32,1
	exc	<move.l (a3),(a2)>,<trap #0>,32,1
	exc	<add.l d3,(a2)>,<illegal>,4,0
	exc	<move.l (a3)+,(a2)+>,<illegal>,4,0
	exc	<move.l d3,(a2)>,<jmp (a0)>,3,0
	exc	<or.l d3,(a2)>,<divu.w d1,d2>,5,1
	exc	<move.l (a3),(a2)+>,<divu.w d1,d2>,5,1
	exc	<eor.l d3,(a2)+>,<tst.l (NOMEM).l>,2,0

;------------------------------------------------ into code
smc1	macro				; the store (of d1, or its copy at a3, or of 1 << 9 more: d3), what is between, 1: d0 is what is added
	addq.w	#1,d7
	moveq	#0,d0
	moveq	#0,d2
	move.w	#$5080,d1			; ADDQ.L #n,D0, n from 1 to 7, and it adds up
	move.w	#$0200,d3
	lea	(SRC).l,a3
	lea	(.t\@,pc),a0
	move.w	d1,(a0)				; #8
	bra	.s\@
	cnop	0,64
	dcb.w	\3,$4E71
.s\@:	add.w	#$0200,d1
	move.w	d1,(a3)
	lea	(.t\@,pc),a0
	full
	ifne	n
	moveq	#44,d2
	endc
	\1
	\2
.t\@:	addq.l	#8,d0
	addq.l	#1,d2
	cmp.w	#$5E80,d1
	bne	.s\@
	cmp.l	#28,d0
	bne	fail
	endm
smc	macro
n	set	0
	smc1	<\1>,<\2>,<\3>
n	set	1
	smc1	<\1>,<\2>,<\3>
	endm
smcs	macro
	smc	<\1>,,\2
	smc	<\1>,<addq.l #1,d2>,\2
	smc	<\1>,<moveq #0,d2>,\2+1
	endm
	move.w	#100,d7
pl	set	0
	rept	4
	smcs	<move.w d1,(a0)>,pl
	smcs	<add.w d3,(a0)>,pl
	smcs	<move.w (a3),(a0)>,pl
	smcs	<move.w (a3)+,(a0)+>,pl+1
pl	set	pl+7
	endr

;------------------------------------------------ trace, interrupt
	move.w	#201,d7				; (a2) and d2 count in turn
	lea	(BUF).l,a2
	clr.l	(a2)
	moveq	#0,d0
	moveq	#0,d2
	lea	(.t0,pc),a4
	full
	move.w	#$A000,sr
.t0:	rept	12
	addq.l	#1,(a2)
	addq.l	#1,d2
	endr
	move.w	#$2700,sr
	cmp.w	#25,d0
	bne	fail
	cmp.l	#12,(a2)
	bne	fail
	cmp.w	#12,d2
	bne	fail

	move.w	#202,d7				; a3 and d2
	lea	(SRC).l,a3
	lea	(BUF).l,a6
	moveq	#0,d0
	moveq	#0,d2
	lea	(.t1,pc),a4
	full
	move.w	#$A000,sr
.t1:	rept	12
	move.l	(a3)+,(a6)+
	addq.l	#1,d2
	endr
	move.w	#$2700,sr
	cmp.w	#25,d0
	bne	fail
	cmp.w	#12,d2
	bne	fail

	move.w	#203,d7
	moveq	#0,d0
	clr.l	(a2)
	lea	(.want,pc),a4
	move.w	#$6000,sr
.t2:	full
	addq.l	#1,(a2)
	bra.s	.t3
	nop
.t3:	full
	addq.l	#1,(a2)
	addq.l	#1,(a2)
	bne.s	.t4
	nop
.t4:	full
	addq.l	#1,(a2)
	beq.s	.t5
	moveq	#1,d3
.t5:	move.w	#$2700,sr
	cmp.l	#4,(a2)
	bne	fail
	cmp.l	#.wend,a4
	bne	fail
	bra.s	.t6
	cnop	0,4
.want:	dc.l	.t3,.t4,.t5+4
.wend:
.t6:
	move.w	#211,d7
irqs:	move.w	#1,a5
.i:	moveq	#0,d0
	moveq	#0,d2
	lea	(BUF).l,a2
	clr.l	(a2)
	lea	(SRC).l,a3
	lea	(BUF+$400).l,a6
	move.w	#$2000,sr
	cmp.w	#212,d7
	beq	.i2
	lea	(.r1,pc),a4
	move.w	a5,(IPLDLY).l
	full
.r1:	rept	80
	addq.l	#1,(a2)
	addq.l	#1,d2
	endr
	bra	.w0
.i2:	lea	(.r2,pc),a4
	move.w	a5,(IPLDLY).l
	full
.r2:	rept	80
	move.l	(a3)+,(a6)+
	addq.l	#1,d2
	endr
.w0:	moveq	#63,d3
.w:	tst.l	d0
	bne.s	.w1
	dbf	d3,.w
	bra	fail				; (it did not come)
.w1:	move.w	#$2700,sr
	cmp.w	#1,d0
	bne	fail
	cmp.w	#80,d2
	bne	fail
	addq.w	#1,a5
	cmp.w	#129,a5
	bne	.i
	addq.w	#1,d7
	cmp.w	#213,d7
	bne	irqs

;------------------------------------------------ MOVEA.L beside an address
	move.w	#300,d7
mva1	macro				; An; in front; Rn; the one beside it; behind.  An has the address of a long word that holds its own
	addq.w	#1,d7
	lea	(tab+16,pc),a4
	move.l	a4,d2
	move.l	a4,a5
	moveq	#0,d0
	bra	.s\@
	cnop	0,16
.s\@:	full
	ifne	n
	nop
	endc
	\2
	ifne	n
	moveq	#44,d3
	endc
	move.l	\3,\1
	\4
	\5
	move.l	(\1),d0
	cmp.l	\1,d0
	bne	fail
	lea	($1F000).l,sp
	endm
mva	macro
n	set	0
	mva1	<\1>,<\2>,<\3>,<\4>,<\5>
n	set	1
	mva1	<\1>,<\2>,<\3>,<\4>,<\5>
	endm
mvas	macro
	mva	\1,,a4,<move.l (a5),d1>,
	mva	\1,,d2,<move.l (a5),d1>,<nop>
	mva	\1,<addq.l #4,a4>,a4,<move.l d6,-(sp)>,<add.l (\1),d1>
	mva	\1,<addq.l #4,d2>,d2,<move.l d6,-(sp)>,<addq.l #4,\1>
	mva	\1,<add.l d6,d2>,d2,<move.l (4,a5),d1>,<addq.l #1,\1>
	mva	\1,,a4,<move.l (a4)+,d1>,<subq.l #4,\1>
	mva	\1,,a4,<move.l -(a4),d1>,<move.l (\1)+,d1>
	mva	\1,,a4,<addq.l #1,(a7)>,<move.l -(\1),d1>
	mva	\1,,a4,<move.l (a5),d1>,<lea (4,\1),\1>
	mva	\1,,a4,<lea (4,a5),a5>,<movem.l d0/d1/\1,-(sp)>
	mva	\1,,a4,<move.l (0,a5,d0.l),d1>,<addq.l #8,\1>	; (an index: the pair is not made)
	endm
	mvas	a0
	mvas	a1
	mvas	a2
	mvas	a3
	mvas	a6
	mva	sp,,a4,<move.l (a5),d1>,			; (the supervisor's: the pair is not made)
	mva	sp,<addq.l #4,a4>,a4,<move.l (a5),d1>,<addq.l #4,sp>
idx	macro
	addq.w	#1,d7
	moveq	#4,d2
	lea	(tab,pc),a5
	full
	move.l	d2,\1
	move.l	(a5),d1
	move.l	(tab,pc,\1.l*2),d0
	cmp.l	#tab+8,d0
	bne	fail
	endm
	idx	a0
	idx	a6
	addq.w	#1,d7				; the user's stack pointer
	lea	(tab+16,pc),a4
	move.w	#$0000,sr
	full
	move.l	a4,sp
	move.l	(a4),d1
	move.l	(sp)+,d0
	full
	move.l	a4,sp
	move.l	(a4),d1
	addq.l	#4,sp
	move.l	-(sp),d2
	trap	#1
	cmp.l	d0,d1
	bne	fail
	cmp.l	d0,d2
	bne	fail

;------------------------------------------------ the store's data
	move.w	#400,d7
fwd1	macro				; store; what is behind it; load; result
	addq.w	#1,d7
	lea	(BUF).l,a2
	lea	(SRC).l,a3
	move.l	#$11223344,(a2)
	move.l	#$55667788,(a3)
	move.l	#$99AABBCC,d1
	moveq	#0,d0
	moveq	#0,d2
	full
	ifne	n
	moveq	#44,d3
	endc
	\1
	\2
	\3
	cmp.l	#\4,d0
	bne	fail
	endm
fwd	macro
n	set	0
	fwd1	<\1>,<\2>,<\3>,<\4>
n	set	1
	fwd1	<\1>,<\2>,<\3>,<\4>
	endm
fwds	macro
	fwd	<move.l d1,(a2)>,<\1>,<move.l (a2),d0>,$99AABBCC
	fwd	<move.w d1,(2,a2)>,<\1>,<move.l (a2),d0>,$1122BBCC
	fwd	<move.b d1,(1,a2)>,<\1>,<move.w (a2),d0>,$11CC
	fwd	<move.l (a3),(a2)>,<\1>,<move.l (a2),d0>,$55667788
	fwd	<move.w (2,a3),(a2)+>,<\1>,<move.b -(a2),d0>,$88
	fwd	<add.l d1,(a2)>,<\1>,<move.l (a2),d0>,$AACCEF10
	fwd	<not.l (a2)>,<\1>,<move.l (a2),d0>,$EEDDCCBB
	fwd	<clr.w (a2)>,<\1>,<move.l (a2),d0>,$3344
	endm
	fwds	<addq.l #1,d2>
	fwds	<moveq #7,d1>				; the register that was stored
	fwds	<addq.l #4,a3>
	fwds	<bvs fail>
	fwds	<swap d2>
	addq.w	#1,d7
	lea	(BUF).l,a2
	clr.l	(a2)
	full
	pea	($1234).w
	addq.l	#1,d2
	move.l	(sp)+,d0
	full
	pea	(4,a2)
	addq.l	#4,sp
	move.l	-(sp),d1
	addq.l	#4,sp
	full
	pea	(8,a2)
	move.l	sp,a3
	move.l	(a3),d2
	addq.l	#4,sp
	cmp.l	#$1234,d0
	bne	fail
	cmp.l	#BUF+4,d1
	bne	fail
	cmp.l	#BUF+8,d2
	bne	fail
	cmp.l	#$1F000,sp
	bne	fail

;------------------------------------------------ values, flags
	move.w	#500,d7
flg1	macro				; first, second, CCR, d0
	addq.w	#1,d7
	moveq	#-1,d1
	moveq	#1,d2
	moveq	#0,d0
	move.w	#0,ccr
	full
	ifne	n
	moveq	#44,d3
	endc
	\1
	\2
	move.w	ccr,d3
	cmp.w	#\3,d3
	bne	fail
	cmp.l	#\4,d0
	bne	fail
	endm
flg	macro
n	set	0
	flg1	<\1>,<\2>,<\3>,<\4>
n	set	1
	flg1	<\1>,<\2>,<\3>,<\4>
	endm
	flg	<neg.l d1>,<moveq #-3,d0>,$18,-3		; X of the first
	flg	<neg.l d0>,<move.l d6,d0>,$00,3
	flg	<moveq #0,d3>,<neg.l d0>,$04,0
	flg	<add.l d2,d1>,<not.l d0>,$18,-1
	flg	<add.l d2,d1>,<negx.l d0>,$19,-1		; (it reads X: no pair)
	flg	<neg.l d2>,<neg.l d1>,$11,0
	flg	<not.b d0>,<neg.w d1>,$11,$FF
	flg	<negx.w d1>,<move.l d6,d0>,$10,3
	flg	<neg.b d2>,<beq fail>,$19,0			; a late branch
	flg	<neg.l (BUF+$800).l>,<addq.l #1,d2>,$00,0

;------------------------------------------------ are there pairs?
cnt	macro				; bit of OPTS, first, second
	addq.w	#1,d7
	move.l	(OPTS).l,d0
	move.l	d0,d1
	moveq	#4,d2				; two pipes
	bset	#\1,d2
	and.l	d2,d1
	cmp.l	d1,d2
	bne	.no\@
	lea	(BUF).l,a2
	lea	(SRC).l,a3
	moveq	#7,d2
	bra	.l\@
	cnop	0,16
.l\@:	full
	full
	cpusha	dc
	move.l	(PAIRS).l,d3
	full
	full
	rept	8
	\2
	\3
	endr
	full
	full
	cpusha	dc
	move.l	(PAIRS).l,d0
	sub.l	d3,d0
	cmp.l	#7,d0
	bge	.no\@				; (in one of the passes: the bench can take lines out of the caches)
	dbf	d2,.l\@
	bra	fail
.no\@:
	endm
	move.w	#600,d7
	cnt	8,<move.l d1,(a2)>,<addq.l #1,d1>
	cnt	8,<addq.l #1,(a2)>,<moveq #1,d1>
	cnt	9,<move.l a3,a0>,<move.l (a2),d1>
	cnt	10,<move.l (a3),(a2)>,<addq.l #1,d1>
	cnt	11,<neg.l d1>,<move.l (a2),d0>
	cnt	11,<neg.w d1>,<not.l d0>

	dbf	d5,again
	move.w	#$600D,(DONEREG).l
	bra	*

	cnop	0,4
tab:	rept	12
	dc.l	*
	endr

h_acc:	cmp.w	#59,d7
	bhi.s	h_exc
	cmp.w	#$7008,(6,sp)
	bne	unexp
	cmp.l	(2,sp),a4
	bne	fail
	move.l	a5,(2,sp)
	rte
h_exc:	move.w	(6,sp),d0
	and.w	#$0FFF,d0
	move.l	(2,sp),d2
	move.l	(BUF).l,d1
	move.l	a5,(2,sp)
	rte
h_user:	or.w	#$2700,(sp)
	rte
h_trc:	addq.w	#1,d0
	cmp.w	#203,d7
	beq.s	.t0
	cmp.w	#25,d0
	beq.s	.r				; (behind MOVE to SR)
	move.l	(2,sp),d4			; the next instruction: 2 bytes further every time
	sub.l	a4,d4
	lsr.l	#1,d4
	cmp.w	d0,d4
	bne	fail
	move.l	(8,sp),d4			; the traced one's address
	addq.l	#2,d4
	cmp.l	(2,sp),d4
	bne	fail
	bsr	count
	cmp.w	d0,d3
	bne	fail
.r:	rte
.t0:	move.l	(a4)+,d3
	cmp.l	(2,sp),d3
	bne	fail
	rte
count:	move.l	(a2),d3				; the instructions that were done, and those of them in the first slot: d3, d4
	btst	#0,d7
	bne.s	.a
	move.l	a3,d3
	sub.l	#SRC,d3
	lsr.l	#2,d3
.a:	move.l	d3,d4
	add.l	d2,d3
	rts
h_irq:	move.w	#0,(IPLREG).l
	addq.w	#1,d0
	move.l	(2,sp),d1			; as many instructions as the registers and the memory say
	sub.l	a4,d1
	bmi.s	.r
	lsr.l	#1,d1
	cmp.w	#160,d1
	bhi.s	.r
	bsr	count
	cmp.l	d1,d3
	bne	fail
	sub.l	d2,d4
	cmp.l	#1,d4
	bhi	fail
.r:	rte

unexp:	move.w	#998,d7
fail:	move.w	d7,(FAILREG).l
	move.w	d7,(DONEREG).l
	bra	*
