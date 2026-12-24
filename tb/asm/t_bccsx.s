; The 68080's extended short branches (AMMX): an odd displacement byte other
; than $FF reaches +$80..+$FE and -$100..-$84 (PRM bcc-s-plus, bra-s-plus,
; bsr-s-plus).  Without AMMX ($F2E8 bit 3) it is the 68040's address error,
; taken or not.  $FF stays Bcc.L either way.  Every gap is filled with ILLEGAL.
FAILREG	equ	$F100
DONEREG	equ	$F102
STK	equ	$B800

; \1 condition (0 = BRA, 1 = BSR), \2 the distance from the branch's PC + 2
fwd	macro
b\@:	dc.w	$6000+(\1<<8)+((\2)&$7E)+1
	dcb.w	(\2)/2,$4AFC
	endm
back	macro
	bra.w	b\@
t\@:	bra.w	d\@
	dcb.b	-(\2)-6,$4A
b\@:	dc.w	$6000+(\1<<8)+((\2)&$7E)+$81
	dc.w	$4AFC
d\@:
	endm
tst_	macro
	move.w	#\1,d7
	endm

	org	0
	dc.l	STK,start,unexp,adrerr
	rept	252
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	tst_	1			; $FF: the 32-bit form
	dc.w	$60FF,0,6
	dc.w	$4AFC
	move.l	($F2E8).l,d0
	btst	#3,d0
	beq	none

	tst_	2			; BRA, the four ends and between
	fwd	0,$80
	fwd	0,$FE
	fwd	0,$A6
	tst_	3
	back	0,-$84
	back	0,-$100
	back	0,-$C2
	tst_	4			; taken, the flags stay
	move.w	#$1F,ccr
	fwd	7,$80			; beq
	move.w	ccr,d0
	cmp.w	#$1F,d0
	bne	fail
	move.w	#$04,ccr
	back	7,-$100
	move.w	ccr,d0
	cmp.w	#$04,d0
	bne	fail
	tst_	5			; not taken: one word long
	moveq	#0,d0
	move.w	#$04,ccr
	dc.w	$6601			; bne.s+ +$80
	addq.l	#1,d0
	move.w	#$04,ccr
	dc.w	$6681			; bne.s+ -$100
	addq.l	#2,d0
	cmp.l	#3,d0
	bne	fail
	tst_	6			; BSR: the return address is the next word
	move.l	#STK,sp
bs1:	dc.w	$6101
	bra.w	fail
	dcb.w	$7C/2,$4AFC
	cmp.l	#bs1+2,(sp)+
	bne	fail
	cmp.l	#STK,sp
	bne	fail
	back	1,-$84
	cmp.l	#STK-4,sp
	bne	fail
	addq.l	#4,sp
	tst_	7			; a call and its return, 40 times
	moveq	#40,d1
	moveq	#0,d2
cl:	dc.w	$611F			; bsr.s+ sub ($80 + $1E)
clr_:	subq.l	#1,d1
	bne.s	cl
	bra.w	cld
	dcb.b	cl+2+$9E-*,$4A
sub:	addq.l	#3,d2
	rts
cld:	cmp.l	#120,d2
	bne	fail
	tst_	8			; a loop closed by BNE.S+, predicted
	moveq	#50,d1
	moveq	#0,d2
lp:	addq.l	#1,d2
	dcb.w	($C0-6)/2,$4E71
	subq.l	#1,d1
lpb:	dc.w	$6600+((lp-lpb-2)&$7E)+$81
	cmp.l	#50,d2
	bne	fail
	tst_	9			; a forward one, taken every other time
	moveq	#40,d1
	moveq	#0,d2
	moveq	#0,d3
al:	btst	#0,d1
al2:	dc.w	$6700+$01		; beq.s+ $80
	addq.l	#1,d3
	bra.w	aln
	dcb.b	al2+2+$80-*,$4A
	addq.l	#1,d2
aln:	subq.l	#1,d1
	bne.w	al
	cmp.l	#20,d2
	bne	fail
	cmp.l	#20,d3
	bne	fail
	bra	pass

; no AMMX: an address error, taken or not
none:	tst_	20
	lea	n1(pc),a0
	clr.l	cnt
	dc.w	$6001
	bra	fail
n1:	cmp.l	#1,cnt
	bne	fail
	tst_	21
	lea	n2(pc),a0
	move.w	#$04,ccr
	dc.w	$6681
	bra	fail
n2:	cmp.l	#2,cnt
	bne	fail
	bra	pass
adrerr:	move.l	d0,-(sp)
	move.w	10(sp),d0
	cmp.w	#$200C,d0
	bne	unexp
	move.l	(sp)+,d0
	addq.l	#1,cnt
	move.l	a0,2(sp)
	rte
	cnop	0,4
cnt:	dc.l	0

pass:	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	#$600D,(DONEREG).l
	stop	#$2700
unexp:	add.w	#900,d7
fail:	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700
