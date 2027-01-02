; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: what a 68040 without an MMU does (doc/ISA.md section 4), every row in supervisor and in user mode:
; the MMU registers and instructions, MOVEC, MOVES, CINV/CPUSH, FSAVE/FRESTORE, the write protection of DTT0/1,
; and the opcodes and registers programs use to find out which CPU they run on.
; Written from the MC68040 User's Manual (UM, appendix B: the MC68EC040) and the M68000 Family Programmer's
; Reference Manual (PRM).  "choice": undefined on the MC68EC040, the reason is in doc/ISA.md.
; assembled with vasmm68k_mot -Fbin -m68040 -no-opt
;
; A failing row does not stop the program: $F104 logs {number, frame word of what happened} and $F100 keeps the first.
; Numbers: 1-299 the table below, plus 500 in user mode; 301-499 the tests written out.
; Bit 3 of the long word at $F2E8 is the core's X080 (MOVEC Rc,Rn in user mode, MOVE16 at any address).

FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104
FCREG	equ	$F120		; the bench fails a write with a function code other than 1
BENCH	equ	$F2E8

got_fw	equ	$3600		; what ended the last run: format and vector offset,
got_sr	equ	$3602		; the frame's SR and PC,
got_pc	equ	$3604
got_ea	equ	$3608		; its long word at 8,
got_fa	equ	$360C		; a format $7 frame's fault address and SSW,
got_ssw	equ	$3610
failed	equ	$3612
got_sp	equ	$3614		; and SP and D1 as they were
got_d1	equ	$3618
svsp	equ	$361C
svregs	equ	$3620
x080	equ	$3640
logl	equ	$3644
zero	equ	$3650		; a long word of 0: a null state frame

USTK	equ	$3200
SSTK	equ	$3400
MSTK	equ	$3C00
BUF	equ	$3800
PROT	equ	$01000000+BUF	; the same memory, through the region the DTTs write protect
PAT	equ	$A5A5C33C	; at BUF before every run
D1I	equ	$11111111	; D1 before every run
SUP	equ	$271F		; the SR of a run: X N Z V C set, none of these instructions changes them
USR	equ	$001F
RAN	equ	33*4		; the frame word of TRAP #1, which ends the code of a run

chkl	macro			; a long word, what it must be, number
	move.l	\1,d6
	cmp.l	#\2,d6
	beq.s	.ok\@
	move.w	#\3,d5
	bsr	bad
.ok\@:
	endm

chkw	macro
	move.w	\1,d6
	cmp.w	#\2,d6
	beq.s	.ok\@
	move.w	#\3,d5
	bsr	bad
.ok\@:
	endm

run	macro			; SR, code, the frame word it must end with, number
	move.w	#\1,d7
	lea	\2(pc),a4
	bsr	exec
	chkw	(got_fw).l,\3,\4
	endm

setcr	macro			; value, control register
	move.l	#\1,d0
	movec	d0,\2
	endm

; number; the vector it takes in supervisor mode, in user mode, and in user mode with X080 (0: none, it runs);
; D1 after it ran; one to three instructions, an exception must name the first
row	macro
	dc.w	\1,\2*4,\3*4,\4*4
	dc.l	\5
	dc.w	.e\@-.b\@
.b\@:	\6
	if	NARG>6
	\7
	endif
	if	NARG>7
	\8
	endif
	trap	#1
.e\@:
	endm

	org	0
	dc.l	$3F00
	dc.l	start
	rept	254
	dc.l	hgen
	endr

	org	$400
start:
	lea	($3F00).l,sp
	clr.w	(failed).l
	clr.l	(zero).l
	moveq	#8,d0
	and.l	(BENCH).l,d0
	move.l	d0,(x080).l
	clr.l	(got_fw).l

;---------------------------------------- after reset (UM 8.2.10, 3.6.1, B.3.3): nothing enabled; the FPU's frame is null
	movec	cacr,d1
	chkl	d1,0,301
	movec	vbr,d1
	chkl	d1,0,302
	movec	tc,d1
	chkl	d1,0,303
	movec	itt0,d1
	movec	itt1,d2
	or.l	d2,d1
	movec	dtt0,d2
	or.l	d2,d1
	movec	dtt1,d2
	or.l	d2,d1
	andi.l	#$8000,d1
	chkl	d1,0,304
	cinva	bc
	bsr	ftest			; null after reset
	chkl	d1,0,305
	fnop
	bsr	ftest			; and after conditionals only (UM 9.8)
	chkl	d1,0,306
	fmove.l	#1,fp0
	bsr	ftest			; else idle: version $41, size 0
	chkl	d1,$41000000,307
	frestore (zero).l
	bsr	ftest
	chkl	d1,0,308

