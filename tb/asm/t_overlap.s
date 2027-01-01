; AP68080 (T028): clocks of short loops whose instructions use the units beside the ALU, code and data in the caches.
; $F104 prints the clocks of N rounds of each loop, its DBRA with them.  More than 1/8 clock a round below what is expected,
; or 1 or more above (its start takes 0.2 to 0.9), is a failure with the loop's number: a wait that is gone, or a unit that holds the CPU again.
; study/model/skeleton.py takes its numbers from here.
FAILREG	equ	$F100
DONEREG	equ	$F102
PRINT	equ	$F104
CLOCK	equ	$F2AC
OPTS	equ	$F2E8		; bit 2: two pipes
BUF	equ	$A000
N	equ	1024

	org	0
	dc.l	$B000,start
	rept	254
	dc.l	unexp
	endr

; an AMMX operation: \1 number, registers a, b, d: 0-7 D0-D7, 8 E0 ...
amx	macro
	dc.w	$FE00|((\2&16)<<4)|((\3&16)<<3)|((\4&16)<<2)|(\2&15),((\3&15)<<12)|((\4&15)<<8)|\1
	endm
clock	macro				; the clocks so far to \1; the data cache would keep them
	movec	a2,cacr
	nop
	move.l	(a4),\1
	movec	a3,cacr
	endm
begin	macro
	clock	d5
	move.w	#N-1,d7
	cnop	0,16
.l\1:
	endm
finish	macro				; number, clocks of one round; with two pipes, if not the same: slot 1 takes the DBRA or an addition; so many fewer with LSW=16
	dbra	d7,.l\1
	clock	d6
	sub.l	d5,d6
	move.l	d6,PRINT
	moveq	#\1,d5
	sub.l	#N*(\2),d6
	ifnc	'\3',''
	btst	#2,(OPTS+3).l
	beq.s	.o\@
	add.l	#N*((\2)-(\3)),d6
.o\@:
	endc
	ifnc	'\4',''
	btst	#2,(OPTS+1).l
	beq.s	.w\@
	add.l	#N*(\4),d6
.w\@:
	endc
	add.l	#N/8,d6
	cmp.l	#N/8+N-1,d6
	bhi	bad
	endm

	org	$400
start:	move.l	#$00008000,a2
	move.l	#$80008000,a3
	movec	a3,cacr
	lea	(CLOCK).l,a4
	lea	(BUF).l,a0
	lea	(BUF).l,a1
	moveq	#31,d0
.i:	move.l	#$01020304,(a1)+
	dbra	d0,.i
	moveq	#3,d1
	bra	go
unexp:	moveq	#99,d5
bad:	move.w	d5,FAILREG
	move.w	#$BAD0,DONEREG
	bra	*
	cnop	0,64
go:	bsr	loops
	move.l	(OPTS).l,d0
	btst	#3,d0
	beq.s	.n
	bsr	media
.n:	move.w	#$600D,DONEREG
	bra	*

