; SPDX-License-Identifier: GPL-2.0-or-later
; FixFPSP [CHECK/S] -- makes the FPSP of 68040.library (the part that calculates FSIN, FCOS, FTAN, FTENTOX, the
; logarithms and packed decimal output, which a 68040 leaves to software) right on an FPU with 53 mantissa bits.  The
; FPSP counts on 64 bits in some constants.  They are changed in memory; the file on disk stays as it is.
;
; All or nothing: every place is found by what is in it, as often as it must be there, before the first byte is changed.
; An FPU with 64 bits (a real 68040, 68881, 68882) is left alone.
; Return code: 0 repaired, already repaired, or nothing to do; 5 (CHECK) a repair is needed; 10 refused, nothing was
; changed; 20 bad arguments or no dos.library 36.

_LVOSupervisor   equ	-30
_LVODisable      equ	-120
_LVOEnable       equ	-126
_LVOForbid       equ	-132
_LVOPermit       equ	-138
_LVOAllocMem     equ	-198
_LVOFreeMem      equ	-210
_LVOCloseLibrary equ	-414
_LVOOpenLibrary  equ	-552
_LVOCacheClearU  equ	-636
_LVOReadArgs     equ	-798
_LVOFreeArgs     equ	-858
_LVOPutStr       equ	-948
AttnFlags	equ	296
MemList		equ	322
mh_Lower	equ	20
mh_Upper	equ	24
MAGIC		equ	$46465053	; in front of our routine for the logarithms
WINDOW		equ	$C000		; the FPSP is within 48 KB of its handlers

	section	code,code
start:	movem.l	d2-d7/a2-a6,-(sp)
	moveq	#20,d7
	move.l	4.w,a6
	lea	dosname(pc),a1
	moveq	#36,d0
	jsr	_LVOOpenLibrary(a6)
	move.l	d0,dosbase
	beq	.x
	move.l	d0,a6
	lea	template(pc),a0
	move.l	a0,d1
	move.l	#args,d2
	moveq	#0,d3
	jsr	_LVOReadArgs(a6)
	move.l	d0,d6
	bne.s	.args
	lea	badtxt(pc),a0
	bsr	say
	bra.s	.close
.args:	move.l	4.w,a6
	move.l	d6,-(sp)
	bsr.s	main
	move.l	(sp)+,d6
	move.l	d0,d7
	move.l	dosbase,a6
	move.l	d6,d1
	jsr	_LVOFreeArgs(a6)
.close:	move.l	4.w,a6
	move.l	dosbase,a1
	jsr	_LVOCloseLibrary(a6)
.x:	move.l	d7,d0
	movem.l	(sp)+,d2-d7/a2-a6
	rts

;--------------------------------------------------------------------------------------------------- the decisions
; a6 = exec -> d0 = return code
main:	move.w	AttnFlags(a6),d0
	and.w	#$48,d0
	cmp.w	#$48,d0			; a 68040 or better with its own FPU
	lea	cputxt(pc),a0
	bne	refuse
	fmove.l	#0,fpcr
	bsr	find			; d5 = 0: not there, 1: as it was made, 2: repaired by us, 3: something else
; the width of the mantissa
	fmove.s	#1,fp0
	fmove.d	#1.1102230246251565E-16,fp1	; 2^-53: a tie, lost in 53 bits
	fadd.x	fp0,fp1
	fcmp.x	fp0,fp1
	fbeq.w	.not54
	lea	widetxt(pc),a0
	bsr	say
	cmp.w	#1,d5
	bne.s	.done
	bsr	sine
.done:	moveq	#0,d0
	rts
.not54:	fmove.d	#2.220446049250313E-16,fp1	; 2^-52: must be there
	fadd.x	fp0,fp1
	fcmp.x	fp0,fp1
	lea	narrowtxt(pc),a0
	fbeq.w	refuse
	lea	nonetxt(pc),a0
	tst.w	d5
	beq	refuse
	lea	othertxt(pc),a0
	cmp.w	#3,d5
	beq	refuse
	cmp.w	#2,d5
	bne.s	.old
	lea	againtxt(pc),a0
	bsr	say
	bsr	sine
	tst.l	d0
	beq.s	.done
	moveq	#10,d0
	rts
.old:	tst.l	args
	beq.s	.repair
	lea	needtxt(pc),a0
	bsr	say
	bsr	sine
	moveq	#5,d0
	rts
