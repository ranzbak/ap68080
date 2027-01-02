; SPDX-License-Identifier: GPL-2.0-or-later
; T027: runs FPU instructions that a 68040 leaves to software through the FPSP of 68040.library, in the reference model.
;
; tools/fpacc_ref.py puts the relocated library at LIB and the calls at RECS.  The library's own start-up code runs here
; against a stub of exec.library, so its handlers get onto vectors 11 and 48 to 55 as on an Amiga.  Then each call runs in
; user mode; the entries through these vectors are counted.  Any other exception, and any that the library passes on to
; the handler that was there before it, ends the call.  So does a watchdog interrupt after 60,000 instructions.
;
; Printed ($F104): the start-up's result (12 long words), then for each call 8 long words:
; result .X (or packed) 3, result .D 2, FPSR, traps (n11 << 16 | n48..54 << 8 | n55, or $FFFF0000 | vector), instructions

FAILREG	equ	$F100
DONEREG	equ	$F102
PRINT	equ	$F104
IPL	equ	$F110
WATCH	equ	$F148
STEPS	equ	$F2AC

EXEC	equ	$7000			; the stub's base, vectors at negative offsets
LIBBASE	equ	$1C400
LIB	equ	$20000
LIBEND	equ	$2AC00
HEAP	equ	$30000			; what AllocMem gives
RECS	equ	$40000
R_CODE	equ	0			; address of the routine
R_K	equ	2			; k factor of a packed store
R_A	equ	4			; source: double or packed
R_B	equ	16			; destination operand: double
R_FPCR	equ	24
R_LEN	equ	28

	org	0
	dc.l	$C000
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
count:	dc.l	0			; calls (from the script)
haspcr:	dc.l	0			; not 0: make PCR readable first
libinit: dc.l	0			; the library's init function, 0: no library
tool:	dc.l	0			; an Amiga program to run then (sw/fixfpsp),
runs:	dc.l	0			; how often,
option:	dc.l	0			; what its ReadArgs() finds

start:	move.l	#.spent,8.w		; the bench fails the first read at $xxxxF140, whatever the upper half: here, not in a record
	tst.l	$F140
.spent:	lea	$C000,sp
	move.l	#unexp,8.w
	move.l	#trap1,33*4.w
	move.l	#trap2,34*4.w
	clr.l	alerted
	tst.l	haspcr.w
	beq.s	.nopcr
	move.l	#$04400101,d0		; the key (ref/ap68080_ref.h)
	dc.w	$4E7B,$0808		; movec d0,pcr
.nopcr:	move.l	#$80008000,d0		; both caches on, as Kickstart leaves them
	movec	d0,cacr
	move.l	#LIBBASE,d0
	move.l	d0,a4
	move.w	#$200,$10(a4)		; negative and positive size, as MakeLibrary leaves them
	move.w	#$BA,$12(a4)
	move.w	#40,EXEC+$14.w		; lib_Version: Kickstart 3.1
	sub.l	a0,a0
	lea	EXEC.w,a6
	move.w	#$4EF9,d0
	move.w	d0,-$1E(a6)		; Supervisor(a5): the function ends with RTE
	move.l	#superv,-$1C(a6)
	move.w	d0,-$6C(a6)		; Alert(d7)
	move.l	#alert,-$6A(a6)
	move.w	d0,-$228(a6)		; OpenLibrary: whatever it is, its functions return 0; mmu.library's -36 then says "no MMU"
	move.l	#openl,-$226(a6)
	move.w	d0,-198(a6)
	move.l	#alloc,-196(a6)
	move.w	d0,-798(a6)		; ReadArgs, PutStr
	move.l	#rdargs,-796(a6)
	move.w	d0,-948(a6)
	move.l	#putstr,-946(a6)
	move.l	#heap0,heapp
	move.w	d0,-$114(a6)		; FindName: input.device is there, nothing else
	move.l	#findn,-$112(a6)
	move.w	#$4E75,d0
	move.w	d0,-$78(a6)		; Disable, Enable, Forbid, Permit leave all registers alone
	move.w	d0,-$7E(a6)
	move.w	d0,-$84(a6)
	move.w	d0,-$8A(a6)
	move.l	a4,d0
	move.l	libinit.w,d1
	beq.s	.nolib
	move.l	d1,a1
	jsr	(a1)
	bra.s	.libd
