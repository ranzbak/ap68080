; AP68080 (T046): the operand of an FPU operation from memory or Dn, and what stands right behind the operation.  An operand that is denormal
; or unnormal is found in EX: the group is issued again and traps to vector 55.  Every format (.S .D .X), every way to the operand ((An), (An)+,
; -(An), just stored, Dn from a load, the ALU and the shifter, immediate), every class of operand (zero, denormal, normal, unnormal, infinite, NAN),
; in front of integer instructions, branches, stores, late results and other FPU operations; from memory and from the caches.
; Each test: the trap comes once or not at all, the address register steps once, what follows is done once, FP1 is right.
; assembled with vasmm68k_mot -Fbin -m68040
; Then a denormal quotient and its reader, 0 to 24 instructions behind (T067: it is issued before the quotient is there).
; Failure code: 1 trap or no trap, 2 the address, 3 to 5 what follows, 6 the operation behind, 7 FP1, 99 an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IRQANS	equ	$F172
SEED	equ	$2468ACE1

	org	0
	dc.l	$3400,start
	rept	22
	dc.l	unexp
	endr
	dc.l	h_7				; 24
	dc.l	h_1,h_2,h_3,h_4,h_5,h_6,h_7
	rept	23
	dc.l	unexp
	endr
	dc.l	h_fp				; 55
	rept	200
	dc.l	unexp
	endr

	org	$400
start:	move.w	#$2700,sr
	move.l	#$80008000,d0
	movec	d0,cacr
	fmove.l	#0,fpcr
	lea	(cnt).l,a2
	lea	(stk).l,a3
	move.w	#8,(IRQANS).l
	move.w	#$2000,sr
	moveq	#1,d7				; twice
again:	lea	(ops_s).l,a5
.s:	bsr	refer_s
	bsr	all_s
	addq.l	#8,a5
	cmp.l	#ops_d,a5
	bne.s	.s
.d:	bsr	refer_d
	bsr	all_d
	lea	12(a5),a5
	cmp.l	#ops_x,a5
	bne.s	.d
.x:	bsr	refer_x
	bsr	all_x
	lea	16(a5),a5
	cmp.l	#ops_e,a5
	bne.s	.x
	bsr	imm
	bsr	result
	dbra	d7,again
	move.w	#$2700,sr
	move.w	#$600D,(DONEREG).l
	bra	*
unexp:	moveq	#99,d6
bad:	move.w	#$2700,sr
	move.w	d6,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

h_fp:	fsave	-(sp)
	move.l	d0,(save).l
	moveq	#0,d0
	move.b	1(sp),d0			; the frame's size
	lea	4(sp,d0.l),sp
	move.l	(save).l,d0
	addq.l	#1,d5
	rte
h_irq	macro
h_\1:	move.w	#\1,(IRQANS).l
	rte
	endm
	h_irq	1
	h_irq	2
	h_irq	3
	h_irq	4
	h_irq	5
	h_irq	6
	h_irq	7

; a5: the flag (1: it traps), the operand.  FP1 as the operation leaves it, with nothing near it
refer	macro				; format
refer_\1:
	moveq	#0,d5
	fmove.l	#5,fp1
	fnop
	fmove.\1 4(a5),fp1
	fnop
	fmovem.x fp1,(ref).l
	cmp.l	(a5),d5
	beq.s	.ok\@
	moveq	#1,d6
	bra	bad
.ok\@:	rts
	endm
	refer	s
	refer	d
	refer	x

; a quotient that is denormal, and an operation that reads it: one trap, not more, not less
quot	macro				; operation, instructions between
	moveq	#0,d5
	fmove.x	(tiny).l,fp1
	fnop
	\1	fp4,fp1
	rept	\2
	addq.l	#1,d4
	endr
	fadd.x	fp1,fp3
	fnop
	subq.l	#1,d5
	beq.s	.ok\@
	moveq	#1,d6
	bra	bad
.ok\@:
	endm
result:	fmovem.x fp3/fp4,-(sp)
	fmove.w	#1027,fp4
n	set	0
	rept	25
	quot	fdiv.x,n
	quot	fsgldiv.x,n
n	set	n+1
	endr
	fmovem.x (sp)+,fp3/fp4
	rts
	cnop	0,4
