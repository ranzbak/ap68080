; AP68080 (T018): the clocks of t_fpmove.s, rows 1087 to 1094, moved here unchanged with their limits (the AP68040 needs 7 clocks for a
; load): loops of the common moves into and out of the FPU, code and data in the caches, the clock from bench register $F2AC.
; Its line is dropped with CINVL before it is read; where that has no effect both readings are the same and every row passed.
; So a row of 512 instructions in less than 512 clocks fails too, with its number + 100: the clock stands still.
; Waits for CINVL (T020) and for an FPU that overlaps: tb/sets/int_wait.txt.  What it needs today: doc/ARCHITECTURE.md section 9.
; assembled with vasmm68k_mot -Fbin -m68040

FAILREG	equ	$F100
DONEREG	equ	$F102
CLOCK	equ	$F2AC
BUF	equ	$A000
STK	equ	$B000

failt	macro
	move.w	#\1,d7
	bra	fail_all
	endm

; the 16 instructions \1 (a macro) 40 times, the last 32 within \2 clocks
; each 16, else fail \3
clk	macro
	moveq	#39,d7
	cnop	0,16
.l\@:	cmp.w	#31,d7
	bne.s	.n\@
	fnop
	cinvl	dc,(a5)
	move.l	(a5),d6
.n\@:	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	\1
	dbra	d7,.l\@
	fnop
	cinvl	dc,(a5)
	move.l	(a5),d5
	sub.l	d6,d5
	cmp.l	#512,d5
	bhs.s	.run\@
	failt	\3+100
.run\@:	cmp.l	#\2*32+60,d5
	bls.s	.ok\@
	failt	\3
.ok\@:
	endm

cldd	macro
	fmove.d	(a0),fp1
	endm
clds	macro
	fmove.s	(a0),fp1
	endm
cldn	macro
	fmove.l	d1,fp1
	endm
cimx	macro
	fadd.x	#1.5,fp1
	endm
cstd	macro
	fmove.d	fp0,(a1)
	endm
csts	macro
	fmove.s	fp0,(a1)
	endm
cmv2	macro
	fmovem.x	fp2/fp3,-(a2)
	fmovem.x	(a2)+,fp2/fp3
	endm
cmv6	macro
	fmovem.x	fp2-fp7,-(a2)
	fmovem.x	(a2)+,fp2-fp7
	endm

	org	0
	dc.l	STK
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:
	move.l	#$0000C020,d0		; DTT0: $00xxxxxx copyback
	movec	d0,dtt0
	lea	(CLOCK).l,a5
	move.l	#$80008000,d0
	movec	d0,cacr
	fmove.l	#0,fpcr
; ------------------------------------------------ clocks
	lea	(v_d).l,a0
	lea	(BUF).l,a1
	lea	(STK-64).l,a2
	moveq	#3,d1
	fmove.l	#1,fp0
	fmove.l	#1,fp1
	clk	cldd,112,1087
	clk	clds,96,1088
	clk	cldn,144,1089
	clk	cimx,176,1090
	clk	cstd,144,1091
	clk	csts,128,1092
	clk	cmv2,576,1093
	clk	cmv6,992,1094

;----------------------------------------------------------------- done
	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	#$600D,(DONEREG).l
	bra.s	*

fail_all:
	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

unexp:
	failt	999

	cnop	0,16
	dc.l	0,0
v_b:
	dc.b	$FB
	cnop	0,4
	dc.l	0,0,0,0
v_w:
	dc.b	$FB,$2E
	cnop	0,4
	dc.l	0,0,0,0
v_l:
	dc.b	$00,$01,$E2,$40
	cnop	0,4
	dc.l	0,0,0,0
v_s:
	dc.b	$42,$9A,$00,$00
	cnop	0,4
	dc.l	0,0,0,0
v_d:
	dc.b	$C0,$58,$C0,$00,$00,$00,$00,$00
	cnop	0,4
	dc.l	0,0,0,0
v_x:
	dc.b	$40,$0B,$00,$00,$87,$08,$00,$00,$00,$00,$00,$00
	cnop	0,4
	dc.l	0,0,0,0
