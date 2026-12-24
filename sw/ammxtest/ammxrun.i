; ammxrun.i - runs one data file of AMMX cases (format: README.md)
;
; Shared by the Amiga command (ammxtest.s) and the bench program
; (tb/asm/t_ammxi.s).  Each case: every register gets a known value, the
; case's code runs once, then ALL 32 AMMX registers, the operand's memory
; with 8 bytes on either side, the address registers and the CCR are
; compared.  AMMX is written as dc.w: vasm lacks some of it.
;
; The including program defines:
;   BENCH           (bench only) also run the cases for abs.w and the stack
;                   pointer as an operand's address
;   prehook macro   before each case: its number in d7, the operand at a2
;                   (may use d0-d1/a0-a1)
;   and sends vectors 11 (line F), 4 (illegal) and 8 (privilege) to `linef`
;   with the 68040's frame at (sp).

H_NUM	equ	6			; file header: the instruction's number,
H_CNT	equ	8			; its cases,
H_NAME	equ	12			; its name (18 bytes, zero padded)
H_USER	equ	30			; word: 1 = for user mode only
H_LEN	equ	32
C_CODE	equ	0			; a case: 12 words of code,
C_A	equ	24			; <vea>, b, d, the result
C_B	equ	32
C_D	equ	40
C_RES	equ	48
C_RA	equ	56			; the registers that hold them, <0: none
C_RB	equ	57
C_RD	equ	58
C_DST	equ	59			; -1: the memory operand, -2: none
C_AN	equ	60			; the address register that moves
C_FLAGS	equ	61
C_OFF	equ	62
C_CCR	equ	63
C_PRE	equ	64			; An = the operand's address + this
C_DELTA	equ	68			; An afterwards: + this
C_CELL	equ	69
C_FIX	equ	70			; offset of an absolute address in the code
					; (bit 0: a short one, bit 6: and another
					; one 6 bytes on); the code has what to add
C_CCX	equ	71			; the CCR afterwards
C_LEN	equ	72
FB_STATIC equ	0			; C_FLAGS: operand at the fixed address,
FB_BENCH equ	1			; for the bench only, the CCR may change,
FB_NOCC	equ	2			; must take line F
FB_LINEF equ	3
FB_ILLEG equ	4			; must be an illegal instruction,
FB_BEHIND equ	5			; C_B: what is in memory behind the operand
					; afterwards (MOVE16),
FB_PRIV	equ	6			; must be a privilege violation

K_REG	equ	1			; what runcase found wrong (d0)
K_MEM	equ	2
K_AN	equ	3
K_CCR	equ	4
K_LINEF	equ	5
K_NOLF	equ	6
K_FRAME	equ	7

; a5 = a data file, once after it was loaded: absolute addresses into the
; code.  The caller flushes the caches.
fixup:	move.l	#mems+15,d2
	and.w	#-16,d2
	move.l	d2,absbase
	lea	H_LEN(a5),a0
	move.w	H_CNT(a5),d1
.l:	moveq	#0,d0
	move.b	C_FIX(a0),d0
	beq.s	.n
	bclr	#0,d0
	bne.s	.w
	bclr	#6,d0
	beq.s	.o
	add.l	d2,6(a0,d0.l)
.o:	add.l	d2,(a0,d0.l)
	bra.s	.n
.w:	add.w	d2,(a0,d0.l)
.n:	lea	C_LEN(a0),a0
	subq.w	#1,d1
	bne.s	.l
	rts

; a5 = a data file.  d0 = 0: every case passed, else what was wrong in case
; d7 (a4): see runcase.  d6 = cases passed.
runfile:
	lea	H_LEN(a5),a4
	moveq	#1,d7
	moveq	#0,d6
.l:
	ifnd	BENCH
	btst	#FB_BENCH,C_FLAGS(a4)
	bne.s	.n
	endc
	bsr	runcase
	tst.l	d0
	bne.s	.x
	addq.w	#1,d6
.n:	lea	C_LEN(a4),a4
	addq.w	#1,d7
	cmp.w	H_CNT(a5),d7
	bls.s	.l
	moveq	#0,d0
.x:	rts

setreg	macro				; \1: C_Rx, \2: C_x
	move.b	\1(a4),d0
	bmi.s	.no\@
	lea	(a3,d0.w*8),a0
	move.l	\2(a4),(a0)+
	move.l	\2+4(a4),(a0)
.no\@:
	endm

