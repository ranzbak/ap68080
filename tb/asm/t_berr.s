; AP68080: access errors by bus errors: the frame of every kind, the order
; assembled with vasmm68k_mot -Fbin -m68040
;
; MC68040UM 8.4.6.  Loads and instruction fetches are precise: the PC is the
; instruction's.  A store has left its instruction: the exception comes at a
; later instruction boundary, behind a NOP at the latest, and the handler does
; the write (WB1).  t_berr_sweep.s has the restart of every instruction.
;
; $F2E0 = address: every access to that long word ends in a bus error.

FAILREG	equ	$F100
DONEREG	equ	$F102
BERRA	equ	$F2E0
IPLREG	equ	$F110
IPLDLY	equ	$F148
A	equ	$C000
ONEW	equ	$F17C		; the next write to ONE ends in a bus error
ONE	equ	$8000
CB	equ	$01000000	; the same memory, copyback
FR	equ	$C400		; the frames, 64 bytes each

SR	equ	0		; offsets in a frame
PC_	equ	2
FMT	equ	6
SSW	equ	12
WB3S	equ	14
WB2S	equ	16
WB1S	equ	18
FA	equ	20
WB1A	equ	40
WB1D	equ	44

	org	0
	dc.l	$3400,start,h_berr
	rept	6
	dc.l	unexp
	endr
	dc.l	h_trace
	rept	16
	dc.l	unexp
	endr
	dc.l	h_irq			; 26
	rept	6
	dc.l	unexp
	endr
	dc.l	h_trap			; 33 TRAP #1
	rept	222
	dc.l	unexp
	endr

chkl	macro				; is, should be
	cmp.l	#\2,\1
	bne	fail
	endm
chkw	macro
	cmp.w	#\2,\1
	bne	fail
	endm
next	macro
	addq.w	#1,d7
	bsr	prep
	endm

	org	$400
start:	move.l	#$0000A040,d0		; supervisor data at 0: noncachable
	movec	d0,dtt1
	move.l	#$0100C020,d0		; CB: copyback
	movec	d0,dtt0
	move.l	#$80008000,d0
	cinva	bc
	movec	d0,cacr
	moveq	#0,d7

; ------------------------------------------------------- loads: 1 to 12
; \1 operand size, \2 address, \3 SSW, \4 the result
ldt	macro
	next
	move.l	#A,(BERRA).l
.i\@:	move.\1	(\2).l,d0
	chkl	d0,\4
	chkl	(FR+PC_).l,.i\@
	chkw	(FR+SSW).l,\3
	chkl	(FR+FA).l,\2
	bsr	one
	endm
	ldt	l,A,$0105,$11223344
	ldt	w,A+2,$0145,$FFFF3344
	ldt	b,A+3,$0125,$FFFFFF44
	ldt	l,A-2,$0105,$BBCC1122	; the second half has the error
	ldt	l,A+1,$0105,$22334455
	next				; 6: read, modify, write
	move.l	#A,(BERRA).l
r6:	addq.w	#1,(A).l
	chkl	(A).l,$11233344
	chkl	(FR+PC_).l,r6
	chkw	(FR+SSW).l,$0145
	bsr	one
	next				; 7: locked
	move.l	#A,(BERRA).l
r7:	tas	(A+1).l
	chkl	(A).l,$11A23344
	chkl	(FR+PC_).l,r7
	chkw	(FR+SSW).l,$0325
	chkl	(FR+FA).l,A+1
	bsr	one
	next				; 8
	move.l	#A,(BERRA).l
	move.l	#$11223344,d0
	move.l	#$01020304,d1
r8:	cas.l	d0,d1,(A).l
	bne	fail
	chkl	(A).l,$01020304
	chkl	(FR+PC_).l,r8
	chkw	(FR+SSW).l,$0305
	bsr	one
	next				; 9: another address space
	moveq	#1,d0
	movec	d0,sfc
	move.l	#A,(BERRA).l
	lea	(A+2).l,a0
r9:	moves.w	(a0)+,d1
	chkw	d1,$3344
	chkl	a0,A+4
	chkl	(FR+PC_).l,r9
	chkw	(FR+SSW).l,$0141
	bsr	one
	next				; 10: MOVE16: the line's address
	move.l	#A+8,(BERRA).l
	lea	(A).l,a0
	lea	(A+32).l,a1
r10:	move16	(a0)+,(a1)+
	chkl	(A+44).l,$DDEEFF00
	chkl	a0,A+16
	chkl	a1,A+48
	chkl	(FR+PC_).l,r10
	chkw	(FR+SSW).l,$016D
	chkl	(FR+FA).l,A
	bsr	one
	next				; 11: a line fill: only the long word that is needed counts
	move.l	#CB+A+8,(BERRA).l
	move.l	(CB+A+4).l,d0
	chkl	d0,$55667788
	chkl	(nberr).l,0