;---------------------------------------- the table, in both modes
	lea	table(pc),a4
tloop:	move.w	(a4)+,d5		; the number, 0 ends the table
	beq	tdone
	movem.w	(a4)+,d2-d4
	move.l	(a4)+,a5		; D1
	move.w	(a4)+,d6		; the code's length with the TRAP
	move.w	#SUP,d7
	bsr	trow
	move.w	d3,d2
	tst.l	(x080).l
	beq.s	.no
	move.w	d4,d2
.no:	add.w	#500,d5
	move.w	#USR,d7
	bsr	trow
	add.w	d6,a4
	bra	tloop

trow:	bsr	clean
	bsr	exec
	tst.w	d2
	bne.s	.trap
	cmp.w	#RAN,(got_fw).l
	bne.s	.bad
	cmp.l	(got_d1).l,a5
	bne.s	.bad
	lea	(a4,d6.w),a6		; to its end
	bra.s	.pc
.trap:	cmp.w	(got_fw).l,d2
	bne.s	.bad
	move.l	a4,a6			; the instruction itself
.pc:	cmp.l	(got_pc).l,a6
	bne.s	.bad
	cmp.w	(got_sr).l,d7
	bne.s	.bad
	cmp.l	#SSTK-8,(got_sp).l	; a four-word frame
	bne.s	.bad
	rts
.bad:	bra	bad

table:
; the registers of the MMU: read as zero, writes do nothing (choice; TC.E must not read back as set, or
; 68040.library builds translation tables)
	row	1,0,8,8,0,<movec d0,tc>,<movec tc,d1>
	row	2,0,8,0,0,<movec tc,d1>
	row	3,0,8,8,0,<movec d0,urp>,<movec urp,d1>
	row	4,0,8,0,0,<movec urp,d1>
	row	5,0,8,8,0,<movec d0,srp>,<movec srp,d1>
	row	6,0,8,0,0,<movec srp,d1>
	row	7,0,8,8,0,<movec d0,mmusr>,<movec mmusr,d1>
	row	8,0,8,0,0,<movec mmusr,d1>
; the transparent translation (access control) registers keep the bits they have (UM 3.1.3); E is left 0 here
	row	10,0,8,8,$FFFF6364,<movec d4,itt0>,<movec itt0,d1>
	row	11,0,8,0,0,<movec itt0,d1>
	row	12,0,8,8,$FFFF6364,<movec d4,itt1>,<movec itt1,d1>
	row	13,0,8,0,0,<movec itt1,d1>
	row	14,0,8,8,$FFFF6364,<movec d4,dtt0>,<movec dtt0,d1>
	row	15,0,8,0,0,<movec dtt0,d1>
	row	16,0,8,8,$FFFF6364,<movec d4,dtt1>,<movec dtt1,d1>
	row	17,0,8,0,0,<movec dtt1,d1>
; CACR has two bits (UM 4.2).  Kickstart writes $A09 and takes bit 0 or 9 read back as a 68020 or 68030; SetPatch
; takes bit 14 as a 68060
	row	20,0,8,8,$80008000,<movec d0,cacr>,<movec cacr,d1>
	row	21,0,8,8,0,<movec d3,cacr>,<movec cacr,d1>
	row	22,0,8,0,0,<movec cacr,d1>
; the other registers of the 68040
	row	30,0,8,8,7,<movec d0,sfc>,<movec sfc,d1>
	row	31,0,8,0,5,<movec sfc,d1>
	row	32,0,8,8,7,<movec d0,dfc>,<movec dfc,d1>
	row	33,0,8,0,5,<movec dfc,d1>
	row	34,0,8,8,-1,<movec d0,usp>,<movec usp,d1>
	row	35,0,8,0,USTK,<movec usp,d1>
	row	36,0,8,8,0,<movec d2,vbr>,<movec vbr,d1>
	row	37,0,8,0,0,<movec vbr,d1>
	row	38,0,8,8,-1,<movec d0,msp>,<movec msp,d1>
	row	39,0,8,0,MSTK,<movec msp,d1>
	row	40,0,8,0,SSTK,<movec isp,d1>