loops:	begin	10			; DBRA alone
	finish	10,2
	; shifts, each needs the one before: 2 clocks
	begin	1
	rept	4
	lsl.l	#1,d0
	endr
	finish	1,8
	; without that
	begin	2
	rept	2
	lsl.l	#1,d0
	ror.w	#3,d1
	endr
	finish	2,5
	; multiplies: 4 clocks to the result, one a clock
	begin	3
	rept	4
	muls.w	d1,d0
	endr
	finish	3,16
	begin	4
	muls.w	d1,d0
	mulu.l	d1,d2
	muls.w	d1,d3
	mulu.w	#7,d6
	finish	4,5
	; a multiply and its reader, two of them at once
	begin	5
	rept	2
	move.w	d1,d0
	muls.w	#77,d0
	move.w	d1,d2
	mulu.w	#99,d2
	add.l	d0,d3
	add.l	d2,d3
	endr
	finish	5,17,15
	; 64-bit product: three uops
	begin	6
	rept	4
	mulu.l	d1,d2:d0
	endr
	finish	6,24
	; the flags of a shift: one clock more than its register
	begin	7
	rept	4
	lsr.l	#1,d0
	scs	d2
	endr
	finish	7,17,16
	; an integer loop beside FADD, that does not wait for it
	fmove.l	#1,fp0
	fmove.l	#2,fp1
	begin	8
	fadd.x	fp0,fp1
	add.l	d1,d0
	add.l	d1,d2
	add.l	d1,d3
	finish	8,5
	fmove.l	#3,fp3
	fmove.l	#5,fp4
	begin	14			; one FPU operation a clock
	fadd.x	fp0,fp1
	fmove.x	fp0,fp2
	fmul.x	fp0,fp3
	fsub.x	fp0,fp4
	fmove.x	fp0,fp5
	finish	14,6
	begin	15			; each needs the one before: 5 clocks
	fmove.x	fp0,fp1
	fadd.x	fp0,fp1
	fmul.x	fp1,fp1
	finish	15,12
	move.l	#$40000000,(a0)
	nop
	begin	16			; operands from memory
	fmove.d	(a0),fp2
	move.l	(a0),d2
	fadd.s	(a0),fp3
	move.l	4(a0),d3
	finish	16,6,5
	fmove.s	#$7F800000,fp5
	fmove.x	fp5,fp6
	begin	17			; divide: only the next one waits
	fmove.x	fp0,fp1
	fdiv.x	fp3,fp1
	rept	8
	add.l	d1,d2
	endr
	fsub.x	fp1,fp4
	finish	17,32
	begin	32			; a root, and the next one waits
	fsqrt.x	fp3,fp1
	fsub.x	fp1,fp4
	finish	32,33
	begin	33			; infinities, each needs the one before
	fadd.x	fp5,fp6
	fmove.x	fp6,fp7
	fmove.x	fp7,fp6
	finish	33,15
	begin	44			; one a clock
	fmove.x	fp5,fp2
	fcmp.x	fp0,fp5
	fadd.x	fp5,fp3
	fmul.x	fp0,fp6
	fsub.x	fp0,fp7
	finish	44,6
	fmove.s	#$7FC00000,fp5
	fmove.x	fp5,fp6
	fmove.x	fp5,fp7
	begin	45			; the same with NaNs
	fmove.x	fp5,fp2
	fcmp.x	fp0,fp5
	fadd.x	fp5,fp3
	fmul.x	fp0,fp6
	fsub.x	fp0,fp7
	finish	45,6
	begin	34			; FNOP with nothing pending: one clock, it does not wait for the additions
	fadd.x	fp0,fp1
	fnop
	fmove.x	fp0,fp2
	fnop
	fsub.x	fp0,fp4
	fnop
	fmove.x	fp0,fp5
	fnop
	finish	34,9
	; arithmetic with an integer: two passes, 6 clocks to the next one, also when that adds to the same register; 10 to one that reads the result
	fmove.l	#0,fp3
	fmove.l	#0,fp6
	begin	35
	rept	4
	fadd.l	(a0),fp3
	endr
	finish	35,24
	begin	36
	fadd.l	d1,fp4
	fadd.x	fp4,fp5
	finish	36,12
	begin	37
	fcmp.w	(a0),fp0
	fadd.x	fp0,fp6
	finish	37,8
	begin	59			; ... behind what makes the other operand: it waits 2 clocks in RR, for EX must know whether that is a denormal (T085)
	fadd.x	fp0,fp3
	fadd.l	d1,fp3
	finish	59,13
	begin	60			; ... and nothing is lost with 2 clocks of other work between
	fadd.x	fp0,fp3
	muls.w	d1,d3
	muls.w	d1,d2
	fadd.l	d1,fp3
	finish	60,13
	; these hold the CPU; the additions are for a memory port that is slower than the stores
	begin	18
	fmove.s	fp0,(a0)
	rept	16
	add.l	d1,d2
	endr
	finish	18,20,19
	begin	19
	fmove.d	fp0,(a0)
	rept	24
	add.l	d1,d2
	endr
	finish	19,29,28,1
	begin	24			; a compare of what is in the register file: its branch comes right behind it (T081)
	fcmp.x	fp0,fp3
	fbgt	.n
	addq.l	#1,d2
