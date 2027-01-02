; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: accesses to devices (doc/MEMORY.md sections 1 and 3).  The bench has an Amiga's map ($F180): chip RAM at 0, fast RAM
; at $01000000, a device at $00DFF000 whose data accesses it logs ($F188, $F300) and whose instruction fetches it counts ($F184).
; Every access must be on the bus once, in program order, lower addresses first; none may come from a wrong path.
; assembled with vasmm68k_mot -Fbin -m68040 -no-opt
;   1-8   reads and writes of every size and alignment, over a line end too
;   10-19 read-modify-write, MOVEM, MOVEP, memory to memory, MOVE16, bit fields, multiply, CMPM, memory indirect, CAS
;   20    a load behind a store to the same address: both on the bus
;   21    more stores than the store buffer holds, then a load
;   30-34 wrong paths: loads and stores behind a wrong prediction, behind TRAP, DIV by zero and CHK
;   40-41 interrupts at every clock of a sequence of accesses; trace
;   50-54 instruction fetch: never on a wrong path; programs in the device's space run
;   60-61 chip RAM is never in the data cache, fast RAM is
;   62-66 CACR.DE clear: a line that is there serves and takes stores, no new one comes
;   67-69 CACR.IE cleared: nothing old runs, then or later
;   70-71 CPUSH and CINV of the data cache: memory is read again
;   72    a loop in the device's space: its 16 bytes are read again in every round

FAILREG	equ	$F100
DONEREG	equ	$F102
MAP	equ	$F180
FETCHES	equ	$F184
LOGN	equ	$F188
LOG	equ	$F300
DEV	equ	$00DFF400
FAST	equ	$01000000
PROG	equ	$00DFF600		; the same memory as $F600

begin	macro				; the log starts here
	nop
	clr.l	(LOGN).l
	nop
	endm
; log entries: the offset in the device
rb	macro
	dc.l	$80000000|((8>>((\1)&3))<<24)|($F400+(\1))
	endm
rw	macro
	dc.l	$80000000|((12>>((\1)&3))<<24)|($F400+(\1))
	endm
rl	macro
	dc.l	$8F000000|($F400+(\1))
	endm
wb	macro
	dc.l	((8>>((\1)&3))<<24)|($F400+(\1))
	endm
ww	macro
	dc.l	((12>>((\1)&3))<<24)|($F400+(\1))
	endm
wl	macro
	dc.l	$0F000000|($F400+(\1))
	endm
expect	macro				; number; then the entries, then 0
	move.w	#\1,(num).l
	bsr	check
	endm
chkl	macro				; value, what it must be, number
	cmp.l	#\2,\1
	beq.s	.ok\@
	move.w	#\3,(num).l
	bra	fail
.ok\@:
	endm

	org	0
	dc.l	$3400
	dc.l	start
	dc.l	unexp,unexp,unexp
	dc.l	h_div			; 5
	dc.l	h_chk			; 6
	dc.l	unexp,unexp
	dc.l	h_trace			; 9
	rept	16
	dc.l	unexp
	endr
	dc.l	h_irq			; 26: level 2
	rept	5
	dc.l	unexp
	endr
	dc.l	h_trap			; 32
	rept	223
	dc.l	unexp
	endr

	org	$400
start:
	move.w	#1,(MAP).l
	nop
	cinva	bc
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	(DEV).l,a0
	lea	(DEV).l,a1
	moveq	#127,d1
	move.l	#$00010203,d0
.fill:	move.l	d0,(a1)+
	add.l	#$04040404,d0
	dbra	d1,.fill