.repair:
	lea	beftxt(pc),a0
	bsr	say
	bsr	sine
	moveq	#logend-logfix,d0
	moveq	#1,d1			; MEMF_PUBLIC; stays allocated
	jsr	_LVOAllocMem(a6)
	lea	memtxt(pc),a0
	tst.l	d0
	beq.s	refuse
	move.l	d0,a5
	jsr	_LVODisable(a6)
	bsr	change
	jsr	_LVOEnable(a6)
	jsr	_LVOCacheClearU(a6)
	lea	afttxt(pc),a0
	bsr	say
	bsr	sine
	tst.l	d0
	beq	.done
	lea	wrongtxt(pc),a0
	bsr	say
	moveq	#10,d0
	rts
refuse:	bsr	say
	lea	leftxt(pc),a0
	bsr	say
	moveq	#10,d0
	rts

;--------------------------------------------------------------------------------------------------- finding it
; d5: see main.  found: the places, in the order of the table `pats`
find:	movem.l	a2-a5,-(sp)
	moveq	#0,d5
	lea	getvec(pc),a5
	jsr	_LVOSupervisor(a6)	; d0 = the handler of vector 55, a part of the FPSP
	jsr	_LVOForbid(a6)
	move.l	MemList(a6),a0		; the memory it is in: we must not read outside
.mem:	tst.l	(a0)
	beq	.end			; in ROM, or nowhere
	cmp.l	mh_Lower(a0),d0
	bcs.s	.next
	cmp.l	mh_Upper(a0),d0
	bcs.s	.here
.next:	move.l	(a0),a0
	bra.s	.mem
.here:	btst	#0,d0
	bne	.end
	move.l	d0,d2
	sub.l	#WINDOW,d2
	bcs.s	.low
	cmp.l	mh_Lower(a0),d2
	bcc.s	.lowok
.low:	move.l	mh_Lower(a0),d2
.lowok:	move.l	d0,d3
	add.l	#WINDOW,d3
	cmp.l	mh_Upper(a0),d3
	bls.s	.highok
	move.l	mh_Upper(a0),d3
.highok:
	lea	pats(pc),a2
	lea	found,a3
	moveq	#0,d4			; places found, of all kinds
	moveq	#0,d6			; 1: a kind that is not there as often as it must be
.kind:	move.w	(a2)+,d0		; words to compare
	beq.s	.all
	move.w	(a2)+,d1		; how often it must be there
	bsr	search
	add.w	d0,d4
	cmp.w	d0,d1
	beq.s	.kind
	moveq	#1,d6
	bra.s	.kind
.all:	lea	pat2(pc),a2		; our own work
	lea	found2,a3
	move.w	(a2)+,d0
	move.w	(a2)+,d1
	bsr	search
	tst.w	d0
	beq.s	.notours
	moveq	#3,d5
	subq.w	#1,d0
	bne.s	.end
	move.l	found2,a0
	move.l	6(a0),a0		; the routine that is called there, and what is in front of it
	cmp.l	#MAGIC,-4(a0)
	bne.s	.end
	cmp.w	#1,d4			; the table of the logarithms still has its first line, the others are changed
	bne.s	.end
	moveq	#2,d5
	bra.s	.end
.notours:
	tst.w	d4
	beq.s	.end
	moveq	#3,d5
	tst.w	d6
	bne.s	.end
	move.l	found+F_PI,a0		; both tables are whole
	move.w	#65*4,d0
	bsr	sum
	cmp.l	#$B5D40AC7,d0
	bne.s	.end
	move.l	found+F_LOG,a0
	move.w	#64*8,d0
	bsr	sum
	cmp.l	#$B4CCA5D4,d0
	bne.s	.end
	move.l	found+F_CODE,a0		; and the instruction that we replace has log 2 as its operand
	addq.l	#8,a0
	add.w	(a0),a0
	lea	log2(pc),a1
	moveq	#2,d0
.log2:	move.l	(a0)+,d1
	not.l	d1
	cmp.l	(a1)+,d1
	bne.s	.end
	dbf	d0,.log2
	moveq	#1,d5
.end:	jsr	_LVOPermit(a6)
	movem.l	(sp)+,a2-a5
	rts

getvec:	movec	vbr,a0
	move.l	55*4(a0),d0
	rte

