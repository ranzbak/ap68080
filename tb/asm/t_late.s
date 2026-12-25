; AP68080 (T028): traps, trace, interrupts and wrong predictions while a unit still owes a result.  Every unit whose result
; comes after its instruction has committed, 0 to 3 instructions in front of every trap: the handler must find register and
; flags as if each instruction had ended before the next one, and nothing of a killed instruction may arrive.
; With +irq=rand random interrupts too (protocol: t_irq_fuzz.s); their handlers use the same units.
; Every pass must give the checksum of the first one, which runs without interrupts; lock step checks each result.
;   1  a pass gave another checksum       2  an interrupt was lost      99  an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IRQON	equ	$F170
IRQANS	equ	$F172
IRQN	equ	$F174
STK	equ	$C400
cnt	equ	$C600		; by level
sum1	equ	$C628

	org	0
	dc.l	STK,start
	dc.l	unexp,unexp
	dc.l	h_ill,h_t,h_t,h_t		; 4 illegal, 5 divide, 6 CHK, 7 TRAPV
	dc.l	unexp
	dc.l	h_t				; trace
	rept	15
	dc.l	unexp
	endr
	dc.l	h_1,h_2,h_3,h_4,h_5,h_6,h_7
	dc.l	unexp
	dc.l	h_t				; TRAP #1
	rept	222
	dc.l	unexp
	endr

; an AMMX operation: \1 number, registers a, b, d: 0-7 D0-D7, 8 E0 ...
amx	macro
	dc.w	$FE00|((\2&16)<<4)|((\3&16)<<3)|((\4&16)<<2)|(\2&15),((\3&15)<<12)|((\4&15)<<8)|\1
	endm
; the units: from d0 and d1 to d0, and most of them the flags
u_lsl	macro
	lsl.l	#3,d0
	endm
u_rox	macro
	roxl.w	#1,d0
	endm
u_mul	macro
	muls.w	d1,d0
	endm
u_mull	macro
	mulu.l	d1,d2:d0
	endm
u_bcd	macro
	abcd	d1,d0
	endm
u_pack	macro
	pack	d1,d0,#$1234
	endm
u_add	macro
	amx	17,8,1,0		; paddw e0,d1,d0
	endm
u_pmul	macro
	amx	$1B,8,1,0		; pmull e0,d1,d0
	endm
; the traps
x_trap	macro
	trap	#1
	endm
x_trapv	macro
	trapv
	endm
x_chk	macro
	chk.w	d3,d4			; d4 = -1
	endm
x_ill	macro
	dc.w	$4AFC
	endm
x_div	macro
	divu.w	d5,d3			; by 0
	endm
x_ccr	macro
	move.w	ccr,d2
	endm
fill	macro
	rept	\1
	addq.w	#1,a3
	endr
	endm
one	macro				; unit, trap, distance
	\1
	fill	\3
	\2
	addx.l	d0,d6			; register and X
	bpl.s	.a\@			; a prediction that is often wrong, units behind it both ways
	\1
	add.l	d0,d6
.a\@:	eor.l	d6,d1
	endm
all	macro				; unit
	one	\1,x_trap,0
	one	\1,x_trap,1
	one	\1,x_trap,3
	one	\1,x_trapv,0
	one	\1,x_trapv,2
	one	\1,x_chk,0
	one	\1,x_chk,2
	one	\1,x_ill,0
	one	\1,x_ill,3
	one	\1,x_div,0
	one	\1,x_div,1
	one	\1,x_ccr,0
	one	\1,x_ccr,4
	endm

	org	$400
start:	moveq	#0,d0
	movec	d0,cacr
	lea	(cnt).l,a0
	moveq	#15,d1
.c:	clr.l	(a0)+
	dbra	d1,.c
	move.l	($F2E8).l,d0
	btst	#3,d0
	beq	good			; no AMMX
	bsr	pass
	move.l	d6,(sum1).l
	move.w	#8,(IRQANS).l
	move.l	#$80008000,d0
	movec	d0,cacr
	moveq	#2,d7
.p:	bsr	pass
	cmp.l	(sum1).l,d6
	bne	bad1
	dbra	d7,.p
	move.w	#0,(IRQANS).l
	move.w	#1000,d2
.w:	lea	(cnt).l,a0
	moveq	#7,d1
	moveq	#0,d0
.s:	add.l	(a0)+,d0
	dbra	d1,.s
	cmp.l	(IRQN).l,d0
	dbeq	d2,.w
	beq.s	good
	moveq	#2,d0
	bra.s	bad
good:	move.w	#$600D,(DONEREG).l
	bra	*
bad1:	moveq	#1,d0
bad:	move.w	d0,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

pass:	dc.w	$FE3C,$0801,$0102,$0304,$8506,$7708	; load #,e0
	move.l	#$12345678,d0
	move.l	#$9E3779B9,d1
	moveq	#5,d3
	moveq	#-1,d4
	moveq	#0,d5
	moveq	#0,d6
	move.w	#$2000,sr
	bsr	body
	move.w	#$A000,sr		; every instruction traced
	bsr	body
	move.w	#$2000,sr
	rts

body:	all	u_lsl
	all	u_rox
	all	u_mul
	all	u_mull
	all	u_bcd
	all	u_pack
	all	u_add
	all	u_pmul
	rts

h_ill:	addq.l	#2,2(sp)
h_t:	add.l	d0,d6			; the result, and the flags in the frame
	rol.l	#1,d6
	add.w	(sp),d6
	lsl.w	#1,d1
	rte
h_irq	macro
h_\1:	movem.l	d0-d2,-(sp)
	mulu.l	d0,d1:d2
	lsl.l	#1,d2
	addq.l	#1,(cnt+4*\1).l
	move.w	#\1,(IRQANS).l
	roxr.l	#1,d0
	movem.l	(sp)+,d0-d2
	rte
	endm
	h_irq	1
	h_irq	2
	h_irq	3
	h_irq	4
	h_irq	5
	h_irq	6
	h_irq	7
unexp:	moveq	#99,d0
	bra	bad
