; SPDX-License-Identifier: GPL-2.0-or-later
; T087: loads and stores of W bytes at a device: every byte on the bus once, lowest address first, none from a wrong path; at a multiple of 4 as long words.
; The bench has a device at $00DFF400 that logs its data accesses ($F188, $F300: t_region.s).  Failure number: the case; logged: entries, then the log.
;  1-  each instruction at offsets 0 to 15: bytes, order; at 0, 4, 8, 12 exactly W/4 entries		128-  values
;  200 between MOVE.L, in the program's order		201 a load and a store behind branches that are predicted wrong: not on the bus		300-  an interrupt at every clock: once
VEC_AE	equ	unexp
VEC_IRQ	equ	h_irq
	include	"t_path.i"
MAP	equ	$F180
LOGN	equ	$F188
LOG	equ	$F300
DEV	equ	$00DFF400
	ifeq	W-8
NIO	equ	6
	else
NIO	equ	4
	endc
beginl	macro
	nop
	clr.l	(LOGN).l
	nop
	endm
; the instruction on (a0); loads leave their value in 12
io	macro
	ifeq	\1-0
	loadq	12,ind+0
	endc
	ifeq	\1-1
	storeq	8,ind+0
	endc
	ifeq	\1-2
	op3	$11,vaddw,ind+0,9,12
	endc
	ifeq	\1-3
	ifeq	W-8
	w64	$06,ind+0,10,11		; PACKUSWB
	else
	packuswb 11,10,ind+0
	endc
	endc
	ifeq	\1-4
	fmove.d	(a0),fp2
	endc
	ifeq	\1-5
	fmove.d	fp1,(a0)
	endc
	endm
t1	macro				; instruction
	moveq	#0,d5
.o\@:	move.w	#\1*16+1,d7
	add.w	d5,d7
	lea	(DEV).l,a0
	add.l	d5,a0
	beginl
	io	\1
	nop
	moveq	#(\1)&1,d4		; 1: a store
	ifeq	\1-3
	moveq	#1,d4
	endc
	bsr	chk1
	addq.l	#1,d5
	cmp.w	#16,d5
	bne	.o\@
	endm
wrg	macro
	cmp.l	d6,d6
	beq	.r\@
	loadq	12,dis+0,32
	storeq	8,dis+0,32
	fmove.d	(a0),fp2
.r\@:
	endm

	begin	CB
	move.w	#1,(MAP).l
	nop
	lea	(DEV).l,a0
	moveq	#16,d2
	bsr	fillm
	lea	(EXP).l,a0
	moveq	#8,d2
	bsr	fillm
	loadq	8,absl
	dc.l	EXP
	immq	9,0,0,0,0
	immq	10,$11,$22,$33,$44
	immq	11,$55,$66,$77,$18
	fmove.d	(EXP).l,fp1
	t1	0
	t1	1
	t1	2
	t1	3
	ifeq	W-8
	t1	4
	t1	5
	endc
	bra	values

; the log: d4 1: stores; bytes a0 to a0 + W - 1 once each, going up; at a multiple of 4 long words
chk1:	lea	(LOG).l,a1
	move.l	(LOGN).l,d3
	move.l	a0,d2
	and.l	#$FFF,d2		; the byte that must come next
.e:	tst.l	d3
	beq.s	.end
	subq.l	#1,d3
	move.l	(a1)+,d0
	smi	d1			; a read
	addq.b	#1,d1
	cmp.b	d4,d1
	bne	badl
	move.w	d0,d1
	and.w	#$FFC,d1		; the long word
	rol.l	#4,d0			; its bytes: bits 31 to 28
	moveq	#3,d6
.b:	add.l	d0,d0
	bcc.s	.n
	cmp.w	d2,d1
	bne	badl
	addq.w	#1,d2
.n:	addq.w	#1,d1
	dbra	d6,.b
	bra.s	.e
