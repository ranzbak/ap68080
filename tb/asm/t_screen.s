; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080 (S04): the data cache and a screen unit whose pictures lie in cached memory (EXT_SCREEN; without it there is nothing to test; with EXT_MAP only the lists of modes).  tb/unit/tb_extw.sv +screen has the random programs.
; $02xxxxxx (DTT0) is copyback, $00xxxxxx (DTT1) noncachable: what memory holds.  $F2FC bit 4: a mode is on; bit 5: the unit's registers name a picture (hold).  +define+EXT_IDLE=12, the bench's default.
; The number that is reported at a failure: 256 * the case in its list + one of these
;   1  a store that names nothing (none[], and none1[] with a mode on) pushes nothing, and leaves stores copyback		2  ... and has been done, once
;   3  one that names a picture (pic[], pic1[] with a mode on) pushes all dirty lines	4  ... has been done, once		5  stores are write-through then
;   6  4096 clocks later they are copyback again						7  while the unit holds, never
;   8  with write-through on, a store that names a picture pushes nothing			9  a lapse with the mode on: the address pushes again
;  10  an interrupt during the push: 1		18  ... and memory is right					11  ... its latency
; 14  a name right before the 4096 clocks are over, at every clock: the unit's hold comes in time
;  12  ... taken in front of the store, which has not been done				13  interrupts around a store that names nothing
; 15  ... and the handler names a picture: that the store in front of it was asked must not let this one pass
; 16  a player over a driver's screen (RiVA): the address first, then the screen opens, then $0006: pushed	17  ... the same mode and a new address for every picture: no push while the unit holds
FAILREG	equ	$F100
DONEREG	equ	$F102
IPLREG	equ	$F110
IRQIN	equ	$F148
CLOCK	equ	$F2AC
RAISED	equ	$F2B8
WLO	equ	$F2D0
WHI	equ	$F2D4
WWR	equ	$F2DC
OPTS	equ	$F2E8
POKEC	equ	$F2FC
MODE	equ	$00DFF1F4
ADR	equ	$00DFF1EC
SMODE	equ	$F1F4			; the same words in this bench
SADR	equ	$F1EC
CB	equ	$02000000
M	equ	$20000
D	equ	CB+M
FEW	equ	24
LINES	equ	300
LIMIT	equ	567			; 5 us, as in t_cpushirq
nirq	equ	$3600
nown	equ	$3604
maxl	equ	$3608
src	equ	$3610
flip	equ	$3614			; the handler names a picture, and looks here

need	macro				; condition, test
	b\1.s	.ok\@
	moveq	#\2,d7
	bra	fail
.ok\@:
	endm
idle	macro				; copyback again
	move.l	(CLOCK).l,d1
	add.l	#6000,d1
.i\@:	cmp.l	(CLOCK).l,d1
	bhi.s	.i\@
	endm

	org	0
	dc.l	$3400,start
	rept	24
	dc.l	unexp
	endr
	dc.l	h_irq			; level 2
	rept	229
	dc.l	unexp
	endr

	org	$400
start:	move.l	(OPTS).l,d0
	btst	#15,d0
	beq	pass
	moveq	#0,d6
	swap	d0
	lsr.b	#3,d0
	cmp.b	#12,d0			; EXT_IDLE: every wait here is for that (run_tests.sh takes care of it)
	need	eq,50
	move.l	#$0200C020,d0
	movec	d0,dtt0
	move.l	#$0000C040,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	cinva	bc
	clr.l	(maxl).l
	clr.l	(nown).l
	clr.l	(flip).l
	move.l	#$11110000,d5
	move.l	#D,(WLO).l
	move.l	#D+LINES*64,(WHI).l
	moveq	#5,d3
	movec	d3,dfc

; what names nothing
	moveq	#0,d4			; no mode
	lea	none(pc),a3
	bsr	nothing
	lea	none0(pc),a3
	bsr	nothing
	moveq	#$10,d4			; one is on
	lea	none(pc),a3
	bsr	nothing
	lea	none1(pc),a3
	bsr	nothing
	lea	nonew(pc),a3		; 64 bits at once.  LSW=16: nobody takes them apart, so they push everything, whatever they name
	btst	#2,(OPTS+1).l
	bne.s	.w16
	bsr	nothing
	bra.s	.w