;---------------------------------------- 1-4 reads
	begin
	move.b	(a0),d1
	move.b	1(a0),d2
	move.b	2(a0),d3
	move.b	3(a0),d4
	move.w	(a0),d5
	move.w	2(a0),d6
	move.l	4(a0),d7
	tst.b	9(a0)
	tst.l	$C(a0)
	expect	1
	rb	0
	rb	1
	rb	2
	rb	3
	rw	0
	rw	2
	rl	4
	rb	9
	rl	$C
	dc.l	0
	chkl	d7,$04050607,1
	begin
	move.l	$11(a0),d1
	move.l	$22(a0),d2
	move.l	$33(a0),d3
	move.w	$45(a0),d4
	move.w	$57(a0),d5
	expect	2
	rb	$11
	rw	$12
	rb	$14
	rw	$22
	rw	$24
	rb	$33
	rw	$34
	rb	$36
	rb	$45
	rb	$46
	rb	$57
	rb	$58
	dc.l	0
	chkl	d1,$11121314,2
	chkl	d2,$22232425,2
	chkl	d3,$33343536,2
	begin				; over a line end: 64 bytes
	move.l	$3D(a0),d1
	move.l	$3E(a0),d2
	move.l	$3F(a0),d3
	move.w	$3F(a0),d4
	expect	3
	rb	$3D
	rw	$3E
	rb	$40
	rw	$3E
	rw	$40
	rb	$3F
	rw	$40
	rb	$42
	rb	$3F
	rb	$40
	dc.l	0
	chkl	d1,$3D3E3F40,3
	chkl	d2,$3E3F4041,3
	chkl	d3,$3F404142,3
;---------------------------------------- 5-8 writes
	moveq	#-1,d0
	begin
	move.b	d0,(a0)
	move.b	d0,3(a0)
	move.w	d0,6(a0)
	move.l	d0,8(a0)
	clr.b	$D(a0)
	clr.l	$10(a0)
	st	$15(a0)
	expect	5
	wb	0
	wb	3
	ww	6
	wl	8
	wb	$D
	wl	$10
	wb	$15
	dc.l	0
	begin
	move.l	d0,$21(a0)
	move.l	d0,$2A(a0)
	move.l	d0,$33(a0)
	move.w	d0,$39(a0)
	expect	6
	wb	$21
	ww	$22
	wb	$24
	ww	$2A
	ww	$2C
	wb	$33
	ww	$34
	wb	$36
	wb	$39
	wb	$3A
	dc.l	0
	begin
	move.l	d0,$7D(a0)
	move.l	d0,$7E(a0)
	move.l	d0,$7F(a0)
	move.w	d0,$7F(a0)
	expect	7
	wb	$7D
	ww	$7E
	wb	$80
	ww	$7E
	ww	$80
	wb	$7F
	ww	$80
	wb	$82
	wb	$7F
	wb	$80
	dc.l	0

;---------------------------------------- 10-19 one instruction, several accesses
	begin
	addq.l	#1,$10(a0)
	not.b	$21(a0)
	bset	#3,$22(a0)
	tas	$23(a0)
	add.w	d0,$3F(a0)		; over a line end: its reads, then its writes
	expect	10
	rl	$10
	wl	$10
	rb	$21
	wb	$21
	rb	$22
	wb	$22
	rb	$23
	wb	$23
	rb	$3F
	rb	$40
	wb	$3F
	wb	$40
	dc.l	0
	lea	$40(a0),a1
	begin
	movem.l	(a1)+,d1-d3
	movem.l	d1-d2,-(a1)
	movem.w	2(a0),d1-d2
	movep.l	1(a0),d3
	movep.w	d3,8(a0)
	expect	11
	rl	$40
	rl	$44
	rl	$48
	wl	$48
	wl	$44
	rw	2
	rw	4
	rb	1
	rb	3
	rb	5
	rb	7
	wb	8
	wb	$A
	dc.l	0
	lea	(a0),a1
	lea	$80(a0),a2
	lea	(FAST+$8000).l,a3
	move.l	(a3),d1			; in the cache
	begin
	move.l	(a1)+,(a2)+
	move.w	(a1)+,(a2)+
	move.b	(a1)+,(a2)+
	move.l	(a1)+,(a3)		; from an odd address
	move.l	(a3),(a0)
	cmpm.b	(a1)+,(a2)+
	expect	12
	rl	0
	wl	$80
	rw	4
	ww	$84
	rb	6
	wb	$86
	rb	7
	rw	8
	rb	$A
	wl	0
	rb	$B
	rb	$87
	dc.l	0
	lea	$40(a0),a1
	lea	$90(a0),a2
	begin
	move16	(a1)+,(a2)+
	expect	13
	rl	$40
	rl	$44
	rl	$48
	rl	$4C
	wl	$90
	wl	$94
	wl	$98
	wl	$9C
	dc.l	0
	moveq	#3,d1
	begin
	mulu.w	$12(a0),d1
	bftst	$20(a0){9:3}
	bfins	d1,$31(a0){4:9}
	expect	14
	rw	$12
	rb	$21
	rb	$31
	rb	$32
	wb	$31
	wb	$32
	dc.l	0
	lea	(ptr).l,a1
	move.l	#DEV+$54,(a1)
	begin
	move.w	([a1],2),d1
	move.l	#DEV+$58,$60(a0)
	move.b	([$60,a0],1),d1
	expect	15
	rw	$56
	wl	$60
	rl	$60
	rb	$59
	dc.l	0
	move.l	#$05060708,$70(a0)
	move.l	#$05060708,d1
	moveq	#7,d2
	begin
	cas.l	d1,d2,$70(a0)
	expect	16
	rl	$70
	wl	$70
	dc.l	0