; a4 = the case, d7 = its number.  d0 = 0, or K_ (what in fwhat, expected and
; got in fexp and fgot).  Keeps d6/d7/a4/a5.
runcase:
	; the registers' values
	lea	bgregs,a0
	lea	inregs,a1
	move.l	a1,a3
	rept	64
	move.l	(a0)+,(a1)+
	endr
	moveq	#0,d0
	setreg	C_RD,C_D
	setreg	C_RB,C_B
	setreg	C_RA,C_A
	; the operand in memory, and what must be there afterwards
	move.l	membase,a2
	btst	#FB_STATIC,C_FLAGS(a4)
	beq.s	.ad
	move.l	absbase,a2
.ad:	move.b	C_OFF(a4),d0
	extb.l	d0
	add.l	d0,a2
	lea	-8(a2),a0
	lea	expmem,a1
	move.l	#$61626364,d0
	move.l	d0,(a0)+
	move.l	d0,(a1)+
	move.l	#$65666768,d0
	move.l	d0,(a0)+
	move.l	d0,(a1)+
	move.l	C_A(a4),(a0)+
	move.l	C_A(a4),(a1)+
	move.l	C_A+4(a4),(a0)+
	move.l	C_A+4(a4),(a1)+
	move.l	#$71727374,d0
	move.l	d0,(a0)+
	move.l	d0,(a1)+
	move.l	#$75767778,d0
	move.l	d0,(a0)+
	move.l	d0,(a1)+
	; the address registers a0-a5, a7 (0: the stack as it is)
	move.b	C_CELL(a4),d0
	extb.l	d0
	add.l	a2,d0
	move.l	d0,ptrcell
	lea	inan,a0
	move.l	a2,d0
	add.l	C_PRE(a4),d0
	move.l	d0,(a0)
	moveq	#6,d1
	move.l	d1,1*4(a0)
	move.l	#$0001FFFC,2*4(a0)
	move.l	#ptrcell-4,3*4(a0)
	move.l	d0,4*4(a0)
	move.l	d0,5*4(a0)
	clr.l	7*4(a0)
	cmp.b	#7,C_AN(a4)
	bne.s	.sp
	move.l	d0,7*4(a0)
.sp:	moveq	#0,d0
	move.b	C_CCR(a4),d0
	move.w	d0,inccr
	clr.w	trapped
	move.l	a4,stubp
	prehook
	; run it: nothing but the case's code between the two marks
	movem.l	d2-d7/a2-a6,-(sp)
	move.l	sp,savsp
	tst.l	inan+7*4
	bne.s	.a7
	move.l	sp,inan+7*4
.a7:	lea	inregs,a6
R	set	0
	rept	32			; load (a6)+,R
	dc.w	$FE1E|((R&16)<<2),((R&15)<<8)|$01
R	set	R+1
	endr
	movem.l	inan,a0-a5
	lea	stubret,a6
	move.l	inan+7*4,a7
	move.w	inccr,ccr
	jmp	([stubp])
stubret:
	move.w	ccr,outccr
	movem.l	a0-a5,outan
	move.l	a7,outan+7*4
	lea	outregs,a6
R	set	0
	rept	32			; store R,(a6)+
	dc.w	$FE1E|((R&16)<<3),((R&15)<<12)|$04
R	set	R+1
	endr
	move.l	savsp,sp
	movem.l	(sp)+,d2-d7/a2-a6
	; line F: taken or not, its frame
	clr.w	fwhat
	move.b	C_FLAGS(a4),d1
	and.b	#(1<<FB_LINEF)|(1<<FB_ILLEG)|(1<<FB_PRIV),d1
	bne.s	.tr
	moveq	#K_LINEF,d0
	tst.w	trapped
	bne	.rts
	bra.s	.res
.tr:	moveq	#K_NOLF,d0
	tst.w	trapped
	beq	.rts
	moveq	#$2C,d2			; expected: the PC, format 0 vector 11
	btst	#FB_LINEF,d1
	bne.s	.lf
	moveq	#$10,d2			; or 4
	btst	#FB_ILLEG,d1
	bne.s	.lf
	moveq	#$20,d2			; or 8
.lf:	move.l	a4,fexp
	move.l	d2,fexp+4
	move.l	trappc,fgot
	moveq	#0,d1
	move.w	trapfmt,d1
	move.l	d1,fgot+4
	moveq	#K_FRAME,d0
	cmp.l	fgot,a4
	bne	.rts
	cmp.w	d2,d1
	bne	.rts
	; the result into what is expected
.res:	moveq	#0,d1
	move.b	C_DST(a4),d1
	bpl.s	.rg
	addq.b	#1,d1
	bne.s	.cmp
	lea	expmem+8,a0
	bra.s	.pt
.rg:	lea	inregs,a0
	lea	(a0,d1.w*8),a0
