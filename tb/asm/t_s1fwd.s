; AP68040 dual issue: a second-slot result read by the instructions just
; behind a change of flow.  sim/ddr3_cpu's pattern program read D0 as 0 at
; the top of a loop (MOVE.L D0,D1 two clocks after the DBRA, D0 written by
; an ADDQ in the second slot beside the BNE before it): an xsim artefact
; (findings/rtg-review/dual-issue-bug.md in the Minimig tree), not the
; core's, but the class is worth a bench.  Each case runs a loop whose
; head reads the register a second-slot instruction writes at its end,
; then the same loop with NOPs (serializing: no pairs, no forwarding) as
; the reference; the sums of what the head read must agree, and with
; DUAL the loops must have paired (CNT pairs or more).  Each loop runs at
; both word alignments: the writer pairs in one of them (20-24 of the 24
; passes, checked with +trace 2026-12-20; tb's $F2F8 counts all pairs).
; Without the second slot's EX forwarding (bcast) case 1 fails.
; assembled with vasmm68k_mot -Fbin -m68040
;   1-3    ADDQ.L #1,D0 beside a not-taken BNE.W, DBRA; 0, 1, 2 MOVEQs
;          between the pair and the DBRA
;   4-9    SUBQ.W, ADD.B Dy, EOR.L Dy, NEG.L, SWAP, MOVEQ as the writer
;   10     the pair {SUBI.W #1,D6 / SUBQ.L #1,D0}, then BNE.S back on the
;          second slot's flags
;   11     the pair {BMI.W (not taken) / ADDQ}, then BRA.S back
;   12-13  NEG.L / SWAP in the second slot, then a forward BMI on its
;          result: taken every second pass (mispredicted), the head's read
;          at the target and on the fall-through
;   14-15  ADDQ.L #2,A0 / SUBQ.L #1,A0 (the second slot's AG adder), DBRA
;          and BNE (on the first slot's SUBI.W #1,D6) loops
;   16-17  ADDQ.L #4,A0 with the head loading through (A0): the base
;          interlock after a second-slot write, DBRA and BRA loops
;   19     case 1's sum against its closed form
;   98     an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
OPTS	equ	$F2E8		; the core's options: bit 2 DUAL
NPAIR	equ	$F2F8		; second-slot commits
CNT	equ	24		; passes

failt	macro
	move.w	#\1,d7
	bra	fail_all
	endm

; the writer, "\3 \4,\5" (\4 blank: "\3 \5"), and \2 MOVEQs after it;
; \1: 0 in the second slot, 1 alone between NOPs (the reference)
wr	macro
	ifne	\1
	nop
	endc
	ifb	\4
	\3	\5
	else
	\3	\4,\5
	endc
	rept	\2
	moveq	#0,d5
	endr
	ifne	\1
	nop
	endc
	endm

; the head: read the register \2 (\3: 0 the register, 1 through it) into
; D1 and add it to \1
hd	macro
	ifeq	\3
	move.l	\2,d1
	else
	move.l	(\2),d1
	endc
	add.l	d1,\1
	endm

; one loop, summing what its head reads into \1: \2 the loop (0 DBRA,
; 1 BNE on the last flags set: the writer's, or SUBI.W #1,D6's beside an
; address register, 2 BRA, 3 BMI after the pair, taken when the writer's result is
; negative), \3 the register, \4 the head's mode, \5 MOVEQs after the
; writer, \6 \7 the writer's operation and source, \8 the reference,
; \9 the loop two bytes on from a long word (whether the writer pairs
; depends on its alignment: each case runs both)
lp	macro
	bra.w	.s\@
	cnop	0,4
.s\@:
	ifne	\9
	moveq	#0,d5
	endc
	ifeq	\4
	ifeq	\2-1
	move.l	#CNT,\3
	else
	move.l	#$C0DE0001,\3
	endc
	else
	lea	tbl(pc),\3
	endc
	move.l	#$5A5AA5A5,d4
	moveq	#0,d5
	move.w	#CNT-1,d6
	ifeq	\2-0
.l\@:	hd	\1,\3,\4
	tst.l	d5
	bne.w	fail_all
	wr	\8,\5,\6,\7,\3
	dbra	d6,.l\@
	endc
	ifeq	\2-1
	addq.w	#1,d6
.l\@:	hd	\1,\3,\4
	subi.w	#1,d6		; (two words: the writer is its companion)
	wr	\8,\5,\6,\7,\3
	bne.s	.l\@
	endc
	ifeq	\2-2
.l\@:	hd	\1,\3,\4
	subq.w	#1,d6
	bmi.w	.x\@
	wr	\8,\5,\6,\7,\3
	bra.s	.l\@
.x\@:
	endc
	ifeq	\2-3
.l\@:	hd	\1,\3,\4
	tst.l	d5
	bne.w	fail_all	; (not taken: the writer is its companion)
	wr	\8,\5,\6,\7,\3
	bmi.s	.t\@
	hd	\1,\3,\4
.t\@:	dbra	d6,.l\@
	endc
	hd	\1,\3,\4
	endm

; a case: \1 its number, then lp's \2..\7; the loops in D2, their
; references in D3; with DUAL the loops committed at least CNT pairs (a
; pass of one loop)
case	macro
	moveq	#0,d2
	moveq	#0,d3
	clr.l	(NPAIR).l
	lp	d2,\2,\3,\4,\5,\6,\7,0,0
	lp	d2,\2,\3,\4,\5,\6,\7,0,1
	move.l	(NPAIR).l,d7
	lp	d3,\2,\3,\4,\5,\6,\7,1,0
	lp	d3,\2,\3,\4,\5,\6,\7,1,1
	cmp.l	d2,d3
	beq.s	.c\@
.b\@:	failt	\1
.c\@:	btst	#2,(OPTS+3).l
	beq.s	.k\@
	cmp.l	#CNT,d7
	blo.s	.b\@
.k\@:
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:
	move.l	#$0000A040,d0		; DTT1: supervisor data noncachable
	movec	d0,dtt1			; (the bench registers)
	move.l	#$80008000,d0
	movec	d0,cacr

	case	1,0,d0,0,0,addq.l,#1
	cmp.l	#(50*$C0DE0001+600)&$FFFFFFFF,d2	; the closed form, once
	beq.s	.k1
	failt	19
.k1:	case	2,0,d0,0,1,addq.l,#1
	case	3,0,d0,0,2,addq.l,#1
	case	4,0,d0,0,0,subq.w,#3
	case	5,0,d0,0,0,add.b,d4
	case	6,0,d0,0,0,eor.l,d4
	case	7,0,d0,0,0,neg.l,
	case	8,0,d0,0,0,swap,
	case	9,0,d0,0,0,moveq,#-7
	case	10,1,d0,0,0,subq.l,#1
	case	11,2,d0,0,0,addq.l,#1
	case	12,3,d0,0,0,neg.l,
	case	13,3,d0,0,0,swap,
	case	14,0,a0,0,0,addq.l,#2
	case	15,1,a0,0,0,subq.l,#1
	case	16,0,a0,1,0,addq.l,#4
	case	17,2,a0,1,0,addq.l,#4

	move.w	#$600D,(DONEREG).l
	bra.s	*

fail_all:
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

unexp:
	failt	98

	cnop	0,4
tbl:
v	set	$01234567
	rept	CNT+2
	dc.l	v
v	set	(v*5+$3C3C)&$FFFFFFFF
	endr