.w16:	bsr	picture
.w:
; what names a picture
	bsr	kept
	moveq	#0,d4
	lea	pic(pc),a3
	bsr	picture
	moveq	#$10,d4
	lea	pic(pc),a3
	bsr	picture
	btst	#0,(OPTS+1).l		; EXT_MAP: the lists of modes only.  What an address does is another thing there: t_map
	bne	pass
	lea	pic1(pc),a3
	bsr	picture

; the unit holds
	moveq	#0,d6
	move.w	#$10,(POKEC).l
	moveq	#FEW,d2
	bsr	fill
	move.w	#$0102,(MODE).l
	move.w	#$30,(POKEC).l
	idle
	idle
	add.l	#$01010000,d5
	bsr	fill
	nop
	bsr	memok
	need	eq,7
	move.l	#0,(WWR).l
	move.l	#$01020304,(ADR).l
	nop
	tst.l	(WWR).l
	need	eq,8
	move.w	#$10,(POKEC).l		; ... no longer
	idle
	add.l	#$01010000,d5
	bsr	fill
	nop
	bsr	memok
	need	ne,6
	move.l	#$01020304,(ADR).l
	bsr	memok
	need	eq,9
	idle

; a player over a driver's screen: size 0 names a picture then
	moveq	#0,d6
	move.w	#0,(POKEC).l
	add.l	#$01010000,d5
	bsr	fill
	move.l	#$01020304,(ADR).l	; no mode yet: not a name
	nop
	bsr	memok
	need	ne,16
	move.w	#$10,(POKEC).l		; the screen opens
	nop
	move.w	#$0006,(MODE).l
	move.w	#$30,(POKEC).l		; (within the 4096 clocks)
	bsr	memok
	need	eq,16
	moveq	#5,d3
.pl:	idle				; longer than write-through lasts by itself
	addq.w	#1,d6
	add.l	#$01010000,d5
	bsr	fill
	nop
	bsr	memok
	need	eq,17
	move.l	#0,(WWR).l
	move.l	d5,(ADR).l
	move.w	#$0006,(MODE).l
	nop
	tst.l	(WWR).l
	need	eq,17
	dbra	d3,.pl
	move.w	#$0002,(MODE).l		; the end
	move.w	#$10,(POKEC).l
	idle


; the end of write-through and a name at the same time
	moveq	#0,d3
.s:	idle
	addq.l	#1,d5
	move.l	#$01020304,(ADR).l
	nop
	move.l	(CLOCK).l,d1
	add.l	#3980,d1
.q:	cmp.l	(CLOCK).l,d1
	bhi.s	.q
	lea	.chain(pc),a0
	add.l	d3,a0
	add.l	d3,a0
	jmp	(a0)
.chain:	rept	160
	add.l	d0,d0
	endr
	move.l	#$01020308,(ADR).l
	move.w	#$30,(POKEC).l
	nop
	move.w	#$30,(POKEC).l
	nop
	move.l	d5,(D+$8000).l
	nop
	cmp.l	(M+$8000).l,d5
	need	eq,14
	move.w	#$10,(POKEC).l
	addq.l	#1,d3
	cmp.w	#160,d3
	bne	.s
	idle

; interrupts in the push
	move.w	#LINES,d2
	lea	delays(pc),a2
nexti:	move.w	(a2)+,d3
	beq	endi
	idle
	add.l	#$01010000,d5
	bsr	fill
	clr.l	(nirq).l
	move.w	#0,(SMODE).l
	idle
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	nop
unitst:	move.w	#$0205,(MODE).l
.wi:	tst.l	(nirq).l		; (with LINE_WB the push may end before it comes)
	beq.s	.wi
	move.w	#$2700,sr
	cmp.l	#1,(nirq).l
	need	eq,10
	bsr	memok
	need	eq,18
	bra	nexti
endi:	move.l	(maxl).l,($F104).l
	cmp.l	#LIMIT,(maxl).l
	need	ls,11
	cmp.l	#5,(nown).l
	need	hs,12
; ... and at every clock around a store that is only looked at
	idle
	moveq	#8,d3
	lea	(MODE+2).l,a0