.n:	finish	24,4
	fmove.l	#3,fp3
	fmove.l	#4,fp4
	begin	54
	rept	4
	fcmp.x	fp3,fp4
	fblt	bad
	endr
	finish	54,9
	begin	55
	rept	2
	ftst.x	fp3
	fbeq	bad
	addq.l	#1,d3
	addq.l	#1,d2
	endr
	finish	55,9,7
	fmove.l	#0,fp6
	begin	56			; ... of a sum: 5 clocks for that, 4 for the answer
	fadd.x	fp3,fp6
	fcmp.x	fp3,fp6
	fblt	bad
	finish	56,11
	begin	57			; ... with an integer: two passes, 9 clocks
	fcmp.l	d1,fp3
	fbne	bad
	finish	57,11
	begin	58			; FPSR has the codes 14 clocks behind any other operation
	fadd.x	fp3,fp4
	fblt	bad
	finish	58,11
	; the FPU's instructions that only move data; the stack pointer is a0
	lea	(BUF+$100).l,a0
	begin	11			; FPSR to Dn
	fmove.l	fpsr,d2
	finish	11,2
	begin	52			; ... behind an operation
	fadd.x	fp0,fp1
	fmove.l	fpsr,d2
	finish	52,17
	moveq	#$10,d1
	moveq	#0,d3
	begin	12			; Dn to FPCR
	fmove.l	d1,fpcr
	finish	12,2
	begin	53			; ... and operations: they wait for nothing
	fmove.l	d1,fpcr
	fadd.x	fp0,fp1
	fmove.l	d3,fpcr
	fadd.x	fp0,fp2
	finish	53,5
	begin	46			; FPCR written and read
	fmove.l	d3,fpcr
	fmove.l	fpcr,d2
	finish	46,9
	begin	47			; FPCR to memory, and from there
	fmove.l	fpcr,(a0)
	fmove.l	(a0),fpcr
	rept	80			; (see loop 18)
	add.l	d1,d2
	endr
	finish	47,83,82
	begin	48			; an integer out (T080): its operation, and the CPU waits for the number
	fmove.l	fp0,d2
	finish	48,12
	begin	49
	fmove.w	fp0,(a0)
	rept	80			; (see loop 18)
	add.l	d1,d2
	endr
	finish	49,92,91
	begin	50			; ... of a result: 5 clocks more
	fadd.x	fp0,fp1
	fmove.l	fp1,d2
	finish	50,17
	begin	51			; (long)x in C
	fmove.l	d1,fpcr
	fmove.l	fp0,d2
	fmove.l	d3,fpcr
	finish	51,14
	moveq	#3,d1
	begin	13			; a register out
	fmovem.x	fp0,(a0)
	rept	80			; (see loop 18)
	add.l	d1,d2
	endr
	finish	13,88,87
	begin	38			; two in
	fmovem.x	(a0),fp0/fp1
	finish	38,19
	fmove.l	#0,fpcr
	lea	(BUF).l,a0
	; a result as an address: 4 clocks more (two pipes: 5, ap68080_agen.sv)
	moveq	#0,d0
	begin	9
	rept	4
	lsl.l	#1,d0
	move.l	(a0,d0.l),d2
	endr
	finish	9,29,32
	; divides: whatever the operands, DIVx.W 15 clocks to the next instruction, DIVx.L 17, and one more if that wants the remainder
	move.l	#$12345678,d0
	begin	25			; each needs the one before
	rept	4
	divu.w	d1,d0
	endr
	finish	25,61
	begin	26
	rept	4
	divs.w	#-7,d0
	add.l	d1,d0
	endr
	finish	26,65,64
	begin	27
	rept	4
	divu.l	d1,d0
	endr
	finish	27,69
	begin	28
	rept	4
	divs.l	d1,d2:d0		; 64 by 32 bits; most overflow
	endr
	finish	28,72
	begin	29
	rept	4
	divsl.l	d1,d2:d0
	add.l	d2,d3
	endr
	finish	29,77,76
	moveq	#0,d0
	begin	30			; a quotient as an address: 4 clocks more
	rept	4
	divu.w	d1,d0
	move.l	(a0,d0.l),d2
	endr
	finish	30,81,80
	begin	31
	rept	4
	divu.l	d1,d0
	move.l	(a0,d0.l),d2
	endr
	finish	31,85,84
	; EXG (T066): one clock, alone in its group; both results are operands of the next one
	begin	40
	rept	4
	exg	d0,d2
	endr
	finish	40,5
	begin	41
	rept	2
	exg	d0,d2
	add.l	d0,d3
	exg	d0,d2
	add.l	d2,d3
	endr
	finish	41,9,8
	; ... as an address: the second register like a result, the first a clock later
	move.l	a0,d0
	lea	(a0),a1
	lea	4(a0),a5
	begin	42
	rept	4
	exg	d0,a1
	move.l	(a1),d3
	endr
	finish	42,25,24
	begin	43
	rept	4
	exg	a1,a5
	move.l	(a1),d3
	endr
	finish	43,29,28
	rts

media:	amx	1,8,0,8			; e0, e1 from themselves: known values
	amx	10,8,8,8
	amx	10,9,9,9
	; each needs the one before: 2 clocks
	begin	20
	rept	4
	amx	17,8,9,9
	endr
	finish	20,8
	; without that: one a clock
	begin	21
	amx	17,8,9,10
	amx	19,8,9,11
	amx	9,8,9,12
	amx	17,8,9,13
	finish	21,5
	; a filter step on four words: load, multiply, add, twice
	begin	22
	rept	2
	dc.w	$FE10,$0A01		; load (a0),e2
	amx	$1B,10,9,11		; pmull e2,e1,e3
	dc.w	$FE28,$0C01,8		; load 8(a0),e4
	amx	$1B,12,9,13		; pmull e4,e1,e5
	amx	17,11,14,14		; paddw e3,e6,e6
	amx	17,13,14,14		; paddw e5,e6,e6
	endr
	finish	22,27,27,4		; (each load is one step)
	; a result in Dn: 4 clocks to its reader
	begin	23
	rept	4
	amx	17,8,9,0		; paddw e0,e1,d0
	add.l	d0,d2
	endr
	finish	23,21,20
	rts