;---------------------------------------- 20, 21 the store buffer
	begin
	move.l	d0,(a0)
	move.l	(a0),d1
	move.b	d0,5(a0)
	move.w	4(a0),d2
	expect	20
	wl	0
	rl	0
	wb	5
	rw	4
	dc.l	0
	begin
x	set	0
	rept	12
	move.l	d0,$20+x(a0)
x	set	x+4
	endr
	move.l	$20(a0),d1
	move.l	d0,(a0)
	move.w	(a0),d1
	expect	21
x	set	0
	rept	12
	wl	$20+x
x	set	x+4
	endr
	rl	$20
	wl	0
	rw	0
	dc.l	0

;---------------------------------------- 30-33 wrong paths.  The condition comes late, from chip RAM; its pattern has a long period
	move.w	#200,d7
	move.l	#$5A3C96E1,d6
	moveq	#0,d5			; how often the accesses are on the right path
	lea	(ptr).l,a1
	begin
.w1:	move.l	d6,(a1)
	nop
	btst	#0,3(a1)
	beq.s	.w2
	move.b	(a0),d1
	move.b	d1,1(a0)
	addq.w	#2,d5
.w2:	btst	#1,3(a1)
	bne.s	.w3
	move.l	$3E(a0),d1
	addq.w	#2,d5
.w3:	ror.l	#1,d6
	addq.l	#3,d6
	dbra	d7,.w1
	nop
	move.w	#30,(num).l
	cmp.l	(LOGN).l,d5
	bne	fail
	begin
	moveq	#3,d7			; behind an exception, four times
.tr:	trap	#0
	bra.s	.t1
	move.l	(a0),d1
	move.l	d1,(a0)
.t1:	moveq	#0,d1
	divu	d1,d2
	bra.s	.t2
	move.l	4(a0),d1
	move.l	d1,4(a0)
.t2:	moveq	#-1,d1
	chk	#4,d1
	bra.s	.t3
	move.l	8(a0),d1
	move.l	d1,8(a0)
.t3:	dbra	d7,.tr
	expect	31
	dc.l	0
	moveq	#9,d7			; behind a jump nobody has seen, and behind a return that is not the call's
	lea	(ptr).l,a1
.j0:	move.l	#.j1,(a1)
	nop
	begin
	move.l	(a1),a2
	jmp	(a2)
	move.l	(a0),d1
	move.l	d1,(a0)
	bra.s	.j2
	move.l	$10(a0),d1
.j1:	bsr.s	.sub
	move.l	$20(a0),d1
	move.l	d1,$20(a0)
.j2:	expect	32
	dc.l	0
	dbra	d7,.j0
	bra.s	.ie
.sub:	move.l	#.j2,(sp)
	rts

;---------------------------------------- 40 interrupts: one after d7 clocks, in a sequence of accesses
.ie:	move.w	#$2000,sr
	moveq	#80,d7
.i0:	lea	$40(a0),a1
	clr.w	(irqs).l
	begin
	move.w	d7,($F148).l
	move.l	(a1)+,d1
	addq.w	#1,(a1)+
	move.w	(a1)+,d2
	movem.l	(a1)+,d1-d2
	move.b	d1,(a0)
	tas	1(a0)
	move.l	$3E(a0),4(a0)
	move.l	$10(a0),d3