.end:	move.l	a0,d0
	and.l	#$FFF,d0
	add.l	#W,d0
	cmp.l	d0,d2
	bne	badl
	and.w	#3,d0
	bne.s	.ok
	cmp.l	#W/4,(LOGN).l
	bne	badl
.ok:	rts
badl:	move.l	(LOGN).l,(LOGREG).l
	lea	(LOG).l,a1
	moveq	#7,d1
.l:	move.l	(a1)+,(LOGREG).l
	dbra	d1,.l
	bra	fail

; values: a store, read back by bytes; a load, stored to RES
values:	moveq	#0,d5
.v:	move.w	#128,d7
	add.w	d5,d7
	lea	(DEV).l,a0
	add.l	d5,a0
	storeq	8,ind+0
	nop
	loadq	12,ind+0
	storeq	12,absl
	dc.l	RES
	lea	(RES).l,a1
	lea	(EXP).l,a2
	move.l	a0,a3
	moveq	#W-1,d1
.c:	move.b	(a2)+,d0
	cmp.b	(a1)+,d0
	bne	fail
	cmp.b	(a3)+,d0
	bne	fail
	dbra	d1,.c
	addq.l	#1,d5
	cmp.w	#16,d5
	bne	.v

; 200: among long words; a load behind a store to the same address reads all of it from the bus
	move.w	#200,d7
	lea	(DEV+32).l,a0
	lea	(DEV+96).l,a1
	beginl
	move.l	d0,(a1)
	storeq	8,ind+0
	move.l	d0,4(a1)
	loadq	12,ind+0
	loadq	13,ind+0
	move.l	(a0),d1
	storeq	8,ind+0
	storeq	8,ind+0
	move.l	8(a1),d1
	nop
	lea	(LOG).l,a2
	lea	order(pc),a3
.or:	move.l	(a3)+,d0
	beq.s	.ore
	cmp.l	(a2)+,d0
	beq.s	.or
	bra	badl
.ore:	sub.l	#LOG,a2
	move.l	a2,d0
	lsr.l	#2,d0
	cmp.l	(LOGN).l,d0
	bne	badl

; 201: branches that are taken and not known yet, two dozen of them
	move.w	#201,d7
	beginl
	bsr	wrong
	nop
	tst.l	(LOGN).l
	bne	badl

; 300
	moveq	#1,d5
.ir:	move.w	#300,d7
	add.w	d5,d7
	lea	(DEV+16).l,a0
	clr.l	(nirq).l
	beginl
	move.w	#$2000,sr
	move.w	d5,(IRQIN).l
	add.l	d6,d6
	add.l	d6,d6
	storeq	8,inc+0
	loadq	12,dec+0
	op3	$11,vaddw,inc+0,9,12
	nop
.iw:	tst.l	(nirq).l
	beq.s	.iw
	move.w	#$2700,sr
	cmp.l	#DEV+16+W,a0
	bne	fail
	cmp.l	#3*W/4,(LOGN).l
	bne	badl
	addq.w	#1,d5
	cmp.w	#90,d5
	bne	.ir
	move.w	#0,(MAP).l
	nop
	bra	pass
	cnop	0,16
wrong:	rept	24
	wrg
	endr
	rts
h_irq:	move.w	#0,(IPLREG).l
	addq.l	#1,(nirq).l
	nop
	rte
	cnop	0,4
nirq:	dc.l	0
q	macro				; bit 31: reads; offset
	dc.l	$0F00F400+(\1)+(\2),$0F00F404+(\1)+(\2)
	ifeq	W-16
	dc.l	$0F00F408+(\1)+(\2),$0F00F40C+(\1)+(\2)
	endc
	endm
order:	dc.l	$0F00F460
	q	0,32
	dc.l	$0F00F464
	q	$80000000,32
	q	$80000000,32
	dc.l	$8F00F420
	q	0,32
	q	0,32
	dc.l	$8F00F468
	dc.l	0