; registers the 68040 does not have: illegal instruction (UM 8.2.4, PRM 6-23), in user mode the privilege first.
; $808 is PCR, by which 68060 and 68080 are told apart: not there until it is unlocked (T043)
	row	50,4,8,8,0,<dc.w $4E7A,$1008>	; BUSCR
	row	51,4,8,8,0,<dc.w $4E7B,$2008>
	row	52,4,8,8,0,<dc.w $4E7A,$1802>	; CAAR
	row	53,4,8,8,0,<dc.w $4E7B,$2802>
	row	54,4,8,8,0,<dc.w $4E7A,$1808>	; PCR
	row	55,4,8,8,0,<dc.w $4E7B,$2808>
	row	56,4,8,8,0,<dc.w $4E7A,$1FFF>
	row	57,4,8,8,0,<dc.w $4E7B,$2FFF>
; PFLUSH and PTEST: no operation in supervisor mode (PRM 6-37, 6-72), they never take vector 4 or 11 (UM B.6);
; MMUSR stays 0 (choice)
	row	60,0,8,8,D1I,<pflushn (a0)>
	row	61,0,8,8,D1I,<pflush (a0)>
	row	62,0,8,8,D1I,<pflushan>
	row	63,0,8,8,D1I,<pflusha>
	row	64,0,8,8,0,<ptestr (a0)>,<movec mmusr,d1>
	row	65,0,8,8,0,<ptestw (a0)>,<movec mmusr,d1>
	row	66,0,8,8,D1I,<movec d0,tc>,<pflusha>,<ptestr (a3)>
; the words around them, the 68060's PLPA and LPSTOP, and the 68030's MMU: line F in both modes (UM 3.7.3, 9.6.1)
	row	70,11,11,11,0,<dc.w $F520>
	row	71,11,11,11,0,<dc.w $F540>
	row	72,11,11,11,0,<dc.w $F550>
	row	73,11,11,11,0,<dc.w $F560>
	row	74,11,11,11,0,<dc.w $F570>
	row	75,11,11,11,0,<dc.w $F588>	; PLPAW (A0)
	row	76,11,11,11,0,<dc.w $F5C8>	; PLPAR (A0)
	row	77,11,11,11,0,<dc.w $F800,$01C0,$2700>	; LPSTOP
	row	78,11,11,11,0,<dc.w $F010,$4000>	; PMOVE (A0),TC
	row	79,11,11,11,0,<dc.w $F010,$6000>	; PMOVE (A0),MMUSR
	row	80,11,11,11,0,<dc.w $F000,$2400>	; PFLUSHA
	row	81,11,11,11,0,<dc.w $F010,$8210>	; PTESTR
; CINV and CPUSH: no cache selected is no operation; scope 0 is not an instruction (PRM 6-4)
	row	90,0,8,8,D1I,<cinvl dc,(a0)>
	row	91,0,8,8,D1I,<cinvl ic,(a0)>
	row	92,0,8,8,D1I,<cinvp bc,(a0)>
	row	93,0,8,8,D1I,<cinva bc>
	row	94,0,8,8,D1I,<cpushl dc,(a0)>
	row	95,0,8,8,D1I,<cpushp dc,(a0)>
	row	96,0,8,8,D1I,<cpushp ic,(a0)>
	row	97,0,8,8,D1I,<cpusha bc>
	row	98,0,8,8,D1I,<dc.w $F408>	; CINVL, no cache
	row	99,0,8,8,D1I,<dc.w $F438>	; CPUSHA, no cache
	row	100,11,11,11,0,<dc.w $F400>
	row	101,11,11,11,0,<dc.w $F4C0>
	row	102,11,11,11,0,<dc.w $F4E0>
; MOVES, and the FPU's privileged instructions
	row	110,0,8,8,PAT,<moves.l (a0),d1>
	row	111,0,8,8,-1,<moves.l d0,(a0)>,<moves.l (a0),d1>
	row	112,0,8,8,0,<fsave (a0)>,<moves.l (a0),d1>
	row	113,0,8,8,D1I,<frestore (a2)>
