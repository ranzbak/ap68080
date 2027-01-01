; P01: does STORE_B2B or LINE_WB make any pattern of stores and loads slower?  No (core 54bc94c, DDR3 controller and port of sim/ap080_port, clocks a step, 1024 steps):
;   dirty blocks of the line that leaves:  none  first  last  1+2   1+3   three four | 4 stores to the card, then a load that misses, hits
;   no screen      neither                 49.1  106.4 106.4 140.4 140.4 176.3 204.3 |  94.5  32.1
;                  STORE_B2B               49.0  103.8 103.8 135.8 135.7 162.5 190.3 |  88.3  24.1
;                  LINE_WB                 49.1   92.9  92.9  97.1  97.1 110.3 112.7 |  94.5  32.1
;                  both                    49.1   92.9  92.9  97.2  97.1 110.2 112.7 |  88.2  24.1
;   full screen    neither                 60.0  134.5 134.7 169.2 168.9 200.7 215.1 | 118.3  32.1
;                  both                    59.3  113.8 113.7 114.6 114.4 118.1 126.7 | 109.3  24.1
; lines that leave with 1, 2 (side by side, apart), 3, 4 dirty blocks while a load waits; loads behind stores to memory that is not cached.  Marks: odd ones are measured, 1024 each
DDR	equ	$50000000
CARD	equ	$56000000
MARK	equ	$F110
	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	bad
	endr
	org	$400
start:	move.l	#$5600C040,d0
	movec	d0,dtt0
	move.l	#$500FC020,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	moveq	#1,d7
twice:	lea	masks(pc),a4
next:	move.w	(a4)+,d6		; the dirty blocks, or -1
	bmi	stores
	lea	DDR,a0
	move.w	#1023,d1
.a:	btst	#0,d6
	beq.s	.1
	move.l	d1,(a0)
.1:	btst	#1,d6
	beq.s	.2
	move.l	d1,16(a0)
.2:	btst	#2,d6
	beq.s	.3
	move.l	d1,32(a0)
.3:	btst	#3,d6
	beq.s	.4
	move.l	d1,48(a0)
.4:	tst.l	60(a0)
	lea	64(a0),a0
	dbf	d1,.a
	lea	DDR+$20000,a0
	move.w	#1023,d1
	nop
	move.w	d0,MARK
	nop
.g:	move.l	(a0),d2
	add.l	d2,d3
	lea	64(a0),a0
	dbf	d1,.g
	nop
	move.w	d0,MARK
	nop
	bra	next
stores:	lea	CARD,a1			; four stores to the card, then a load that misses, clean lines
	lea	DDR+$40000,a0
	move.w	#1023,d1
	nop
	move.w	d0,MARK
	nop
.s:	move.l	d1,(a1)+
	move.l	d1,(a1)+
	move.l	d1,(a1)+
	move.l	d1,(a1)+
	move.l	(a0),d2
	add.l	d2,d3
	lea	64(a0),a0
	dbf	d1,.s
	nop
	move.w	d0,MARK
	nop
	lea	CARD,a1			; the same with loads that hit
	lea	DDR+$4FFC0,a0
	move.w	#1023,d1
	nop
	move.w	d0,MARK
	nop
.t:	move.l	d1,(a1)+
	move.l	d1,(a1)+
	move.l	d1,(a1)+
	move.l	d1,(a1)+
	move.l	(a0),d2
	add.l	d2,d3
	dbf	d1,.t
	nop
	move.w	d0,MARK
	nop
	dbf	d7,twice
	move.w	#$600D,$F102
	bra.s	*
masks:	dc.w	0,1,8,3,5,7,15,-1
bad:	move.w	#1,$F100
	move.w	#$BAD0,$F102
	bra.s	*
