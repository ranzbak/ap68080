; 256 KB of stores to the graphics card without a pause, 16 bytes at a time, then 8, in a page that takes blocks (W=0) and then a mix with long words: for the limits of who waits beside it (+fence, +scan, +eng, +engfull)
CARD	equ	$56000000
	include	"v128.i"
	org	0
	dc.l	$3400,start
	rept	254
	dc.l	bad
	endr
	org	$400
start:	move.l	#$5600C000,d0
	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	CARD,a1
	move.w	#2047,d1
	cnop	0,16
.a:	rept	8
	vstorem	24,1,inc+1
	endr
	dbf	d1,.a
	lea	CARD,a1
	move.w	#1023,d1
	cnop	0,16
.b:	rept	16
	dc.w	$FE19,$8004
	endr
	dbf	d1,.b
	lea	CARD,a1
	move.w	#1023,d1
	cnop	0,16
.c:	vstorem	24,1,inc+1
	move.l	d1,(a1)+
	vstorem	24,1,inc+1
	vstorem	24,1,inc+1
	dc.w	$FE19,$8004
	move.l	d1,(a1)+
	dbf	d1,.c
	nop
	move.w	#$600D,$F102
	bra.s	*
bad:	move.w	#1,$F100
	move.w	#$BAD0,$F102
	bra.s	*