; no instruction at all
	row	120,4,4,4,0,<dc.w $4AFC>
	row	121,4,4,4,0,<dc.w $4AFA>	; BGND
	row	122,10,10,10,0,<dc.w $A000>
	row	123,11,11,11,0,<dc.w $FA00>
	dc.w	0
tdone:

;---------------------------------------- RTE with the format $4 frame of the LC040 and EC040, which have no FPU
; (UM 8.4.5): this core has one, so it takes a format error, as the 68040
	run	SUP,c_rte4,14*4,310
	chkl	(got_pc).l,c_rte4i,311

;---------------------------------------- MOVES: the function code of the bus (UM 3.2.5, table 3-2): the instruction
; spaces are data spaces; 0, 3, 4 and 7 read and write memory without a fault (choice)
	bsr	clean
	setcr	1,dfc
	moves.b	d0,(FCREG).l
	setcr	2,dfc
	moves.b	d0,(FCREG).l
	moveq	#7,d3
.fc:	movec	d3,sfc
	movec	d3,dfc
	move.l	d3,d1
	moves.l	d1,(BUF).l
	moveq	#-1,d1
	moves.l	(BUF).l,d1
	cmp.l	d3,d1
	beq.s	.fok
	move.w	#320,d5
	bsr	bad
.fok:	dbra	d3,.fc

;---------------------------------------- write protection by the data access control registers (UM B.3.1, B.3.2,
; 3.1.3): vector 2, format $7, SSW with ATC set, the access as in table 3-2, memory unchanged
wp	macro			; SR, code, SSW, number
	move.l	#PAT,(BUF).l
	run	\1,\2,$7008,\4
	move.w	(got_ssw).l,d6
	and.w	#$077F,d6
	chkw	d6,\3,\4+1
	chkl	(got_fa).l,PROT,\4+2
	chkl	(BUF).l,PAT,\4+3
	endm
wr	macro			; SR, code, number: the same write goes through
	move.l	#PAT,(BUF).l
	run	\1,\2,RAN,\3
	chkl	(BUF).l,-1,\3+1
	endm

	setcr	$0100C004,dtt0		; $01xxxxxx, both modes, W
	wp	SUP,c_wr,$0405,330
	wp	USR,c_wr,$0401,334
	run	SUP,c_tas,$7008,338	; a read-modify-write is a write
	run	SUP,c_rd,RAN,340
	chkl	(got_d1).l,PAT,341
	run	USR,c_rd,RAN,342
	setcr	$01008004,dtt0		; user accesses only
	wr	SUP,c_wr,344
	wp	USR,c_wr,$0401,346
	wp	SUP,c_ms1,$0401,350	; MOVES is matched by its function code, not by the S bit
	wp	SUP,c_ms2,$0401,354
	wr	SUP,c_ms5,358
	wr	SUP,c_ms6,360
	setcr	$0100A004,dtt0		; supervisor accesses only
	wr	USR,c_wr,362
	wp	SUP,c_wr,$0405,364
	wr	SUP,c_ms1,368
	wp	SUP,c_ms6,$0405,370
	setcr	$01004004,dtt0		; E clear
	wr	SUP,c_wr,374
	setcr	$0302C004,dtt0		; base $03, bit 1 of the address ignored
	wp	SUP,c_wr,$0405,376
	setcr	$0100C000,dtt0		; both match: DTT0 counts
	setcr	$0100C004,dtt1
	wr	SUP,c_wr,380
	setcr	$0100C004,dtt0
	setcr	$0100C000,dtt1
	wp	SUP,c_wr,$0405,382
	bsr	clean
	setcr	$00FFC004,itt0		; W in an ITT: fetches do not write, nothing is protected
	setcr	$00FFC004,itt1
	wr	SUP,c_wr,386
	wr	USR,c_wr,388
	bsr	clean

;---------------------------------------- trace on change of flow (UM 8.2.6): the no-operations are traced too
	lea	t0tab(pc),a3
	move.w	#400,d4