.n:	moveq	#0,d6
	clr.l	(nirq).l
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	move.w	#7,-(a0)
	addq.l	#1,d6
	move.w	d6,(a0)+
	move.w	#7,-(a0)
	addq.l	#1,d6
	move.w	d6,(a0)+
	nop
.wt:	tst.l	(nirq).l
	beq.s	.wt
	move.w	#$2700,sr
	cmp.l	#1,(nirq).l
	need	eq,13
	cmp.l	#MODE+2,a0
	need	eq,13
	cmp.w	#2,(SMODE).l
	need	eq,13
	addq.w	#1,d3
	cmp.w	#140,d3
	bne.s	.n
; ... and the handler names a picture
	moveq	#8,d3
	move.l	#M,(flip).l
	lea	(MODE).l,a1
.m:	idle
	add.l	#$01010000,d5
	moveq	#FEW,d2
	bsr	fill
	clr.l	(nirq).l
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	move.w	d2,(a1)
	rept	3			; ... in a pair whose first half ends while the store is asked (about 100 clocks later)
	addq.l	#1,d6
	move.w	d2,(a1)
	endr
	nop
.wm:	tst.l	(nirq).l
	beq.s	.wm
	move.w	#$2700,sr
	addq.w	#1,d3
	cmp.w	#140,d3
	bne	.m
	moveq	#0,d6
	clr.l	(flip).l
pass:	move.w	#$600D,(DONEREG).l
	bra.s	*
delays:	dc.w	200,777,1499,3001,5003,9973,20011,30103,41,0

fail:	lsl.w	#8,d6
	or.w	d6,d7
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	moveq	#99,d7
	bra.s	fail

; EXT_MAP: a new mode over an address in the card or 0 costs nothing, so there is one of the board that the map knows
kept:	btst	#0,(OPTS+1).l
	beq.s	.x
	move.l	#$10020000,(ADR).l
	idle
.x:	rts

; a3: a list of routines that store; each may use d0, d1, a0, a1 and returns in d0 what the long word at a1 must hold then (a1 = 0: no matter)
nothing:
	moveq	#0,d6
.l:	move.l	(a3)+,d0
	beq	.x
	addq.l	#1,d6
	move.l	d0,a4
	move.w	d4,(POKEC).l
	add.l	#$01010000,d5
	moveq	#FEW,d2
	bsr	fill
	nop
	bsr	clean
	jsr	(a4)
	nop
	bsr	done
	need	eq,2
	tst.l	(WWR).l
	need	eq,1
	bsr	fill			; the same values: still copyback, so nothing goes out
	nop
	tst.l	(WWR).l
	need	eq,1
	cpusha	dc			; (or the next fill finds memory right)
	bra.s	.l
.x:	rts
picture:
	moveq	#0,d6
.l:	move.l	(a3)+,d0
	beq	.x
	addq.l	#1,d6
	move.l	d0,a4
	move.w	d4,(POKEC).l
	add.l	#$01010000,d5
	moveq	#FEW,d2
	bsr	fill
	nop
	bsr	memok
	need	ne,6			; stores were copyback
	bsr	clean
	jsr	(a4)
	move.l	d5,(D+$8000).l		; (before the 4096 clocks are over)
	nop
	cmp.l	(M+$8000).l,d5
	need	eq,5
	bsr	memok
	need	eq,3
	bsr	done
	need	eq,4
	idle
	bra	.l
.x:	rts
clean:	move.l	#$5A5A5A5A,(SMODE-4).l
	move.l	#$5A5A5A5A,(SMODE).l	; ($F1xx is no name)
	move.l	#$5A5A5A5A,(SADR).l
	move.l	#$5A5A5A5A,(SADR-4).l
	clr.l	(WWR).l
	sub.l	a1,a1
	nop
	rts
done:	cmp.w	#0,a1
	beq.s	.x
	cmp.l	(a1),d0
.x:	rts
fill:	lea	(D).l,a0
	move.l	d5,d0
	move.w	d2,d1
	lsl.w	#4,d1
	subq.w	#1,d1
.f:	move.l	d0,(a0)+
	addq.l	#1,d0
	dbra	d1,.f
	rts