; a2 = pattern of d0 words, looked for from d2 to d3 -> d0 = how often; a2 behind it, a3: the places (at most d1 are
; written) and behind them.  The words are inverted, so that this program never finds itself; 0: any word will do.
search:	movem.l	d1/d4-d7/a4,-(sp)
	move.w	d1,d5
	move.w	d0,d6
	ext.l	d6
	move.l	d2,a0
	move.l	d3,a4
	sub.l	d6,a4
	sub.l	d6,a4			; the last place where it fits
	moveq	#0,d0
.at:	move.w	(a2),d1			; (the first word always counts)
	not.w	d1
.fast:	cmp.l	a4,a0
	bhi.s	.done
	cmp.w	(a0)+,d1
	bne.s	.fast
	move.l	a0,a1
	move.l	a2,d7
	addq.l	#2,a2
	move.w	d6,d4
	subq.w	#2,d4
.word:	move.w	(a1)+,d1
	not.w	d1
	tst.w	(a2)+
	beq.s	.any
	cmp.w	-2(a2),d1
	bne.s	.differ
.any:	dbf	d4,.word
	addq.w	#1,d0
	tst.w	d5
	beq.s	.differ
	subq.w	#1,d5
	move.l	a0,(a3)
	subq.l	#2,(a3)+
.differ:
	move.l	d7,a2
	bra.s	.at
.done:	add.l	d6,a2
	add.l	d6,a2
	ext.l	d5
	lsl.l	#2,d5
	add.l	d5,a3
	movem.l	(sp)+,d1/d4-d7/a4
	rts

sum:	move.w	d0,d1			; a0, d0 long words -> d0
	subq.w	#1,d1
	moveq	#0,d0
.l:	rol.l	#1,d0
	add.l	(a0)+,d0
	dbf	d1,.l
	rts

;--------------------------------------------------------------------------------------------------- changing it
; a5 = memory for logfix
change:	movem.l	d2-d6/a2-a3,-(sp)
	lea	found,a3
; Above 15 pi the argument is reduced in steps, with an integer quotient times pi/2 in two parts of 32 bits.  Quotients
; of at most 21 bits make the products exact in 53 bits, and adding 2^52 (not 2^63) makes them integers.
	moveq	#1,d0
.red:	move.l	(a3)+,a0
	move.w	#$14,4(a0)
	move.w	#$13,12(a0)
	dbf	d0,.red
	moveq	#1,d0
.two:	move.l	(a3)+,a0
	move.l	#$59800000,2(a0)
	dbf	d0,.two
; Packed output: the quotient whose decimal places are printed was cut, and then got less than one unit of 53 bits added.
; Rounding up (RP) does what was meant.  It is below 1 all the same: the dividend is a 53-bit number below 10^n.
	move.l	(a3)+,a0
	move.w	#$30,6(a0)
; FTENTOX: log10(2)/64 in two parts; the first in 33 bits, so that its product with 20 bits is exact
	move.l	(a3)+,a0
	fmove.d	(a0),fp0
	and.l	#$FFF00000,4(a0)
	fsub.d	(a0),fp0		; exact
	fadd.x	8(a0),fp0
	fmove.x	fp0,8(a0)
; Below 15 pi: a table of N pi/2, N = -32 to 32, as extended + single.  The extended part in 53 bits, the rest to the single.
	move.l	(a3)+,a0
	moveq	#64,d5
.pi:	move.l	4(a0),d1		; the mantissa's upper half; 0 for N = 0
	beq.s	.pinext
	move.l	8(a0),d0
	move.l	d0,d2
	and.l	#$7FF,d2		; what goes
	sub.l	d2,d0
	btst	#10,d2
	beq.s	.pidown
	add.l	#$800,d0		; rounded up (the checksum says which values: the exponent stays as it is)
	moveq	#0,d3
	addx.l	d3,d1
	sub.l	#$800,d2
.pidown:
	move.l	d1,4(a0)
	move.l	d0,8(a0)
	fmove.l	d2,fp0
	move.l	(a0),d1			; times 2^(exponent - 63), with the sign
	sub.l	#63<<16,d1
	move.l	d1,scale
	move.l	#$80000000,scale+4
	clr.l	scale+8
	fmul.x	scale,fp0		; exact
	fadd.s	12(a0),fp0
	fmove.s	fp0,12(a0)
.pinext:
	lea	16(a0),a0
	dbf	d5,.pi
