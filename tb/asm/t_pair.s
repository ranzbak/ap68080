; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: events at and between the two instructions of a group (doc/ARCHITECTURE.md section 4).  A divide in front of every place lets the
; instructions behind it gather in the queue, so that they go in pairs; every place comes with none and with one more in front, so both
; ways to pair them are there.
;
;   1,2      the first one's load has an access error: the second has no effect, the stacked PC is the first one's
;   3,4      the second one's load has one: the first has its effect, once; the stacked PC is the second one's
;   5,6      the same with a store into a write-protected region (one to no memory comes at any time later)
;   11       trace: every instruction of a run of pairs, one exception each, in order, with its address
;   12       trace of a TRAP: the trace frame has the TRAP's address and its routine's
;   101-228  an interrupt 1 to 128 clocks after the store that asks for it, in a run of pairs: the stacked PC and the registers agree
;   301,302  flags: X of the first one, the others of the second
;   401-456  ADDQ, SUBQ #,An beside a uop with an address, one that updates the stack pointer (or nothing) behind, then An as an address
;   998      an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IPLREG	equ	$F110
IPLDLY	equ	$F148
NOMEM	equ	$0AC96B00

full	macro				; the queue fills
	divu.l	d6,d4
	endm

	org	0
	dc.l	$3400,start,h_acc
	rept	6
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
	dc.l	h_trap				; 32
	rept	223
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	cinva	bc
	movec	d0,cacr
	move.l	#$0200C004,d0
	movec	d0,dtt1
	lea	(NOMEM).l,a0
	lea	($02000100).l,a2
	moveq	#3,d6
	moveq	#1,d7
	moveq	#2,d5				; every place three times: the first time it is not in the cache
again:	moveq	#1,d7

flt	macro				; none or one more in front, first, second, d1 then, number of the one that fails
	moveq	#11,d1
	moveq	#33,d3
	lea	(.p\@+2*\5,pc),a4
	lea	(.r\@,pc),a5
	bra	.s\@
	cnop	0,16
.s\@:	full
	if	\1
	moveq	#44,d2
	endc
.p\@:	\2
	\3
	addq.l	#1,d3
	addq.l	#1,d3
	bra	fail
.r\@:	cmp.w	#\4,d1
	bne	fail
	cmp.w	#33,d3
	bne	fail
	addq.w	#1,d7
	endm

	flt	0,<move.l (a0),d0>,<addq.l #5,d1>,11,0
	flt	1,<move.l (a0),d0>,<addq.l #5,d1>,11,0
	flt	0,<addq.l #5,d1>,<move.l (a0),d0>,16,1
	flt	1,<addq.l #5,d1>,<move.l (a0),d0>,16,1
	flt	0,<addq.l #5,d1>,<move.l d0,(a2)>,16,1
	flt	1,<addq.l #5,d1>,<move.l d0,(a2)>,16,1

	move.w	#11,d7
	moveq	#0,d0				; traced
	moveq	#0,d1
	moveq	#0,d2
	lea	(.t0,pc),a4
	full
	move.w	#$A000,sr
.t0:	rept	12
	addq.l	#1,d1
	addq.l	#1,d2
	endr
	move.w	#$2700,sr
	cmp.w	#25,d0				; (the last MOVE to SR as well)
	bne	fail
	cmp.w	#12,d1
	bne	fail
	cmp.w	#12,d2
	bne	fail

	move.w	#12,d7
	moveq	#0,d0				; a traced TRAP: behind its exception, in front of its routine
	lea	(.t1,pc),a4
	move.w	#$A000,sr
.t1:	trap	#0
	move.w	#$2700,sr
	cmp.w	#2,d0
	bne	fail

	move.w	#100,d7
	lea	(IPLDLY).l,a1
	lea	(run,pc),a4
irq:	addq.w	#1,d7
	moveq	#0,d0				; interrupts
	moveq	#0,d1
	moveq	#0,d2
	move.w	d7,d3
	sub.w	#100,d3
	move.w	#$2000,sr
	move.w	d3,(a1)
	full
run:	rept	80
	addq.l	#1,d1
	addq.l	#1,d2
	endr
	moveq	#63,d3
.w:	tst.l	d0
	bne.s	.w1
	dbf	d3,.w
	bra	fail				; (it did not come)