memok:	movem.l	d0/a0,-(sp)		; eq: memory has what fill stored
	lea	(M).l,a0
	move.l	d5,d0
	move.w	d2,d1
	lsl.w	#4,d1
	subq.w	#1,d1
.f:	cmp.l	(a0)+,d0
	bne.s	.x
	addq.l	#1,d0
	dbra	d1,.f
	cmp.l	d0,d0
.x:	movem.l	(sp)+,d0/a0
	rts

	cnop	0,4
none0:	dc.l	n4,0
none:	dc.l	n1,n2,n3,n5,n6,n7,n8,n9,n10,n11,n12,n13,n14,n15,n16,n17,n18,n19,n20,n21,n22,n23,0
none1:	dc.l	o1,o2,o3,o4,o5,o6,o7,o8,o9,0
nonew:	dc.l	n24,n25,o10,0
pic:	dc.l	p1,p2,p3,p4,p5,p6,p7,p8,p9,p10,p11,p12,p13,p14,p15,p16,p17,p18,p19,p20,p21,p22,p23,p24,p25,0
pic1:	dc.l	n4,q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12,0

exp	macro				; the long word there, its place
	move.l	#\1,d0
	move.l	#\2,a1
	rts
	endm
; 64 bits (AMMX STORE; without it two long words)
wide	macro				; the address, the long words
	lea	.w\@(pc),a5
	lea	(\1).l,a6
	btst	#3,(OPTS+3).l
	bne.s	.x\@
	move.l	(a5)+,(a6)+
	move.l	(a5),(a6)
	bra.s	.e\@
	cnop	0,8
.w\@:	dc.l	\2,\3
.x\@:	movem.l	d2/d3,-(sp)
	dc.w	$FE15,$0201		; LOAD (A5),D2
	dc.w	$FE16,$2004		; STORE D2,(A6)
	movem.l	(sp)+,d2/d3
.e\@:
	endm
n24:	wide	MODE-4,0,0
	exp	0,SMODE
n25:	wide	MODE-4,$01020102,$00000102
	exp	$00000102,SMODE
p24:	wide	MODE-4,0,$04020000
	exp	$04020000,SMODE
p25:	wide	MODE,$04030000,0
	exp	$04030000,SMODE
o10:	wide	ADR-4,$01020102,0
	exp	0,SADR
q11:	wide	ADR-4,0,$48000000
	exp	$48000000,SADR
q12:	wide	ADR,$04020000,0
	exp	$04020000,SADR
; no mode of the list
n1:	clr.w	(MODE).l
	exp	$00005A5A,SMODE
n2:	clr.l	(MODE).l
	exp	0,SMODE
n3:	move.w	#$FFFF,(MODE).l
	exp	$FFFF5A5A,SMODE
n4:	move.w	#$0002,(MODE).l		; no size
	exp	$00025A5A,SMODE
n5:	move.w	#$1602,(MODE).l		; size 22
	exp	$16025A5A,SMODE
n6:	move.w	#$2102,(MODE).l
	exp	$21025A5A,SMODE
n7:	move.w	#$0100,(MODE).l		; formats
	exp	$01005A5A,SMODE
n8:	move.w	#$0107,(MODE).l
	exp	$01075A5A,SMODE
n9:	move.w	#$010C,(MODE).l
	exp	$010C5A5A,SMODE
n10:	move.w	#$010F,(MODE).l
	exp	$010F5A5A,SMODE
n11:	move.w	#$0112,(MODE).l
	exp	$01125A5A,SMODE
n12:	move.l	#$00000102,(MODE).l	; the word behind it is no mode
	exp	$00000102,SMODE
n13:	move.l	#$01020000,(MODE-2).l	; nor the one in front
	exp	$00005A5A,SMODE
n14:	move.l	#$01020000,d0		; the upper half of a register is not stored
	move.w	d0,(MODE).l
	exp	$00005A5A,SMODE
n15:	move.l	#$01020200,d0
	move.b	d0,(MODE).l
	exp	$005A5A5A,SMODE
n16:	move.l	#$01010100,d0
	move.b	d0,(MODE+1).l
	exp	$5A005A5A,SMODE
n17:	move.w	#$0102,(MODE+2).l
	exp	$5A5A0102,SMODE