; The logarithms: x = 2^K Y, Y in [1,2), log x = K log 2 + log F + log(Y/F) with F from a table of 64.  For x a little
; below 1 the first two cancel.  So for F above sqrt 2 the table gets log F - log 2, and logfix makes K one larger.
	move.l	(a3)+,a0
	lea	27*32(a0),a2		; the first with F > sqrt 2: 1 + 55/128
	move.l	(a3),a3			; the place in the code
	lea	8(a3),a1
	add.w	(a1),a1			; log 2: exponent $3FFE, d2:d3
	movem.l	4(a1),d2-d3
	lea	logfix(pc),a0
	move.l	a5,a1
	moveq	#(logend-logfix)/2-1,d0
.copy:	move.w	(a0)+,(a1)+
	dbf	d0,.copy
	move.l	a2,logcmp-logfix+2(a5)
	move.l	#$3FFE0000,logval-logfix(a5)
	movem.l	d2-d3,logval-logfix+4(a5)
	move.w	#$4EB9,4(a3)		; jsr
	lea	logcmp-logfix(a5),a0
	move.l	a0,6(a3)
	moveq	#64-27-1,d5
.log:	movem.l	20(a2),d0-d1		; log F, exponent $3FFD or $3FFE
	cmp.w	#$3FFE,16(a2)
	beq.s	.same
	lsr.l	#1,d0
	roxr.l	#1,d1
.same:	move.l	d2,d4			; log 2 - log F
	move.l	d3,d6
	sub.l	d1,d6
	subx.l	d0,d4
	move.w	#$BFFE,d0		; negative
.norm:	tst.l	d4
	bmi.s	.normed
	add.l	d6,d6
	addx.l	d4,d4
	subq.w	#1,d0
	bra.s	.norm
.normed:
	move.w	d0,16(a2)
	movem.l	d4/d6,20(a2)
	lea	32(a2),a2
	dbf	d5,.log
	movem.l	(sp)+,d2-d6/a2-a3
	rts

	cnop	0,4
logfix:	dc.l	MAGIC
logcmp:	cmp.l	#0,a0			; a0 = the line of the table, fp1 = K; what follows wants K log 2 in fp1
	bcs.s	.low
	fadd.s	#1,fp1
.low:	fmul.x	logval(pc),fp1
	rts
	cnop	0,4
logval:	dc.l	0,0,0
logend:

;--------------------------------------------------------------------------------------------------- FSIN(100)
; prints it -> d0 = 0: right
sine:	movem.l	d2-d7/a2-a3,-(sp)
	fmove.s	#100,fp1
	fsin.x	fp1,fp0
	fmove.x	fp0,fp1
	fsub.d	#-0.5063656411097588,fp1
	fabs.x	fp1
	moveq	#0,d7
	fcmp.s	#4.440892098500626E-16,fp1	; 4 units of the last place
	fblt.w	.right
	moveq	#1,d7
.right:	lea	buf,a2
	ftst.x	fp0
	fbge.w	.plus
	move.b	#'-',(a2)+
	fneg.x	fp0
.plus:	moveq	#0,d6			; a sine is not above 1; what comes out of a wrong FPSP can be
.big:	fcmp.s	#1,fp0
	fblt.w	.small
	fdiv.s	#10,fp0
	addq.w	#1,d6
	cmp.w	#99,d6
	bne.s	.big
.small:	move.b	#'0',(a2)+
	move.b	#'.',(a2)+
	fmul.d	#1E16,fp0		; 16 places, in two halves of 8
	fmove.l	#$10,fpcr		; cut
	fmove.x	fp0,fp1
	fdiv.d	#1E8,fp1
	fmove.l	fp1,d2
	fmove.l	#0,fpcr
	fmove.l	d2,fp1
	fmul.d	#1E8,fp1
	fsub.x	fp1,fp0
	fmove.l	fp0,d3
	bpl.s	.lo
	subq.l	#1,d2
	add.l	#100000000,d3
.lo:	cmp.l	#100000000,d3
	bcs.s	.lo2
	addq.l	#1,d2
	sub.l	#100000000,d3
.lo2:	move.l	d2,d0
	moveq	#8,d1
	bsr.s	dec
	move.l	d3,d0
	moveq	#8,d1
	bsr.s	dec
	tst.w	d6
	beq.s	.noexp
	move.b	#'E',(a2)+
	move.b	#'+',(a2)+
	moveq	#0,d0
	move.w	d6,d0
	moveq	#2,d1
	bsr.s	dec