.nolib:	move.l	#$8000,d1		; no library that takes the bench's registers out of the data cache: STEPS
	movec	d1,cacr
.libd:	move.l	d0,libres
	move.l	runs.w,d7		; the tool: as a program of the Amiga, in user mode
	beq.s	.notool
	move.l	#memhd,EXEC+322.w
	move.l	a6,4.w
.tool:	bsr	libsum
	move.l	#$C0DE0071,PRINT
	move.l	d0,PRINT
	lea	$B000,a0
	move.l	a0,usp
	move.l	d7,-(sp)
	move.l	tool.w,a1
	move.w	#0,sr
	jsr	(a1)
	trap	#2			; -> .back
.back:	move.l	(sp)+,d7
	move.l	d0,PRINT
	bsr	libsum
	move.l	d0,PRINT
	subq.l	#1,d7
	bne.s	.tool
.notool:
	move.l	#$C0DE0027,PRINT
	move.l	libres,PRINT
	move.l	alerted,PRINT
	movec	tc,d0
	move.l	d0,PRINT
	movec	itt0,d0
	move.l	d0,PRINT
	movec	itt1,d0
	move.l	d0,PRINT
	movec	dtt0,d0
	move.l	d0,PRINT
	movec	dtt1,d0
	move.l	d0,PRINT
	movec	cacr,d0
	move.l	d0,PRINT
	movec	vbr,d0
	move.l	d0,PRINT
	moveq	#0,d1			; how many of the vectors point into the library
	lea	vecs(pc),a2
	lea	saved,a3
	movec	vbr,a1			; 37.30 moves the vectors
.hook:	move.w	(a2)+,d0		; count in front of the library's handler
	beq.s	.hooked
	lea	(a1,d0.w),a0
	move.l	(a0),d2
	move.l	d2,(a3)+
	cmp.l	#LIB,d2
	bcs.s	.not
	addq.l	#1,d1
.not:	move.w	(a2)+,d2
	ext.l	d2
	move.l	d2,(a0)
	bra.s	.hook
.hooked:
	move.l	d1,PRINT
	move.l	EXEC+$128.w,PRINT	; AttnFlags

	lea	RECS,a5
	move.l	count.w,d7
	beq	finish
next:	lea	$C000,sp		; (also from an exception that nobody expected)
	lea	$B000,a0
	move.l	a0,usp
	clr.l	-(sp)
	frestore (sp)+
	clr.l	n11
	clr.l	n48
	clr.l	n55
	move.w	#0,IPL
	move.w	#60000,WATCH
	move.w	#0,sr			; user mode
	fmove.d	R_A(a5),fp1
	fmove.d	R_B(a5),fp0
	lea	R_A(a5),a0
	lea	out,a1
	clr.l	(a1)
	clr.l	4(a1)
	clr.l	8(a1)
	moveq	#0,d0
	move.b	R_K+1(a5),d0
	move.w	R_CODE(a5),a2
	fmove.l	R_FPCR(a5),fpcr
	fmove.l	#0,fpsr
	clr.l	n55			; (a denormal argument comes in through vector 55)
	jsr	(a2)			; d2, d3: clock before and after, d4: FPSR
	move.l	n11,d5
	swap	d5
	move.w	n48+2,d5
	lsl.w	#8,d5
	move.b	n55+3,d5
	fmove.l	#0,fpcr
	fmove.d	fp0,outd
	cmp.w	#PACKOUT,a2
	beq.s	.print
	fmove.x	fp0,(a1)
.print:	move.l	(a1),PRINT
	move.l	4(a1),PRINT
	move.l	8(a1),PRINT
	move.l	outd,PRINT
	move.l	outd+4,PRINT
	move.l	d4,PRINT
	move.l	d5,PRINT
	sub.l	d2,d3
	subq.l	#2,d3
	move.l	d3,PRINT
more:	lea	R_LEN(a5),a5
	subq.l	#1,d7
	beq.s	finish
	trap	#0
finish:	move.w	#$600D,DONEREG
.stop:	bra.s	.stop

; vectors nobody expects here, the watchdog (26), and trap #0 (32) between two calls
unexp:	move.w	6(sp),d0
	and.w	#$FFF,d0
	lsr.w	#2,d0
	cmp.w	#32,d0
	beq	next
	clr.l	PRINT
	clr.l	PRINT
	clr.l	PRINT
	clr.l	PRINT
	clr.l	PRINT
	clr.l	PRINT
	swap	d0
	move.w	#$FFFF,d0
	swap	d0
	move.l	d0,PRINT
	clr.l	PRINT
	tst.l	d7
	beq	bad			; before the first call
	lea	R_LEN(a5),a5
	subq.l	#1,d7
	beq.s	finish
	bra	next