.pt:	move.l	C_RES(a4),(a0)+
	move.l	C_RES+4(a4),(a0)
	; every register
.cmp:	btst	#FB_BEHIND,C_FLAGS(a4)
	beq.s	.nb
	move.l	C_B(a4),expmem+16
	move.l	C_B+4(a4),expmem+20
.nb:	lea	inregs,a0
	lea	outregs,a1
	rept	64
	cmpm.l	(a0)+,(a1)+
	bne	.badr
	endr
	; the memory
	lea	expmem,a0
	lea	-8(a2),a1
	moveq	#0,d1
.cm:	cmpm.l	(a0)+,(a1)+
	bne	.badm
	addq.w	#1,d1
	cmp.w	#6,d1
	bne.s	.cm
	; the address registers
	move.b	C_AN(a4),d0
	bmi.s	.an
	extb.l	d0
	move.b	C_DELTA(a4),d1
	extb.l	d1
	lea	inan,a0
	add.l	d1,(a0,d0.l*4)
.an:	lea	inan,a0
	lea	outan,a1
	moveq	#0,d1
.ca:	cmpm.l	(a0)+,(a1)+
	bne	.bada
	addq.w	#1,d1
	cmp.w	#8,d1
	bne.s	.ca
	; the CCR
	moveq	#0,d0
	btst	#FB_NOCC,C_FLAGS(a4)
	bne.s	.rts
	moveq	#0,d1
	move.b	C_CCX(a4),d1
	move.w	outccr,d2
	and.w	#$1F,d2
	cmp.w	d1,d2
	beq.s	.rts
	clr.l	fexp
	move.l	d1,fexp+4
	clr.l	fgot
	move.w	d2,d1
	move.l	d1,fgot+4
	moveq	#K_CCR,d0
.rts:	rts
.badr:	move.l	a0,d1
	sub.l	#inregs+4,d1
	lsr.l	#2,d1
	moveq	#K_REG,d0
	bra.s	.q
.badm:	moveq	#K_MEM,d0
.q:	btst	#0,d1			; the whole quad
	beq.s	.ev
	subq.l	#4,a0
	subq.l	#4,a1
.ev:	subq.l	#4,a0
	subq.l	#4,a1
	lsr.w	#1,d1
	move.w	d1,fwhat
	move.l	(a0)+,fexp
	move.l	(a0),fexp+4
	move.l	(a1)+,fgot
	move.l	(a1),fgot+4
	rts
.bada:	move.w	d1,fwhat
	clr.l	fexp
	clr.l	fgot
	move.l	-(a0),fexp+4
	move.l	-(a1),fgot+4
	moveq	#K_AN,d0
	rts

; line F, illegal instruction or privilege violation, the frame at (sp).  In a case's code: back to stubret.
; In the runner's own loads and stores: skip it (the compare then fails).
linef:	addq.w	#1,trapped
	cmp.w	#1,trapped
	bne.s	.pc
	move.l	2(sp),trappc
	move.w	6(sp),trapfmt
.pc:	move.l	d0,-(sp)
	move.l	6(sp),d0
	sub.l	stubp,d0
	cmp.l	#24,d0
	bhs.s	.own
	move.l	#stubret,6(sp)
	bra.s	.x
.own:	addq.l	#4,6(sp)
.x:	move.l	(sp)+,d0
	rte

	cnop	0,4
; what the registers hold when a case says nothing else: all different, D3
; and D6 index registers of some addressing modes (gen.py)
bgregs:
R	set	0
	rept	32
	ifeq	R-3
	dc.l	$83C3A3E3,5
	else
	ifeq	R-6
	dc.l	$86C6A6E6,$0003FFF0
	else
	dc.l	$80C0A0E0+R*$01010101,$90D0B0F0+R*$01010101
	endc
	endc
R	set	R+1
	endr

ammxbss	macro				; the runner's variables, for a BSS section
	cnop	0,4
inregs:	ds.l	64
outregs: ds.l	64
expmem:	ds.l	6
inan:	ds.l	8			; a0-a5, 0, a7
outan:	ds.l	8
ptrcell: ds.l	1
stubp:	ds.l	1
savsp:	ds.l	1
trappc:	ds.l	1
fexp:	ds.l	2
fgot:	ds.l	2
membase: ds.l	1			; the operand's address: a page's start
absbase: ds.l	1			; that of the absolute modes, in mems: 16n
inccr:	ds.w	1
outccr:	ds.w	1
trapped: ds.w	1
trapfmt: ds.w	1
fwhat:	ds.w	1
	ds.w	1
	ds.l	2
mems:	ds.l	16
	endm