.noexp:	clr.b	(a2)
	lea	sintxt(pc),a0
	bsr.s	say
	lea	buf,a0
	bsr.s	say
	lea	oktxt(pc),a0
	tst.w	d7
	beq.s	.ok
	lea	notoktxt(pc),a0
.ok:	bsr.s	say
	move.l	d7,d0
	movem.l	(sp)+,d2-d7/a2-a3
	rts

dec:	add.w	d1,a2			; d0 in d1 digits to a2
	move.l	a2,a0
	subq.w	#1,d1
.d:	divul.l	#10,d4:d0
	add.b	#'0',d4
	move.b	d4,-(a0)
	dbf	d1,.d
	rts

say:	movem.l	d2/a6,-(sp)		; a0 = text
	move.l	dosbase,a6
	move.l	a0,d1
	jsr	_LVOPutStr(a6)
	movem.l	(sp)+,d2/a6
	rts

;--------------------------------------------------------------------------------------------------- what the FPSP has
inv	macro
	rept	NARG
	dc.w	(~\+)&$FFFF
	endr
	endm
any	equ	$FFFF
pats:	dc.w	7,2			; cmpi.l #$1c,d0; ble; subi.l #$1b,d0
	inv	$0C80,$0000,$001C,any,$0480,$0000,$001B
	dc.w	4,2			; ori.l #2^63 (single),d2; move.l d2,
	inv	$0082,$5F00,$0000,$2D42
	dc.w	6,1			; fmove.l #RZ,fpcr; fdiv fp2,fp0
	inv	$F23C,$9000,$0000,$0010,$F200,$0820
	dc.w	10,1			; log10(2)/64 in two parts
	inv	$3F73,$4413,$509F,$8000,$BFCD
	inv	$0000,$C021,$9DC1,$DA99,$4FD2	; (vasm macros take 9)
	dc.w	6,1			; -16 pi, the first line of the table of N pi/2
	inv	$C004,$0000,$C90F,$DAA2,$2168,$C235
	dc.w	6,1			; 128/129, the first line of the table of the logarithms
	inv	$3FFE,$0000,$FE03,$F80F,$E03F,$80FE
	dc.w	9,1			; fmul.x (a0),fp0; fmul.x log2(pc),fp1; fmove.x fp0,fp2; fmul.x fp2,fp2
	inv	$F210,$4823,$F23A,$48A3,any,$F200,$0100,$F200,$0923
	dc.w	0
pat2:	dc.w	9,1			; the same code with our jsr
	inv	$F210,$4823,$4EB9,any,any,$F200,$0100,$F200,$0923
log2:	dc.l	~$3FFE0000,~$B17217F7,~$D1CF79AC

dosname:	dc.b	"dos.library",0
template:	dc.b	"CHECK/S",0
badtxt:		dc.b	"FixFPSP [CHECK]",10,0
cputxt:		dc.b	"No 68040 with an FPU.",10,0
widetxt:	dc.b	"This FPU has more than 53 mantissa bits, the FPSP is right as it is. Nothing to do.",10,0
narrowtxt:	dc.b	"This FPU has less than 53 mantissa bits.",10,0
nonetxt:	dc.b	"No FPSP found (is 68040.library loaded? Run this after SetPatch).",10,0
othertxt:	dc.b	"This FPSP is not one that this program knows, or something else has changed it.",10,0
againtxt:	dc.b	"The FPSP is already repaired.",10,0
needtxt:	dc.b	"The FPSP needs the repair (FixFPSP without CHECK).",10,0
memtxt:		dc.b	"No memory.",10,0
leftxt:		dc.b	"Nothing was changed.",10,0
beftxt:		dc.b	"Before: ",0
afttxt:		dc.b	"FPSP repaired. After: ",0
wrongtxt:	dc.b	"The result is still wrong. Please reboot without FixFPSP and report this.",10,0
sintxt:		dc.b	"FSIN(100) = ",0
oktxt:		dc.b	", right.",10,0
notoktxt:	dc.b	", WRONG (-0.5063656411097588 is right).",10,0
		dc.b	"$VER: FixFPSP 1.0 (25.12.2026)",0

	section	data,bss
dosbase:	ds.l	1
args:		ds.l	1
found:		ds.l	9		; in the order of pats
F_PI	equ	6*4
F_LOG	equ	7*4
F_CODE	equ	8*4
found2:		ds.l	2
scale:		ds.l	3
buf:		ds.b	40