bad:	move.w	#$BAD0,DONEREG
	bra.s	bad

vecs:	dc.w	11*4,h11,48*4,h48,49*4,h49,50*4,h50,51*4,h51,52*4,h52,53*4,h53,54*4,h54,55*4,h55,0
hook	macro
	addq.l	#1,\1
	move.l	saved+\2*4,-(sp)
	rts
	endm
h11:	hook	n11,0
h48:	hook	n48,1
h49:	hook	n48,2
h50:	hook	n48,3
h51:	hook	n48,4
h52:	hook	n48,5
h53:	hook	n48,6
h54:	hook	n48,7
h55:	hook	n55,8

;----------------------------------------------------------------------- the calls, 32 bytes each: the script knows the places
call	macro
	move.l	STEPS,d2
	\1
	fmove.l	fpsr,d4			; (and wait for the result)
	move.l	STEPS,d3
	rts
	cnop	0,32
	endm

	org	$2000			; Fop.X FP1,FP0
n	set	0
	rept	128
	move.l	STEPS,d2
	dc.w	$F200,$0400+n
	fmove.l	fpsr,d4			; (and wait for the result)
	move.l	STEPS,d3
	rts
	cnop	0,32
n	set	n+1
	endr
	org	$3000			; FMOVECR #n,FP0
n	set	0
	rept	128
	move.l	STEPS,d2
	dc.w	$F200,$5C00+n
	fmove.l	fpsr,d4			; (and wait for the result)
	move.l	STEPS,d3
	rts
	cnop	0,32
n	set	n+1
	endr
	org	$4000
	call	<fmove.p (a0),fp0>	; $4000
PACKOUT	equ	*
	call	<fmove.p fp1,(a1){d0}>	; $4020
	call	<fsin.d (a0),fp0>	; $4040
	call	<fetox.d (a0),fp0>	; $4060
	call	<fsincos.x fp1,fp0:fp3>	; $4080: the cosine

;----------------------------------------------------------------------- exec.library, as much as the start-up code calls
	org	EXEC-$3C0		; (and dos.library, for the tool)
	rept	160
	moveq	#0,d0			; success for what has no result, "not found" for the rest
	rts
	nop
	endr
	org	EXEC
	dcb.b	$128,0
	dc.w	$004F			; AttnFlags: 68040 with its FPU; the 68881 and 68882 bits come with the library (40.2 asks for them)
	dc.w	0
	dcb.b	$100,0
superv:	trap	#1			; from user and from supervisor mode; the function gets the frame for its RTE
	rts
trap1:	jmp	(a5)
trap2:	move.l	2(sp),a0		; back from user mode
	addq.l	#8,sp
	jmp	(a0)
libsum:	lea	LIB,a0
	moveq	#0,d0
.l:	rol.l	#1,d0
	add.l	(a0)+,d0
	cmp.l	#LIBEND,a0
	bcs.s	.l
	rts
alloc:	move.l	heapp,d1
	add.l	d1,d0
	addq.l	#7,d0
	and.w	#$FFF8,d0
	move.l	d0,heapp
	move.l	d1,d0
	rts
rdargs:	move.l	d2,a0
	move.l	option.w,(a0)
	moveq	#1,d0
	rts
putstr:	move.l	d1,a0
	move.l	#$7E000000,d0
.c:	move.b	(a0)+,d0
	beq.s	.end
	move.l	d0,PRINT
	bra.s	.c
.end:	rts
	cnop	0,4
exlist:	dc.l	memhd,0,memhd		; MemList: one region, all of the memory
memhd:	dc.l	exlist+4,exlist,0,0,0,0,$100000
openl:	move.l	a6,d0
	rts
findn:	moveq	#0,d0
	cmp.b	#'i',(a1)
	bne.s	.no
	move.l	a6,d0
.no:	rts
alert:	move.l	d7,alerted
	rts

alerted	equ	$A000
heapp	equ	$A080
libres	equ	$A084
heap0	equ	HEAP
n11	equ	$A004
n48	equ	$A008
n55	equ	$A00C
out	equ	$A010
outd	equ	$A020
saved	equ	$A040