tiny:	dc.l	$00050000,$C0000000,$00001000

; what stands behind the operation: d6 becomes 1
behind	macro				; number
	ifeq	\1-1
	addq.l	#1,d6
	endc
	ifeq	\1-2
	bra.s	.b\@
	addq.l	#5,d6
.b\@:	addq.l	#1,d6
	endc
	ifeq	\1-3
	addq.l	#1,(a2)
	move.l	(a2),d6
	endc
	ifeq	\1-4
	muls.w	#7,d4				; a late result
	sub.l	#48,d4
	move.l	d4,d6
	endc
	ifeq	\1-5
	fadd.x	fp3,fp2
	addq.l	#1,d6
	endc
	ifeq	\1-6
	move.l	(a4)+,d6
	endc
	ifeq	\1-7
	move.l	#1,-(a4)
	move.l	(a4)+,d6
	endc
	ifeq	\1-8
	fmove.x	fp2,(a3)			; waits for the FPU in EX
	addq.l	#1,d6
	endc
	ifeq	\1-9
	lsl.l	#3,d4				; late, too, and flags
	bne.s	.c\@
	addq.l	#5,d6
.c\@:	addq.l	#1,d6
	endc
	ifeq	\1-10
	dbra	d4,.d\@
	addq.l	#5,d6
.d\@:	addq.l	#1,d6
	endc
	endm

test	macro				; format, way to the operand, what is behind, step of a0
	bsr	setup
	ifeq	\2-3
	lea	\4(a0),a0
	endc
	ifeq	\2-4
	move.l	(a0),(a1)
	ifgt	\4-4
	move.l	4(a0),4(a1)
	endc
	ifgt	\4-8
	move.l	8(a0),8(a1)
	endc
	endc
	ifeq	\2-6
	move.l	(a0),d0
	move.l	#SEED,d1
	eor.l	d1,d0
	eor.l	d1,d0
	endc
	ifeq	\2-7
	move.l	(a0),d0
	swap	d0
	ror.l	#4,d0
	ror.l	#4,d0
	ror.l	#8,d0
	endc
	ifeq	\2-5
	move.l	(a0),d0
	endc
	ifeq	\2-1
	fmove.\1 (a0),fp1
	endc
	ifeq	\2-2
	fmove.\1 (a0)+,fp1
	endc
	ifeq	\2-3
	fmove.\1 -(a0),fp1
	endc
	ifeq	\2-4
	fmove.\1 (a1),fp1
	endc
	ifgt	\2-4
	fmove.s	d0,fp1
	endc
	behind	\3
	bsr	check
	ifeq	\2-2
	lea	-\4(a0),a0
	endc
	lea	4(a5),a6
	cmp.l	a6,a0
	bne	bad2
	endm

row	macro				; format, step, ways, what is behind
	test	\1,1,\4,\2
	test	\1,2,\4,\2
	test	\1,3,\4,\2
	test	\1,4,\4,\2
	ifgt	\3-4
	test	\1,5,\4,\2
	test	\1,6,\4,\2
	test	\1,7,\4,\2
	endc
	endm
all	macro				; format, step, ways
all_\1:
	row	\1,\2,\3,1
	row	\1,\2,\3,2
	row	\1,\2,\3,3
	row	\1,\2,\3,4
	row	\1,\2,\3,5
	row	\1,\2,\3,6
	row	\1,\2,\3,7
	row	\1,\2,\3,8
	row	\1,\2,\3,9
	row	\1,\2,\3,10
	rts
	endm
	all	s,4,7
	all	d,8,4
	all	x,12,4

; the same from the instruction (the long words of .X come without a load)
immed	macro				; format, extension word, flag, operand
	lea	(.t\@).l,a5
	bsr	refer_\1
	bsr	setup
	dc.w	$F23C,\2			; FMOVE.<format> #operand,FP1
	ifc	\1,s
	dc.l	\4
	endc
	ifc	\1,d
	dc.l	\4,\5
	endc
	ifc	\1,x
	dc.l	\4,\5,\6
	endc
	addq.l	#1,d6
	bsr	check
	bra.s	.e\@
	cnop	0,4
.t\@:	dc.l	\3
	dc.l	\4
	ifnc	\1,s
	dc.l	\5
	endc
	ifc	\1,x
	dc.l	\6
	endc