n18:	lea	(MODE).l,a0		; the address register moves once
	moveq	#0,d0
	move.w	d0,(a0)+
	cmp.l	#MODE+2,a0
	beq.s	.a
	addq.l	#4,sp
	moveq	#2,d7
	bra	fail
.a:	clr.w	-(a0)
	cmp.l	#MODE,a0
	beq.s	.b
	addq.l	#4,sp
	moveq	#2,d7
	bra	fail
.b:	exp	$00005A5A,SMODE
n19:	movem.l	d0-d7/a2,-(sp)
	movem.l	.z(pc),d0-d7/a2
	movem.l	d0-d7/a2,($00DFF1D8).l	; $1D8 to $1FB, all 0
	movem.l	(sp)+,d0-d7/a2
	exp	0,SMODE
.z:	dcb.l	9,0
n20:	clr.l	(src).l
	move.w	(src).l,(MODE).l
	exp	$00005A5A,SMODE
n21:	moveq	#1,d0			; the value comes from the instruction right in front; the flags stay
	sub.w	#1,d0
	move.w	d0,(MODE).l
	beq.s	.a
	addq.l	#4,sp
	moveq	#2,d7
	bra	fail
.a:	exp	$00005A5A,SMODE
n22:	moveq	#0,d0
	bfins	d0,(MODE).l{8:8}
	exp	$5A005A5A,SMODE
n23:	fmove.w	#$0107,fp0
	fmove.w	fp0,(MODE).l
	exp	$01075A5A,SMODE
; no address, with a mode on
o1:	clr.l	(ADR).l
	exp	0,SADR
o2:	clr.w	(ADR).l
	exp	$00005A5A,SADR
o3:	clr.w	(ADR+2).l
	exp	$5A5A0000,SADR
o4:	move.l	#$12340000,d0
	move.w	d0,(ADR+2).l
	exp	$5A5A0000,SADR
o5:	move.l	#$01000000,(ADR-4).l
	exp	$5A5A5A5A,SADR
o6:	move.l	#$01010000,(ADR-2).l
	exp	$00005A5A,SADR
o7:	move.l	#$00000102,(ADR+2).l	; $1EE and $1F0
	exp	$5A5A0000,SADR
o8:	move.w	#$0102,(ADR+4).l
	exp	$5A5A5A5A,SADR
o9:	move.l	#$01020300,d0
	move.b	d0,(ADR+1).l
	exp	$5A005A5A,SADR
; modes
p1:	move.w	#$0102,(MODE).l
	exp	$01025A5A,SMODE
p2:	move.l	#$02010000,(MODE).l
	exp	$02010000,SMODE
p3:	move.l	#$00001506,(MODE-2).l	; the largest size
	exp	$15065A5A,SMODE
p4:	move.b	#5,(MODE).l		; half a mode: the other may be there
	exp	$055A5A5A,SMODE
p5:	move.b	#$0E,(MODE+1).l
	exp	$5A0E5A5A,SMODE
p6:	move.l	#$0B0B0000,d0
	moveq	#0,d1
	movem.l	d0/d1,(MODE).l
	exp	$0B0B0000,SMODE
p7:	lea	.d(pc),a0
	move16	(a0)+,($00DFF1F0).l
	exp	$08080001,SMODE
	cnop	0,16
.d:	dc.l	0,$08080001,0,0
p8:	move.l	#$01020000,d0
	fmove.l	d0,fp0
	fmove.l	fp0,(MODE).l		; a unit makes the value
	exp	$01020000,SMODE
p9:	move.l	#$01050000,(src).l
	move.w	(src).l,(MODE).l
	exp	$01055A5A,SMODE
p10:	moveq	#0,d0
	add.w	#$0304,d0
	move.w	d0,(MODE).l
	exp	$03045A5A,SMODE
p11:	lea	(MODE+2).l,a0
	move.w	#$0B03,-(a0)
	cmp.l	#MODE,a0
	beq.s	.a
	addq.l	#4,sp
	moveq	#4,d7
	bra	fail
.a:	exp	$0B035A5A,SMODE
p12:	move.w	#$0C09,d0
	moves.w	d0,(MODE).l
	exp	$0C095A5A,SMODE