.i1:	tst.w	(irqs).l
	beq.s	.i1
	expect	40
	rl	$40
	rw	$44
	ww	$44
	rw	$46
	rl	$48
	rl	$4C
	wb	0
	rb	1
	wb	1
	rw	$3E
	rw	$40
	wl	4
	rl	$10
	dc.l	0
	subq.w	#1,d7
	bne	.i0
	move.w	#$2700,sr
	begin				; 41 trace
	move.w	#$A700,sr
	move.l	(a0),d1
	addq.b	#1,5(a0)
	move.l	d1,8(a0)
	move.w	#$2700,sr
	expect	41
	rl	0
	rb	5
	wb	5
	wl	8
	dc.l	0

;---------------------------------------- 50 fetch: decode follows a jump into the device's space on a wrong path
	moveq	#9,d7
	lea	(ptr).l,a1
	move.l	(FETCHES).l,d5
.f0:	move.l	#.f1,(a1)
	nop
	move.l	(a1),a2
	jmp	(a2)
	jmp	(PROG).l
.f1:	clr.w	(a1)
	nop
	tst.w	(a1)
	beq.s	.f2
	jsr	(PROG).l
	bra.w	.f1
.f2:	bsr.s	.fs
	jmp	(PROG+$40).l
.f3:	dbra	d7,.f0
	move.w	#50,(num).l
	cmp.l	(FETCHES).l,d5
	bne	fail
	bra.s	.p
.fs:	move.l	#.f3,(sp)
	rts

; 51 a program there: long instructions, over the 16-byte blocks at every offset; the pipeline is empty at each block
.p:	moveq	#0,d6
.p0:	lea	(PROG).l,a1
	add.l	d6,a1
	move.l	a1,a3
	lea	code(pc),a2
	moveq	#(codee-code)/2-1,d1
.pc:	move.w	(a2)+,(a1)+
	dbra	d1,.pc
	nop
	begin
	jsr	(a3)
	expect	51
	rl	4
	wl	8
	rl	4
	wl	8
	rl	4
	wl	8
	dc.l	0
	chkl	d2,3*$12345678+3,52
	addq.l	#2,d6
	cmp.l	#18,d6
	bne.s	.p0
; 53 the branch cache knows that jump's target in the device's space; the next time it goes elsewhere
	move.l	(FETCHES).l,d5
	lea	(ptr).l,a1
	moveq	#5,d7
	lea	(PROG+16).l,a3
	move.l	a3,(a1)