.w1:	move.w	#$2700,sr
	cmp.w	#1,d0
	bne	fail
	cmp.w	#80,d1
	bne	fail
	cmp.w	#80,d2
	bne	fail
	cmp.w	#228,d7
	bne	irq

flg	macro				; first, second, CCR
	move.w	#\3,d7
	moveq	#-1,d1
	moveq	#1,d2
	moveq	#0,d0
	full
	\1
	\2
	move.w	ccr,d3
	cmp.w	#\4,d3
	bne	fail
	endm
	flg	<add.l d2,d1>,<moveq #-3,d0>,301,$18
	flg	<add.l d2,d1>,<move.l d6,d0>,302,$10

	move.w	#400,d7
adr	macro				; An, ADDQ or SUBQ to it, the one beside it; what comes behind.  A long word of tab holds its address
	addq.w	#1,d7
	lea	(tab+16,pc),\1
	moveq	#0,d0
	full
	\2
	\3
	\4
	move.l	(\1),d0
	cmp.l	\1,d0
	bne	fail
	lea	($3400).l,sp
	endm
adrs	macro				; An, the register of the other address
	adr	\1,<addq.l #4,\1>,<move.l (\2),d1>,<move.l d6,-(sp)>
	adr	\1,<move.l (\2),d1>,<subq.l #8,\1>,<move.l d6,-(sp)>
	adr	\1,<addq.l #8,\1>,<move.l d6,-(sp)>,<movem.l d0/d1/a0,-(sp)>
	adr	\1,<subq.l #4,\1>,<move.l d1,(\2)>,<nop>
	adr	\1,<addq.w #4,\1>,<move.l (\2),d1>,<or.l d6,d1>
	adr	\1,<move.l (\2),d1>,<addq.l #4,\1>,<addq.l #4,\1>
	adr	\1,<move.l (\2),d1>,<addq.l #4,\1>,<add.l #4,\1>
	adr	\1,<move.l (\2),d1>,<addq.l #4,\1>,<bsr sub>
	endm
	lea	(tab,pc),a1
	adrs	a0,a1
	adrs	a1,a0
	adrs	a2,a0
	adrs	a3,a0
	adrs	a5,a0
	adrs	a6,a0
	lea	($3000).l,a0
	movec	a0,msp
	lea	(tab,pc),a0
	move.w	#$3700,sr			; the stack pointer is another register
	adrs	a1,a0
	move.w	#$2700,sr
	lea	(NOMEM).l,a0
	lea	($02000100).l,a2

	dbf	d5,again
	move.w	#$600D,(DONEREG).l
	bra	*

	cnop	0,4
tab:	rept	12
	dc.l	*
	endr
sub:	rts
h_acc:	cmp.w	#$7008,(6,sp)
	bne	unexp
	cmp.l	(2,sp),a4
	bne	fail
	move.l	a5,(2,sp)
	rte
h_trap:	rte
h_trc:	cmp.w	#12,d7
	bne.s	.run
	addq.w	#1,d0
	cmp.w	#1,d0
	bne.s	.r				; (the MOVE to SR)
	cmp.l	(8,sp),a4
	bne	fail
	lea	(h_trap,pc),a5
	cmp.l	(2,sp),a5
	bne	fail
	rte
.run:	move.l	(2,sp),d4			; the next instruction: 2 bytes further every time
	sub.l	a4,d4
	lsr.l	#1,d4
	addq.w	#1,d0
	cmp.w	#25,d0
	beq.s	.r				; (behind MOVE to SR)
	cmp.w	d0,d4
	bne	fail
	move.l	(8,sp),d4			; the traced one's address
	addq.l	#2,d4
	cmp.l	(2,sp),d4
	bne	fail
	move.l	d1,d4
	add.l	d2,d4
	cmp.w	d0,d4
	bne	fail
.r:	rte
h_irq:	move.w	#0,(IPLREG).l
	addq.w	#1,d0
	move.l	(2,sp),d4			; as many instructions as the registers say
	sub.l	a4,d4
	bmi.s	.r
	lsr.l	#1,d4
	cmp.w	#160,d4
	bhi.s	.r
	sub.l	d1,d4
	sub.l	d2,d4
	bne	fail
	move.l	d1,d4
	sub.l	d2,d4
	cmp.l	#1,d4
	bhi	fail
.r:	rte

unexp:	move.w	#998,d7
fail:	move.w	d7,(FAILREG).l
	bra	*