r11:	move.l	(CB+A+8).l,d0
	chkl	d0,$99AABBCC
	chkl	(FR+PC_).l,r11
	chkw	(FR+SSW).l,$0105
	chkl	(FR+FA).l,CB+A+8
	bsr	one
	next				; 12: RTE reads its frame
	move.l	#r12b,-(sp)		; (format 0 at A)
	move.l	(sp)+,(A+2).l
	move.w	#$2700,(A).l
	clr.w	(A+6).l
	move.l	sp,a2
	lea	(A).l,sp
	move.l	#A+4,(BERRA).l
r12:	rte
	bra	fail
r12b:	chkl	sp,A+8
	move.l	a2,sp
	chkl	(FR+PC_).l,r12
	bsr	one

; ------------------------------------------------ stores: 13 to 19
; \1 size, \2 address, \3 SSW, \4 mask of the data on the bus, \5 what is in memory
stt	macro
	next
	move.l	#A,(BERRA).l
	move.l	#$DEADBEEF,d0
.i\@:	move.\1	d0,(\2).l
	nop
.n\@:	move.l	(FR+PC_).l,d1
	sub.l	#.i\@+6,d1		; the NOP, or what follows it
	cmp.l	#2,d1
	bhi	fail
	chkw	(FR+SSW).l,\3
	chkw	(FR+WB1S).l,$80+\3
	chkw	(FR+WB2S).l,0
	chkw	(FR+WB3S).l,0
	chkl	(FR+FA).l,\2
	chkl	(FR+WB1A).l,\2
	move.l	(FR+WB1D).l,d1
	and.l	#\4,d1
	chkl	d1,\5&\4
	chkl	(A).l,\5
	bsr	one
	endm
	stt	l,A,$0005,$FFFFFFFF,$DEADBEEF
	stt	w,A,$0045,$FFFF0000,$BEEF3344
	stt	w,A+2,$0045,$0000FFFF,$1122BEEF
	stt	b,A,$0025,$FF000000,$EF223344
	stt	b,A+1,$0025,$00FF0000,$11EF3344
	stt	b,A+2,$0025,$0000FF00,$1122EF44
	stt	b,A+3,$0025,$000000FF,$112233EF
	next				; 20: two errors before a boundary: a frame each, the older is completed first
	move.l	#A,(BERRA).l
	move.l	#$DEADBEEF,d0
	lea	(A).l,a0
	movep.w	d0,0(a0)
	nop
	chkl	(A).l,$BE22EF44
	chkl	(nberr).l,2
	chkl	(FR+FA).l,A
	chkl	(FR+PC_).l,h_berr	; ... for the newer was taken first
	chkl	(FR+64+FA).l,A+2
	next				; 21: the written long word is read back behind it: never the old value
	clr.l	(ONE).l
	nop
	move.w	#1,(ONEW).l
	move.l	#$DEADBEEF,(ONE).l
	move.l	(ONE).l,d1
	chkl	d1,$DEADBEEF
	bsr	one
	next				; 22: ... and an exception behind it
	move.l	#A,(BERRA).l
	move.l	#$DEADBEEF,(A).l
	trap	#1
	nop
	chkl	(A).l,$DEADBEEF
	chkl	(ntrap).l,1
	bsr	one
	next				; 23: ... a STOP: both the error and the interrupt end it
	move.w	#200,(IPLDLY).l
	move.l	#A,(BERRA).l
	move.l	#$DEADBEEF,(A).l
	stop	#$2000
	move.w	#$2700,sr
	chkl	(A).l,$DEADBEEF
	chkl	(nirq).l,1
	bsr	one
	next				; 24: ... traced instructions: each once
	move.l	#A,(BERRA).l
	move.w	#$A700,sr
	move.l	#$DEADBEEF,(A).l
	move.l	(A).l,d1
	move.w	#$2700,sr
	chkl	d1,$DEADBEEF
	chkl	(ntrace).l,3
	bsr	one

; ------------------------------------------------------------ 25: a push
	next
	lea	(CB+A).l,a0
	move.l	#$CAFE0001,4(a0)
	move.l	#$CAFE0002,12(a0)
	move.l	#CB+A+4,(BERRA).l
	cpushl	dc,(a0)
	nop
	chkw	(FR+SSW).l,$0060
	chkw	(FR+WB1S).l,0
	chkl	(FR+FA).l,CB+A
	chkl	(FR+44).l,$11223344	; PD0
	chkl	(FR+48).l,$CAFE0001
	chkl	(FR+52).l,$99AABBCC
	chkl	(FR+56).l,$CAFE0002
	chkl	(A+4).l,$CAFE0001
	chkl	(A+12).l,$CAFE0002
	bsr	one

; ------------------------------------------------- 26, 27: fetches
	next
	move.l	#r26,(BERRA).l
	cinva	ic
	bra	r26
	cnop	0,64
