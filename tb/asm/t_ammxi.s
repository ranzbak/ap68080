; AP68040-60: every AMMX instruction, case by case (sw/ammxtest, data/*.dat)
; assembled with vasmm68k_mot -Fbin -m68040
;
; The same data files and runner as the Amiga command sw/ammxtest/ammxtest.
; Failure number = instruction * 100 + case; the bench logs it before with
; five long words: what is wrong, expected, got.  In plain words:
;   python3 sw/ammxtest/gen.py explain <number> <the five long words>
; Every instruction runs up to its first failure; the number is the first
; failing instruction's.
; Without the unit (AMMX = 0): the first instruction must take line F.

FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104
STK	equ	$E800
USTK	equ	$E400
PAGE	equ	$D000			; the operands lie around this page's start
BENCH	equ	1

prehook	macro				; every other pair of cases: the operand not
	btst	#1,d7			; in the data cache
	beq.s	.nf\@
	trap	#0
.nf\@:
	endm

	org	0
base:	dc.l	STK
	dc.l	start
	dc.l	unexp,unexp,linef
	dc.l	unexp,unexp,unexp,linef,unexp,unexp
	dc.l	linef
	rept	20
	dc.l	unexp
	endr
	dc.l	push,super		; trap #0, trap #1
	rept	222
	dc.l	unexp
	endr

	org	$400
start:
	move.l	#$0000C020,d0		; DTT0: $00xxxxxx copyback
	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	clr.w	num
	moveq	#0,d4			; the first failure
	move.l	#PAGE,membase
	move.l	($F2E8).l,d0
	btst	#3,d0
	beq	nounit
	lea	(files).l,a5
	moveq	#ninst-1,d5
.fix:	bsr	fixup
	bsr	nextf
	dbra	d5,.fix
	cpusha	bc
	lea	(files).l,a5
	moveq	#ninst-1,d5
	move.l	($F2E8).l,d0
	btst	#17,d0			; the 128-bit AMMX: without the last file, TRAP64
	beq.s	.v
	subq.w	#1,d5
.v:	lea	(USTK).l,a0
	move.l	a0,usp
.l:	move.w	H_NUM(a5),d0
	mulu.w	#100,d0
	move.w	d0,num
	tst.w	H_USER(a5)
	bne.s	.usr
	btst	#0,H_NUM+1(a5)		; every other file in user mode
	bne.s	.sup
.usr:
	move.w	#0,sr			; as under AmigaOS
.sup:	bsr	runfile
	trap	#1
	tst.l	d0
	beq.s	.ok
	bsr	failed
.ok:	bsr	nextf
	dbra	d5,.l
	tst.w	d4
	bne.s	fail
pass:	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	#$600D,(DONEREG).l
	stop	#$2700
nounit:	clr.w	trapped
	clr.l	stubp
	move.w	#101,d4
	lea	mems,a0
	dc.w	$FE10,$0001		; load (a0),d0
	cmp.w	#1,trapped
	beq.s	pass
	bra.s	fail
; the operand's lines out of the data cache
push:	lea	-8(a2),a0
	cpushl	dc,(a0)
	lea	8(a2),a0
	cpushl	dc,(a0)
	rte
; to supervisor mode
super:	or.w	#$2000,(sp)
	rte
; any other exception: the case that was running
unexp:	moveq	#99,d0
	bsr	failed
fail:	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	d4,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700

; case d7: its number, d0, fwhat, fexp, fgot to the bench's log
failed:	swap	d0
	move.w	fwhat,d0
	moveq	#0,d1
	move.w	num,d1
	add.w	d7,d1
	tst.w	d4
	bne.s	.no
	move.w	d1,d4
.no:	cpusha	dc
	movec	cacr,d2
	moveq	#0,d3
	movec	d3,cacr
	move.l	d1,(LOGREG).l
	move.l	d0,(LOGREG).l
	move.l	fexp,(LOGREG).l
	move.l	fexp+4,(LOGREG).l
	move.l	fgot,(LOGREG).l
	move.l	fgot+4,(LOGREG).l
	movec	d2,cacr
	rts

; a5: the next data file
nextf:	move.w	H_CNT(a5),d0
	mulu.w	#C_LEN,d0
	lea	H_LEN+15(a5,d0.l),a5
	move.l	a5,d0			; each at a multiple of 16
	and.w	#-16,d0
	move.l	d0,a5
	cmp.l	#'AMXT',(a5)
	beq.s	.x
	move.l	a5,d0			; behind the hole at $xF000
	and.l	#$FFFF0000,d0
	add.l	#$F400,d0
	move.l	d0,a5
.x:	rts

	include	"../sw/ammxtest/ammxrun.i"

	ammxbss
num:	ds.w	1

	ds.b	$10000-(*-base)
files:
	include	"../sw/ammxtest/data/bench.i"