.t0:	move.w	(a3)+,d0
	beq.s	.t0end
	lea	t0tab(pc),a4
	add.w	d0,a4
	move.w	#SUP|$4000,d7
	bsr	exec
	lea	2(a4),a4		; behind the MOVEQ, which is not traced
	cmp.w	#$2024,(got_fw).l
	bne.s	.t0bad
	cmp.l	(got_ea).l,a4
	beq.s	.t0ok
.t0bad:	move.w	d4,d5
	bsr	bad
.t0ok:	addq.w	#1,d4
	bra.s	.t0
.t0end:

;---------------------------------------- the data cache.  Every check reads memory: the cache is emptied first.  Clearing DE
; alone does not do that: on the real 68040 a hit is still served, so nothing here relies on either
; no register matches: write-through (UM 3.1.2, 3.6.1, 4.3)
	bsr	clean
	lea	($12000).l,a0
	move.l	#1,(a0)
	setcr	$80000000,cacr
	move.l	(a0),d1
	move.l	#$101,(a0)
	cinva	dc
	setcr	0,cacr
	chkl	(a0),$101,410
; copyback: CPUSHP pushes the 4 KB page, also with bit 14 (8 KB pages) written to TC (UM B.6)
	bsr	cbset
	cpushp	dc,(a1)
	cinva	dc
	setcr	0,cacr
	chkl	(a0),$101,411
	chkl	$FF0(a0),$103,412
; CINVP leaves the pages beside it alone.  What it drops may be lost, so that is not checked
	bsr	cbset
	cinvp	dc,(a1)
	cpusha	dc
	setcr	0,cacr
	chkl	-16(a0),$100,413
	chkl	$1000(a0),$104,414
; CINVL drops the 16 bytes named; dirty data beside them survives, however long the cache's line is
	bsr	cbset
	cinvl	dc,(a2)
	cpusha	dc
	setcr	0,cacr
	chkl	(a0),$101,415
	chkl	$20(a0),$120,416
	chkl	$30(a0),$130,417
	bsr	clean

;---------------------------------------- MOVE16, in user mode: the 68040 ignores address bits 3-0 (PRM 4-126), the
; 68080 does not (X080)
	lea	($13000).l,a0
	move.l	#$00010203,d0
	moveq	#7,d1
.fill:	move.l	d0,(a0)+
	add.l	#$04040404,d0
	dbra	d1,.fill
	moveq	#11,d1
.clr:	clr.l	(a0)+
	dbra	d1,.clr
	run	USR,c_m16,RAN,430
	lea	($13020).l,a0
	tst.l	(x080).l
	bne.s	.m080
	chkl	(a0),$00010203,431
	chkl	12(a0),$0C0D0E0F,432
	chkl	16(a0),0,433
	bra.s	.m16e
.m080:	chkl	(a0),$00000005,434
	chkl	12(a0),$0E0F1011,435
	chkl	16(a0),$12131400,436
.m16e:	chkl	(got_d1).l,$13015+$13033,437

;---------------------------------------- the end
	tst.w	(failed).l
	bne.s	.fail
	move.w	#$600D,(DONEREG).l
.d:	bra.s	.d
.fail:	move.w	#$BAD0,(DONEREG).l
.f:	bra.s	.f

;---------------------------------------- code of the runs
c_rte4:	lea	f_rte4(pc),sp
c_rte4i: rte
c_wr:	move.l	d0,(a3)
	trap	#1
c_rd:	move.l	(a3),d1
	trap	#1
c_tas:	tas	(a3)
	trap	#1
c_ms1:	moveq	#1,d2
	bra.s	c_ms
c_ms2:	moveq	#2,d2
	bra.s	c_ms
c_ms5:	moveq	#5,d2
	bra.s	c_ms
c_ms6:	moveq	#6,d2
c_ms:	movec	d2,dfc
	moves.l	d0,(a3)
	trap	#1
c_m16:	lea	($13005).l,a0
	lea	($13023).l,a1
	move16	(a0)+,(a1)+
	move.l	a0,d1
	add.l	a1,d1
	trap	#1

	dc.l	0,0			; room for the format error's frame
f_rte4:	dc.w	SUP
	dc.l	c_rd
	dc.w	$402C
	dc.l	0,0

t0	macro
	dc.w	\1-t0tab
	endm
t0tab:	t0	c_t0
	t0	c_t1
	t0	c_t2
	t0	c_t3
	t0	c_t4
	t0	c_t5
	dc.w	0