r26:	addq.l	#1,d3
	moveq	#1,d2
	chkl	(FR+PC_).l,r26
	chkw	(FR+SSW).l,$0106
	chkw	(FR+WB1S).l,0
	chkl	(FR+FA).l,r26
	bsr	one
	next				; 27: behind a taken branch: none
	move.l	#r27,(BERRA).l
	cinva	ic
	bra	r27b
	cnop	0,64
r27:	illegal
	illegal
	cnop	0,64
r27b:	nop
	chkl	(nberr).l,0

	next				; 28: ... while the instructions in front of it are still under way (IE off: they come just before it)
	move.l	#$80000000,d0
	movec	d0,cacr
	move.l	#$11223344,d0
	move.l	#$01020304,d1
	move.l	#r28b,(BERRA).l
	cinva	ic
	lea	(r28).l,a0
	jmp	(a0)
	cnop	0,64
	dcb.w	22,$4E71
r28:	cas.l	d0,d1,(A).l		; 20 bytes; the first instruction needs the next 16 too
	cas.w	d1,d0,(A+4).l
	addq.l	#1,d2
	moveq	#5,d3
r28b:	chkw	d3,5
	chkw	d1,$5566
	chkl	(A).l,$01020304
	chkl	(FR+PC_).l,r28b
	bsr	one
	move.l	#$80008000,d0
	movec	d0,cacr

; ----------------- 29, 30: errors in another exception's processing
	next				; stores: the frame's first long word is written by the handler
	move.l	sp,a2
	lea	(A+8).l,sp
	move.l	#A,(BERRA).l
	trap	#1
r29:	move.l	a2,sp
	chkl	(ntrap).l,1
	chkl	(nberr).l,2		; SR, and the first half of the PC
	next				; the vector: the PC is the first exception's
	move.l	#33*4,(BERRA).l
	trap	#1
r30:	chkl	(ntrap).l,0
	chkl	(FR+PC_).l,r30
	chkw	(FR+SSW).l,$0105
	chkl	(FR+FA).l,33*4
	bsr	one

	move.w	#$600D,(DONEREG).l
	stop	#$2700

one:	cmp.l	#1,(nberr).l
	bne.s	fail1
	chkw	(FR+FMT).l,$7008
	rts
fail1:	addq.l	#4,sp
fail:	move.l	d7,($F104).l
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700
unexp:	move.w	#999,d7
	bra.s	fail

; the memory at A, no error, no counts
prep:	clr.l	(BERRA).l
	cpusha	dc
	lea	(A-4).l,a0
	move.l	#$99AABBCC,(a0)+
	move.l	#$11223344,(a0)+
	move.l	#$55667788,(a0)+
	move.l	#$99AABBCC,(a0)+
	move.l	#$DDEEFF00,(a0)+
	clr.l	(nberr).l
	clr.l	(ntrap).l
	clr.l	(nirq).l
	clr.l	(ntrace).l
	lea	(FR).l,a0
	moveq	#31,d0
.c:	clr.l	(a0)+
	dbra	d0,.c
	moveq	#-1,d0
	nop
	rts

h_trap:	addq.l	#1,(ntrap).l
	rte
h_trace: addq.l	#1,(ntrace).l
	rte
h_irq:	addq.l	#1,(nirq).l
	move.w	#0,(IPLREG).l
	rte

; keep the frame, end the error, do the write
h_berr:	movem.l	d0-d2/a0-a1,-(sp)
	clr.l	(BERRA).l
	move.l	(nberr).l,d0
	addq.l	#1,(nberr).l
	lsl.l	#6,d0
	lea	(FR).l,a1
	add.l	d0,a1
	lea	20(sp),a0
	moveq	#14,d0
.cp:	move.l	(a0)+,(a1)+
	dbra	d0,.cp
	move.w	32(sp),d1
	btst	#8,d1
	bne.s	.ok
	move.l	40(sp),a0
	tst.b	39(sp)
	bmi.s	.wb1
	movem.l	64(sp),d0-d1		; a push
	movem.l	d0-d1,(a0)
	movem.l	72(sp),d0-d1
	movem.l	d0-d1,8(a0)
	cpushl	dc,(a0)
	bra.s	.ok
.wb1:	move.l	a0,d2
	and.w	#3,d2
	lsl.w	#3,d2
	move.l	64(sp),d0
	rol.l	d2,d0			; the first byte is on top
	and.w	#$60,d1			; SIZE: 0 long, $20 byte, $40 word
	bne.s	.wbs
	move.l	d0,(a0)
	bra.s	.ok
.wbs:	swap	d0
	cmp.w	#$40,d1
	bne.s	.wbb
	move.w	d0,(a0)
	bra.s	.ok
.wbb:	lsr.w	#8,d0
	move.b	d0,(a0)
.ok:	movem.l	(sp)+,d0-d2/a0-a1
	rte

	cnop	0,4
nberr:	dc.l	0
ntrap:	dc.l	0
nirq:	dc.l	0
ntrace:	dc.l	0