.b0:	nop
	move.l	(a1),a2
	jsr	(a2)			; the program, .bx, .bx, ...
	cmp.l	#.bx,(a1)
	beq.s	.b1
	move.l	(FETCHES).l,d5		; (the program's own)
	move.l	#.bx,(a1)
.b1:	dbra	d7,.b0
	move.w	#53,(num).l
	cmp.l	(FETCHES).l,d5
	bne	fail
	bra.s	.c0
.bx:	rts

;---------------------------------------- 60 DMA into chip RAM is seen at once; fast RAM is cached
.c0:	lea	($9000).l,a1
	move.l	#$11111111,(a1)
	move.l	(a1),d1
	move.l	#$22222222,($F2F4).l	; memory changes behind the core
	move.l	a1,($F2F0).l
	nop
	move.l	(MAP).l,d1
	move.l	(MAP).l,d1
	move.l	(a1),d1
	chkl	d1,$22222222,60
	lea	(FAST+$A000).l,a2
	move.l	(a2),d1
	move.l	#$33333333,($F2F4).l
	move.l	#$A000,($F2F0).l
	nop
	move.l	(MAP).l,d2
	move.l	(MAP).l,d2
	cmp.l	(a2),d1
	beq.s	.c1
	move.w	#61,(num).l
	bra	fail
.c1:
;---------------------------------------- 62 CACR.DE clear (d1: what the line at a2 holds, not the memory)
	move.l	#$00008000,d0
	movec	d0,cacr
	move.w	#62,(num).l
	cmp.l	(a2),d1			; the line serves
	bne	fail
	move.l	#$44444444,(a2)
	move.w	#$5555,2(a2)
	move.l	(a2),d1
	chkl	d1,$44445555,63
	lea	(FAST+$B000).l,a3	; no line comes in
	move.l	#$66666666,(a3)
	move.l	#$77777777,62(a3)	; over a line end
	nop
	move.l	(a3),d1
	add.l	62(a3),d1
	chkl	d1,$DDDDDDDD,64
	move.l	#$88888888,($F2F4).l
	move.l	#$B000,($F2F0).l
	nop
	move.l	(MAP).l,d2
	move.l	(MAP).l,d2
	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	(a3),d1
	chkl	d1,$88888888,65
	move.l	(a2),d1			; the store above went into the line
	chkl	d1,$44445555,66
;---------------------------------------- 67 CACR.IE cleared
	lea	(.smc,pc),a3
	moveq	#3,d2
.c2:	jsr	(a3)
	dbra	d2,.c2
	moveq	#0,d0
	movec	d0,cacr
	move.w	#$7202,(a3)		; moveq #2,d1
	nop
	jsr	(a3)
	chkl	d1,2,67
	move.w	#$7203,(a3)
	nop
	move.l	#$80008000,d0
	movec	d0,cacr
	jsr	(a3)
	chkl	d1,3,68
	move.l	#$80000000,d0		; the last instruction in front of the MOVEC is a store
	move.w	#$7204,(a3)
	movec	d0,cacr
	jsr	(a3)
	chkl	d1,4,69
	bra.s	.c3
	cnop	0,16
.smc:	moveq	#1,d1
	rts
.c3:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	(a2),d1
	move.l	#$99999999,($F2F4).l
	move.l	#$A000,($F2F0).l
	nop
	move.l	(MAP).l,d2
	move.l	(MAP).l,d2
	cpushl	dc,(a2)
	move.l	(a2),d1
	chkl	d1,$99999999,70
	move.l	#$AAAAAAAA,($F2F4).l
	move.l	#$A000,($F2F0).l
	nop
	move.l	(MAP).l,d2
	move.l	(MAP).l,d2
	cinva	dc
	move.l	(a2),d1
	chkl	d1,$AAAAAAAA,71

	move.l	#$528251CB,($F680).l	; addq.l #1,d2; dbra d3,*-2; rts
	move.l	#$FFFC4E75,($F684).l
	nop
	moveq	#0,d2
	moveq	#9,d3
	move.l	(FETCHES).l,d4
	jsr	($00DFF680).l
	chkl	d2,10,72
	move.l	(FETCHES).l,d2
	sub.l	d4,d2
	cmp.l	#40,d2
	bcc.s	.c4
	move.w	#72,(num).l
	bra	fail
.c4:
	move.w	#$600D,(DONEREG).l
	bra.s	*

fail:	move.w	(num).l,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	move.w	#99,(num).l
	bra.s	fail

; the log against the entries behind the call
check:	nop
	movem.l	d0-d2/a0-a1,-(sp)
	move.l	20(sp),a0
	lea	(LOG).l,a1
	moveq	#0,d0
.l:	move.l	(a0)+,d1
	beq.s	.e
	addq.l	#1,d0
	cmp.l	(a1)+,d1
	beq.s	.l
.bad:	move.l	d1,($F104).l
	move.l	-4(a1),($F104).l
	move.l	d0,($F104).l
	bra	fail
.e:	cmp.l	(LOGN).l,d0
	bne.s	.bad
	move.l	a0,20(sp)
	movem.l	(sp)+,d0-d2/a0-a1
	rts

h_div:
h_chk:
h_trap:	rte
h_trace: rte
h_irq:	clr.w	($F110).l
	addq.w	#1,(irqs).l
	nop
	rte

; the program for the device's space: position independent
code:	moveq	#0,d2
	moveq	#2,d3
.l:	add.l	#$12345678,d2
	move.l	(DEV+4).l,(DEV+8).l
	addq.l	#1,d2
	moveq	#0,d4
	move.l	#$11223344,(scr.l,d4.l)	; six words
	nop
	dbra	d3,.l
	rts
codee:

	org	$3500
num:	dc.w	0
irqs:	dc.w	0
ptr:	dc.l	0
scr:	dc.l	0