p13:	clr.w	(MODE).l		; first nothing, then a mode, right behind each other
	move.w	#$0D0A,(MODE).l
	exp	$0D0A5A5A,SMODE
p14:	move.w	#$0D0B,(MODE).l		; (never the mode in front of it: with EXT_MAP that is free)
	clr.w	(MODE).l
	exp	$00005A5A,SMODE
p15:	clr.w	(MODE).l
	move.w	#$1108,(MODE).l
	clr.w	(MODE).l
	move.w	#$1108,(MODE).l
	exp	$11085A5A,SMODE
p16:	clr.w	(MODE).l
	or.w	#$1002,(MODE).l		; read, change, write
	exp	$10025A5A,SMODE
p17:	move.l	#$12345678,(D+LINES*64).l ; the store buffer is full
	move.l	#$12345678,(src).l
	move.l	#$12345678,(src).l
	move.l	#$12345678,(src).l
	move.l	#$12345678,(src).l
	move.l	#$12345678,(src).l
	move.w	#$0601,(MODE).l
	exp	$06015A5A,SMODE
p18:	move.w	#$0102,d0
	tst.w	d0
	beq.s	p18
	move.w	d0,(MODE).l
	exp	$01025A5A,SMODE
p19:	move.l	#$5A,d0			; an odd address: $1F3 to $1F6
	move.l	#$5A030201,(MODE-1).l
	exp	$0302015A,SMODE
p20:	moveq	#5,d0
	bfins	d0,(MODE).l{8:8}
	exp	$5A055A5A,SMODE
p21:	move.w	#$1234,(MODE).l
	move.w	#$1234,d0
	move.w	#$0102,d1
	cas.w	d0,d1,(MODE).l		; a unit makes the value
	exp	$01025A5A,SMODE
p22:	move.w	sr,(MODE).l		; ... and it is no mode: a name for all that (nothing clears registers like that)
	sub.l	a1,a1
	rts
p23:	move.w	#$0102,d0
	lea	(MODE).l,a0
	add.w	d0,(a0)			; $5A5A + $0102: no mode
	move.w	d0,(a0)
	exp	$01025A5A,SMODE
; addresses, with a mode on
q1:	move.l	#$01020304,(ADR).l
	exp	$01020304,SADR
q2:	move.w	#$0100,(ADR).l
	exp	$01005A5A,SADR
q3:	move.w	#$0080,(ADR+2).l
	exp	$5A5A0080,SADR
q4:	move.b	#1,(ADR+1).l
	exp	$5A015A5A,SADR
q5:	move.b	#8,(ADR+3).l
	exp	$5A5A5A08,SADR
q6:	move.l	#$00000040,(ADR-2).l
	exp	$00405A5A,SADR
q7:	move.l	#$08000000,(ADR+2).l
	exp	$5A5A0800,SADR
q8:	movem.l	d0-d3,-(sp)
	movem.l	.d(pc),d0-d3
	movem.l	d0-d3,($00DFF1E4).l
	movem.l	(sp)+,d0-d3
	exp	$00800000,SADR
.d:	dc.l	0,0,$00800000,0
q9:	clr.w	(ADR).l			; the low half after a zero, at once
	move.w	#2,(ADR+2).l
	exp	$00000002,SADR
q10:	clr.w	(MODE).l
	move.l	#$01020304,(ADR).l
	exp	$01020304,SADR

	cnop	0,64
h_irq:	move.l	(CLOCK).l,d7
	move.w	#0,(IPLREG).l
	sub.l	(RAISED).l,d7
	addq.l	#1,(nirq).l
	tst.l	(flip).l
	beq.s	.f
	move.w	#$0102,(MODE).l
	nop
	cmp.l	([flip]),d5
	beq.s	.e
	moveq	#15,d7
	bra	fail
.f:	cmp.l	#unitst,2(sp)
	bne.s	.e
	addq.l	#1,(nown).l
	tst.w	(SMODE).l		; the unit has not got it
	beq.s	.l
	moveq	#12,d7
	bra	fail
.l:	cmp.l	(maxl).l,d7
	bls.s	.e
	move.l	d7,(maxl).l
.e:	rte
