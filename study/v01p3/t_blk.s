; 16 KB stored to the graphics card in each mode of its page and with each size of store; marks around them: clocks of 1024 times 16 bytes.  Rows: see `row`
CARD	equ	$56000000
DDR	equ	$50000000
MARK	equ	$F110
	include	"v128.i"
	org	0
	dc.l	$3400,start
	rept	254
	dc.l	bad
	endr
	org	$400
st8	macro
	dc.w	$FE19,$8004		; store e0,(a1)+
	endm
st16	macro
	vstorem	24,1,inc+1
	endm
go	macro
	lea	CARD,a1
	lea	DDR,a0
	move.w	#255,d1
	nop
	move.w	d0,MARK
	nop
	bra.s	.a\@
	cnop	0,16
.a\@:
	endm
; one mode of the card: DTT0 in d0
row	macro
	move.l	#\1,d0
	movec	d0,dtt0
	bsr.w	loops
	endm
start:	move.l	#$5000C020,d0		; the source: copyback
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	nums(pc),a6
	vloadm	ind+6,24,4
	dc.w	$FE16,$0801		; load (a6),e0
	dc.w	$FE2E,$0901,8		; load 8(a6),e1
	row	$5600C040		; serialized
	row	$5600C060		; not cached
	row	$5600C000		; write-through
	nop
	move.w	d0,MARK
	move.w	#$600D,$F102
	bra.s	*
loops:	go				; 16 bytes, 4 a turn
.l1:	rept	4
	st16
	endr
	dbf	d1,.l1
	nop
	go				; 8 bytes
.l2:	rept	8
	st8
	endr
	dbf	d1,.l2
	nop
	go				; 4 bytes
.l3:	rept	16
	move.l	d1,(a1)+
	endr
	dbf	d1,.l3
	nop
	go				; a copy of 16 bytes at a time, the source read from memory
.l4:	rept	4
	vmove16	inc+0,inc+1
	endr
	dbf	d1,.l4
	nop
	go				; 16 bytes and 8 instructions of work
	move.w	#1023,d1
.l5:	st16
	rept	8
	mulu	d2,d2
	endr
	dbf	d1,.l5
	nop
	cpusha	dc
	nop
	rts
bad:	move.w	#1,$F100
	move.w	#$BAD0,$F102
	bra.s	*
	cnop	0,16
nums:	dc.l	$00112233,$44556677,$8899AABB,$CCDDEEFF,1,2,3,4,5,6,7,8,9,10,11,12