c_t0:	moveq	#0,d1
	pflusha
	trap	#1
c_t1:	moveq	#0,d1
	ptestr	(a0)
	trap	#1
c_t2:	moveq	#0,d1
	movec	d0,tc
	trap	#1
c_t3:	moveq	#0,d1
	cinva	ic
	trap	#1
c_t4:	moveq	#0,d1
	cpusha	dc
	trap	#1
c_t5:	moveq	#0,d1
	moves.l	(a0),d1
	trap	#1

;---------------------------------------- subroutines
; run the code at a4 with the SR d7 until an exception (TRAP #1 at its end): got_* say what it was.
; It starts with D0 = -1, D1 = D1I, D2 = 0, D3 = $A09, D4 = $FFFF7FFF, A0 = BUF (holds PAT), A2 = a null state
; frame, A3 = PROT.  The registers of the caller are kept.
exec:
	movem.l	d0-d5/a0-a3,-(sp)
	move.l	sp,(svsp).l
	lea	(USTK).l,a0
	move.l	a0,usp
	setcr	MSTK,msp
	moveq	#5,d0
	movec	d0,sfc
	movec	d0,dfc
	move.l	#PAT,(BUF).l
	lea	(SSTK).l,sp
	clr.w	-(sp)
	move.l	a4,-(sp)
	move.w	d7,-(sp)
	moveq	#-1,d0
	move.l	#D1I,d1
	moveq	#0,d2
	move.l	#$A09,d3
	move.l	#$FFFF7FFF,d4
	lea	(BUF).l,a0
	lea	(zero).l,a2
	lea	(PROT).l,a3
	rte

hgen:
	move.l	d1,(got_d1).l
	move.l	sp,(got_sp).l
	move.w	(sp),(got_sr).l
	move.l	2(sp),(got_pc).l
	move.w	6(sp),(got_fw).l
	move.l	8(sp),(got_ea).l
	move.w	$C(sp),(got_ssw).l
	move.l	$14(sp),(got_fa).l
	move.l	(svsp).l,sp
	cpusha	bc
	moveq	#0,d0
	movec	d0,cacr
	movem.l	(sp)+,d0-d5/a0-a3
	rts

; all access control registers and TC to 0
clean:
	moveq	#0,d0
	movec	d0,tc
	movec	d0,itt0
	movec	d0,itt1
	movec	d0,dtt0
	movec	d0,dtt1
	movec	d0,cacr
	cpusha	bc
	rts

; copyback for $00xxxxxx and dirty long words around and in the page at a0 = $14000 (a1: inside it, a2: its second
; line); memory holds other values.  Bit 14 of TC written, which would make it an 8 KB page
cbset:
	bsr	clean
	lea	($14000).l,a0
	lea	$800(a0),a1
	lea	$10(a0),a2
	moveq	#1,d1
	bsr.s	.wr
	setcr	$4000,tc
	setcr	$0000C020,dtt0
	setcr	$80000000,cacr
	move.l	(a0),d1
	move.l	#$100,d1
.wr:	move.l	d1,-16(a0)		; $100
	addq.l	#1,d1
	move.l	d1,(a0)			; $101
	addq.l	#2,d1
	move.l	d1,$FF0(a0)		; $103
	addq.l	#1,d1
	move.l	d1,$1000(a0)		; $104
	add.l	#$C,d1
	move.l	d1,$10(a0)		; $110
	add.l	#$10,d1
	move.l	d1,$20(a0)		; $120
	add.l	#$10,d1
	move.l	d1,$30(a0)		; $130
	rts

; FSAVE as exec does it: the frame must be one long word; it comes back in d1
ftest:
	lea	(BUF+$40).l,a0
	move.l	#-1,-(a0)
	addq.l	#4,a0
	fsave	-(a0)
	move.l	(a0),d1
	cmp.l	#BUF+$3C,a0
	beq.s	.ok
	move.w	#309,d5
	bsr.s	bad
.ok:	rts

; the number d5 failed
bad:
	tst.w	(failed).l
	bne.s	.log
	move.w	d5,(FAILREG).l
.log:	addq.w	#1,(failed).l
	move.w	d5,(logl).l
	move.w	(got_fw).l,(logl+2).l
	move.l	(logl).l,(LOGREG).l
	rts