.e\@:
	endm
imm:	immed	s,$4480,0,$40490FDB
	immed	s,$4480,1,$00000001
	immed	d,$5480,0,0,0
	immed	d,$5480,1,0,1
	immed	x,$4880,0,0,0,0
	immed	x,$4880,1,0,0,1
	immed	x,$4880,0,$3FFF0000,$80000000,1
	immed	x,$4880,1,$3FFF0000,$40000000,0
	immed	x,$4880,1,0,0,$80000000
	rts

bad2:	moveq	#2,d6
	bra	bad

setup:	lea	4(a5),a0
	lea	(work).l,a1
	lea	(one).l,a4
	clr.l	(a2)
	fmove.l	#5,fp1
	fmove.l	#3,fp2
	fmove.l	#4,fp3
	moveq	#7,d4
	moveq	#0,d5
	moveq	#0,d6
	rts

check:	cmp.l	#1,d6
	bne.s	.f3
	cmp.l	(a5),d5
	bne.s	.f1
	tst.l	(a2)
	beq.s	.a
	cmp.l	(a2),d6
	bne.s	.f4
.a:	cmp.l	#one,a4
	beq.s	.c
	cmp.l	#one+4,a4
	bne.s	.f5
.c:	fmove.l	fp2,d6
	subq.l	#3,d6
	beq.s	.d
	subq.l	#4,d6
	bne.s	.f6
.d:	fmovem.x fp1,(cmpr).l
	lea	(ref).l,a6
	move.l	(cmpr).l,d6
	cmp.l	(a6)+,d6
	bne.s	.f7
	move.l	(cmpr+4).l,d6
	cmp.l	(a6)+,d6
	bne.s	.f7
	move.l	(cmpr+8).l,d6
	cmp.l	(a6),d6
	bne.s	.f7
	rts
.f1:	moveq	#1,d6
	bra	bad
.f3:	moveq	#3,d6
	bra	bad
.f4:	moveq	#4,d6
	bra	bad
.f5:	moveq	#5,d6
	bra	bad
.f6:	moveq	#6,d6
	bra	bad
.f7:	moveq	#7,d6
	bra	bad

	cnop	0,16
	dc.l	0
one:	dc.l	1,0,0
; each bit of an operand decides at least once: a one alone at both ends of each group that the test takes together
ops_s:	dc.l	0,0,0,$80000000,0,$40490FDB,0,$00800000,0,$80800000,0,$7F800000,0,$7FC00001,0,$01000000,0,$40000000
	dc.l	1,1,1,$00400000,1,$80000800,1,$00080000,1,$80012345
ops_d:	dc.l	0,0,0,0,$80000000,0,0,$3FF00000,0,0,$C0091EB8,$51EB851F,0,$00100000,0,0,$7FF00000,0,0,$7FF80000,1,0,$40000000,1
	dc.l	1,0,1,1,0,$80000000,1,$80000000,$00010000,1,$00080000,0,1,$00000001,0,1,$80000000,$40000000,1,$00012345,$6789ABCD
ops_x:	dc.l	0,0,0,0,0,$80000000,0,0,0,$3FFF0000,$80000000,0,0,$C0010000,$C90FDAA2,$2168C000,0,$40000000,0,0
	dc.l	0,$7FFF0000,0,0,0,$7FFF0000,$40000000,0,0,$7FFF0000,$C0000001,$23456800,0,$3FFF0000,$FFFFFFFF,$FFFFFFFF
	dc.l	0,$C0100000,$FFFFFFFF,$FFFFFC00,0,$3FFF0000,$FFFFFFFF,$FFFFF000,0,$00010000,$80000000,0
	dc.l	1,0,0,1,1,0,1,0,1,$80000000,$40000000,0,1,0,0,$80000000,1,$3FFF0000,$40000000,0,1,$C0000000,0,$00000800,1,$40000000,0,$00010000
	dc.l	1,$3FFF0000,$7FFFFFFF,$FFFFFFFF,1,$7FFE0000,$00010000,0
ops_e:
cnt:	dc.l	0
save:	dc.l	0
ref:	ds.l	3
cmpr:	ds.l	3
stk:	ds.l	3
work:	ds.l	3
