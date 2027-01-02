; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080 (T074): an interrupt ends CPUSHA and CPUSHP behind the 16 bytes in progress; RTE starts the instruction again.
; Memory repeats every megabyte: data goes through $02xxxxxx (DTT0, copyback), $00xxxxxx (DTT1, noncachable) shows what memory holds.
; Every interrupt is timed, from the clock in which the bench raises it to the read of the clock by the handler's first instruction:
; more than LIMIT clocks (5 us at 113.44 MHz) is an error.  Run with +slowack=15 too.
; assembled with vasmm68k_mot -Fbin -m68040 -no-opt
;   100   an interrupt at every clock of an operation (8 dirty lines, 2 clean ones; between its start and its end not at every clock), the handler does something else each time:
;         nothing, dirties lines, CPUSHA DC, CPUSHA BC, DE off, write-through, runs the code behind the CPUSH, CPUSHP
;         +1 memory, +2 a line is still valid, +3 the code behind it, +4 the handler's lines, +5 latency, +6 number of interrupts
;   200   the whole cache dirty
;   300   an interrupt a few clocks behind every RTE, without end: the instruction ends all the same
;   400   masked: no restart, no clock more
;   500   T1, T0: one trace, behind the instruction
;   600   level 7 at mask 7
;   700   a bus error on a push
;   800   STOP and RESET behind it
;   900   CINVA is not cut, and leaves the handler's stores alone; clean caches

LIMIT	equ	567
LIMITC	equ	1200			; CINVA is not ended early: 512 clocks, and 128 for the instruction cache
IPLREG	equ	$F110
IRQIN	equ	$F148
IRQSK	equ	$F16E
CLOCK	equ	$F2AC
RAISED	equ	$F2B8
BERRA	equ	$F2E0
CB	equ	$02000000
M	equ	$20000
D	equ	CB+M
SP1	equ	CB+$6000
H1	equ	D+$0008			; the handler's long words: in a line of the program's, in lines of its own
H2	equ	D+$1048
H3	equ	D+$5048
H4	equ	D+$3F88

nirq	equ	$3600
nrest	equ	$3604			; interrupts with the PC of the instruction itself
maxl	equ	$3608
act	equ	$360C
rearm	equ	$3610
ndirt	equ	$3614
ntr	equ	$3618
nberr	equ	$361C
srval	equ	$3620
lev7	equ	$3622
group	equ	$3624
clk0	equ	$3628
late	equ	$362C
step	equ	$362E
last	equ	$3630
maxa	equ	$3634

need	macro				; condition, error of the group
	b\1.s	.ok\@
	moveq	#\2,d7
	bra	fail
.ok\@:
	endm

	org	0
	dc.l	$3400,start
	dc.l	h_acc
	rept	6
	dc.l	unexp
	endr
	dc.l	h_trace
	rept	16
	dc.l	unexp
	endr
	dc.l	h_irq			; level 2
	rept	4
	dc.l	unexp
	endr
	dc.l	h_irq			; level 7
	rept	224
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$0200C020,d0
	movec	d0,dtt0
	move.l	#$0000C040,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	cinva	bc
	moveq	#0,d5
	lea	(nirq).l,a0
	moveq	#15,d0
.c:	clr.l	(a0)+
	dbra	d0,.c
	move.w	#$2000,(srval).l
	move.l	#act0,(act).l
	lea	(D).l,a4

;---------------------------------------------------------------- every clock
	move.w	#100,(group).l
	move.w	#17,(step).l
	lea	op_dc(pc),a2
	bsr	sweep
	move.w	#31,(step).l
	lea	op_bc(pc),a2
	bsr	sweep
	move.l	#act0,(act).l		; ... finer where the data cache ends and the instruction cache would begin
	move.w	(last).l,d3		; (measured with cold caches: the end is 400 clocks before it)
	sub.w	#400,(last).l
	sub.w	#1000,d3
.ic:	bsr	round
	addq.w	#5,d3
	cmp.w	(last).l,d3
	blo.s	.ic
	lea	op_pdc(pc),a2
	bsr	sweep
	lea	op_pbc(pc),a2
	bsr	sweep

;---------------------------------------------------------------- all dirty
	move.w	#200,(group).l
	lea	op_bc(pc),a2
	move.w	#5003,d3
	move.l	#act1,(act).l
	bsr	big
	lea	op_dc(pc),a2
	move.w	#1,d3
	move.w	#1501,(rearm).l
	bsr	big
	lea	op_pdc(pc),a2
	move.w	#777,d3
	lea	(D+$E000).l,a4		; (the last page to be filled)
	bsr	big
	lea	(D).l,a4

;---------------------------------------------------------------- without end
	move.w	#$8000+300,(group).l	; (no limit)
	lea	op_dc(pc),a2
	bsr	storms
	lea	op_bc(pc),a2
	bsr	storms
	lea	op_pdc(pc),a2
	bsr	storms
	lea	op_dc(pc),a2		; ... at least 16 bytes each time, or 32 sets
	move.l	#act0,(act).l
	move.w	#30,(rearm).l
	moveq	#30,d3
	bsr	round
	clr.w	(rearm).l
	cmp.l	#80,(nrest).l
	need	ls,7
	clr.l	(maxl).l

;---------------------------------------------------------------- masked
	move.w	#400,(group).l
	lea	op_dc(pc),a2
	bsr	masked
	lea	op_bc(pc),a2
	bsr	masked

;---------------------------------------------------------------- trace
	move.w	#500,(group).l
	move.l	#act1,(act).l
	move.w	#$A000,(srval).l
	lea	op_dc(pc),a2
	bsr	traces
	lea	op_pbc(pc),a2
	bsr	traces
	move.w	#$6000,(srval).l
	lea	op_bc(pc),a2
	bsr	traces

;---------------------------------------------------------------- level 7
	move.w	#600,(group).l
	move.w	#$2700,(srval).l
	st	(lev7).l
	lea	op_dc(pc),a2
	moveq	#1,d3
.l7:	bsr	round
	addq.w	#3,d3
	cmp.w	#250,d3
	bls.s	.l7
	clr.w	(lev7).l
	move.w	#$2000,(srval).l

;---------------------------------------------------------------- a bus error on a push
	move.w	#700,(group).l
	lea	op_dc(pc),a2
	moveq	#1,d3
.be:	bsr	fill
	clr.l	(nberr).l
	move.l	#D+$4014,(BERRA).l
	bsr	run
	cmp.l	#1,(nberr).l
	need	eq,8
	bsr	verify
	addq.w	#7,d3
	cmp.w	#1000,d3
	bls.s	.be

;---------------------------------------------------------------- STOP, RESET
	move.w	#800,(group).l
	lea	op_stop(pc),a2
	moveq	#1,d3
.st:	bsr	fill
	move.w	#2000,(rearm).l		; the one that ends the STOP
	bsr	run
	clr.w	(rearm).l
	move.w	#0,(IRQIN).l
	bsr	verify
	add.w	#17,d3
	cmp.w	#700,d3
	bls.s	.st
	lea	op_rst(pc),a2
	moveq	#1,d3
.rs:	bsr	fill
	bsr	run
	bsr	verify
	cmp.l	(M+$0004).l,d5
	need	eq,9
	cmp.l	(M+$1004).l,d5
	need	eq,9
	cmp.l	(M+$3FC4).l,d5
	need	eq,9
	add.w	#97,d3
	cmp.w	#700,d3
	bls.s	.rs

;---------------------------------------------------------------- CINVA, clean caches
	move.w	#900,(group).l
	lea	op_cdc(pc),a2
	bsr	clean
	lea	op_cbc(pc),a2
	bsr	clean
	lea	op_dc(pc),a2
	bsr	clean
	lea	op_bc(pc),a2
	bsr	clean

	move.l	(maxa).l,($F104).l
	move.w	#$600D,($F102).l
	bra.s	*

fail:	add.w	(group).l,d7
	and.w	#$7FFF,d7
	move.l	d3,($F104).l
	move.l	a2,($F104).l
	move.l	(maxl).l,($F104).l
	move.w	d7,($F100).l
	move.w	#$BAD0,($F102).l
	bra.s	*
unexp:	move.w	#999,($F100).l
	move.w	#$BAD0,($F102).l
	bra.s	*

;---------------------------------------------------------------- the operations: each with its successor in one line
	cnop	0,64
op_dc:	cpusha	dc
	moveq	#0,d0
	rts
	cnop	0,64
op_bc:	cpusha	bc
	moveq	#0,d0
	rts
	cnop	0,64
op_pdc:	cpushp	dc,(a4)
	moveq	#0,d0
	rts
	cnop	0,64
op_pbc:	cpushp	bc,(a3)			; the page of this code, in the data cache at its own address: nothing there
	moveq	#0,d0
	rts
	cnop	0,64
op_cdc:	cinva	dc
	moveq	#0,d0
	rts
	cnop	0,64
op_cbc:	cinva	bc
	moveq	#0,d0
	rts
	cnop	0,64
op_stop: cpusha	dc
	stop	#$2000
	rts
	cnop	0,64
op_rst:	cpusha	dc
	move.l	d5,(D+$0004).l
	move.l	d5,(D+$1004).l
	move.l	d5,(D+$3FC4).l
	reset
	rts

;---------------------------------------------------------------- a2: operation, d3: clocks to the interrupt
sweep:	moveq	#0,d3
	bsr	round
	move.l	(clk0).l,d0
	sub.w	#50,d0
	move.w	d0,(last).l
	moveq	#1,d3
	move.w	#40,(late).l
	lea	acts(pc),a6
	move.l	a6,d4
.l:	move.l	d4,a6
	move.l	(a6)+,d0
	bne.s	.a
	lea	acts(pc),a6
	move.l	(a6)+,d0
.a:	move.l	a6,d4
	move.l	d0,(act).l
	bsr	round
	moveq	#1,d0			; every clock at the start and at the end
	cmp.w	#40,d3
	blo.s	.s
	cmp.w	(last).l,d3
	bhs.s	.s
	move.w	(step).l,d0
.s:	add.w	d0,d3
	tst.l	(nrest).l		; until it comes too late 40 times
	beq.s	.late
	move.w	#40,(late).l
	bra.s	.l
.late:	subq.w	#1,(late).l
	bpl.s	.l
	cmp.w	#200,d3			; (it has been cut short at least that long)
	need	hi,6
	rts
acts:	dc.l	act0,act1,act2,act3,act4,act5,act6,act7,0

round:	bsr	fill
	bsr	run
	bra	verify

storms:	lea	sttab(pc),a6
	move.l	a6,d4
.l:	move.l	d4,a6
	move.l	(a6)+,d0
	beq.s	.x
	move.l	d0,(act).l
	move.w	(a6)+,d3
	move.w	d3,(rearm).l
	move.l	a6,d4
	bsr	round
	clr.l	(maxl).l		; (the last of such interrupts may wait for all sets)
	bra.s	.l
.x:	rts
sttab:	dc.l	act0
	dc.w	20
	dc.l	act1
	dc.w	25
	dc.l	act1
	dc.w	120
	dc.l	act1
	dc.w	300
	dc.l	act2
	dc.w	30
	dc.l	act3
	dc.w	70
	dc.l	act7
	dc.w	40
	dc.l	0

masked:	move.w	#$2700,(srval).l
	moveq	#0,d3
	bsr	round
	bsr	round
	bsr	round
	bsr	round
	bsr	round
	move.l	(clk0).l,-(sp)		; clocks without a request
	bsr	round
	bsr	round
	bsr	round			; (verify does something more every fourth time)
	move.l	(sp)+,d4
	move.w	#100,d3
	bsr	round
	tst.l	(nirq).l
	need	eq,1
	move.l	(clk0).l,d0
	sub.l	d4,d0
	lsr.w	#4,d4			; a sixteenth, and some for other waits of the memory
	add.w	#60,d4
	cmp.w	d4,d0
	need	le,2
	move.w	#$2000,(srval).l
	rts

traces:	moveq	#1,d3
.l:	bsr	round
	cmp.l	#1,(ntr).l		; (its PC: h_trace)
	need	eq,8
	add.w	#13,d3
	cmp.w	#900,d3
	bls.s	.l
	rts

clean:	moveq	#1,d3
	clr.l	(maxl).l
.l:	move.l	#act1,(act).l		; (its stores come behind CINVA, and stay)
	bsr	clr
	move.l	(ndirt).l,d0
	move.l	d0,(H1-CB).l
	move.l	d0,(H2-CB).l
	move.l	d0,(H3-CB).l
	move.l	d0,(H4-CB).l
	move.w	#0,(IPLREG).l
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	jsr	(a2)
.w:	tst.l	(nirq).l
	beq.s	.w
	move.w	#$2700,sr
	cmp.w	#200,d3			; between these two it is inside CINVA for certain, which is not cut
	blo.s	.n
	cmp.w	#500,d3
	bhi.s	.n
	cmp.l	#op_cdc,a2
	blo.s	.n
	cmp.l	#op_cbc,a2
	bhi.s	.n
	tst.l	(nrest).l
	need	eq,6
	move.l	(ndirt).l,d0
	cmp.l	(H1).l,d0
	need	eq,4
	cmp.l	(H4).l,d0
	need	eq,4
.n:	add.w	#11,d3
	cmp.w	#700,d3
	bls	.l
	cmp.l	#op_cdc,a2
	blo.s	lat
	cmp.l	#op_cbc,a2
	bhi.s	lat
	sub.l	#LIMITC-LIMIT,(maxl).l
	bpl.s	lat
	clr.l	(maxl).l
lat:	cmp.l	#LIMIT,(maxl).l
	bls.s	.ok
	moveq	#5,d7
	bra	fail
.ok:	move.l	(maxl).l,d1
	cmp.l	(maxa).l,d1
	bls.s	.x
	move.l	d1,(maxa).l
.x:	clr.l	(maxl).l
	rts

; 10 lines, 8 of them with dirty blocks; the code behind the operation
fill:	addq.w	#1,d5
	lea	lines(pc),a0
.f:	move.l	(a0)+,d0
	beq.s	.g
	move.l	d0,a1
	move.l	d5,d1
	swap	d1
	move.w	a1,d1
	move.l	d1,(a1)
	btst	#6,d0			; every other one: one block only
	bne.s	.f
	add.w	#$14,d1
	move.l	d1,$14(a1)
	add.w	#$14,d1
	move.l	d1,$28(a1)
	add.w	#$14,d1
	move.l	d1,$3C(a1)
	bra.s	.f
.g:	tst.l	(D+$8040).l
	tst.l	(D+$A000).l
	move.l	a2,a1
	add.l	#CB,a1
	lea	(a1),a3			; CPUSHP BC: this code's line in the window
	cmp.w	#$7000,2(a1)		; (a STOP or a store there: leave it)
	blo.s	clr
	cmp.w	#$70FF,2(a1)
	bhi.s	clr
	move.b	d5,3(a1)
clr:	clr.l	(nirq).l
	clr.l	(nrest).l
	clr.l	(ntr).l
	rts

lines:	dc.l	D+$0000,D+$4000,D+$0040,D+$07C0,D+$0840,D+$2000,D+$6040,D+$3FC0,0

run:	move.l	sp,a5
	lea	(SP1).l,sp
	clr.l	-4(sp)			; (or the interrupt may meet the miss of the return address)
	move.w	(srval).l,sr
	move.l	(CLOCK).l,(clk0).l
	tst.w	(lev7).l
	bne.s	.l7
	move.w	d3,(IRQIN).l
	bra.s	.go
.l7:	move.w	d3,d1
	lsl.w	#8,d1
	move.b	#$70,d1
	move.w	d1,(IRQSK).l
.go:	jsr	(a2)
	move.l	(CLOCK).l,d1
	sub.l	(clk0).l,d1
	move.l	d1,(clk0).l
	clr.w	(rearm).l
	tst.w	d3
	beq.s	.x
	cmp.w	#$2700,(srval).l
	bne.s	.w
	tst.w	(lev7).l
	beq.s	.x
.w:	tst.l	(nirq).l
	beq.s	.w
.x:	move.w	#0,(IRQIN).l
	move.w	#$2700,sr
	move.w	#0,(IPLREG).l
	move.l	a5,sp
	rts

verify:	move.b	d0,d2
	lea	lines(pc),a0
.f:	move.l	(a0)+,d0
	beq.s	.g
	cmp.l	#op_pdc,a2		; CPUSHP: its page
	bne.s	.all
	move.w	d0,d1
	and.w	#$F000,d1
	bne.s	.f
.all:	cmp.l	#op_pbc,a2
	beq.s	.g
	move.l	d0,a1
	sub.l	#CB,a1
	bsr	one
	move.w	d5,d1			; (every fourth time)
	and.w	#3,d1
	bne.s	.f
	cmp.l	#D,d0			; the line has left the cache (H1's: the handler may have come behind it)
	beq.s	.f
	move.l	d0,a1
	not.l	$20-CB(a1)
	move.l	$20(a1),d1
	cmp.l	$20-CB(a1),d1
	need	eq,2
	bra.s	.f
.g:	cmp.b	#$70,2(a2)
	bne.s	.nc
	cmp.l	#op_dc,a2
	beq.s	.nc
	cmp.l	#op_pdc,a2
	beq.s	.nc
	cmp.b	d2,d5
	need	eq,3
.nc:	move.l	(ndirt).l,d0
	cmp.l	(H1).l,d0
	need	eq,4
	cmp.l	(H2).l,d0
	need	eq,4
	cmp.l	(H3).l,d0
	need	eq,4
	cmp.l	(H4).l,d0
	need	eq,4
	cmp.l	#op_pdc,a2
	blo.s	.k
	cmp.l	#op_pbc,a2
	bhi.s	.k
	cpusha	dc			; ... and the other pages
	lea	lines(pc),a0
.h:	move.l	(a0)+,d0
	beq.s	.i
	move.l	d0,a1
	sub.l	#CB,a1
	bsr.s	one
	bra.s	.h
.i:	move.l	(ndirt).l,d0
	cpusha	dc
	cmp.l	(H1-CB).l,d0
	need	eq,4
	cmp.l	(H2-CB).l,d0
	need	eq,4
	cmp.l	(H3-CB).l,d0
	need	eq,4
	cmp.l	(H4-CB).l,d0
	need	eq,4
.k:	tst.w	d3
	beq.s	.j
	tst.w	(group).l
	bmi.s	.j
	tst.l	(nirq).l
	bne	lat
	tst.w	(lev7).l
	bne.s	.no
	cmp.w	#$2700,(srval).l
	beq.s	.j
.no:	moveq	#6,d7
	bra	fail
.j:	rts

one:	move.l	d5,d1
	swap	d1
	move.w	a1,d1
	cmp.l	(a1),d1
	need	eq,1
	btst	#6,d0
	bne.s	.x
	add.w	#$14,d1
	cmp.l	$14(a1),d1
	need	eq,1
	add.w	#$14,d1
	cmp.l	$28(a1),d1
	need	eq,1
	add.w	#$14,d1
	cmp.l	$3C(a1),d1
	need	eq,1
.x:	rts

big:	addq.w	#1,d5
	bsr	clr
	lea	(D).l,a0
	move.l	d5,d0
	swap	d0
	clr.w	d0
	move.w	#15359,d1
	lea	(CB+$7000).l,a1
.f:	move.w	d0,d2			; each 16 KB: a miss more, or they all take the ways of the 16 KB before
	and.w	#$3FFF,d2
	bne.s	.g
	tst.l	(a1)
	add.w	#$1000,a1
.g:	move.l	d0,(a0)+
	addq.w	#4,d0
	dbra	d1,.f
	clr.l	(ndirt).l		; (H1 to H4 are overwritten)
	clr.l	(H1).l
	clr.l	(H2).l
	clr.l	(H3).l
	clr.l	(H4).l
	bsr	run
	tst.l	(nrest).l
	need	ne,6
	cpusha	dc			; (the handler's own; CPUSHP: the other pages)
	lea	(D).l,a0
	move.l	d5,d0
	swap	d0
	clr.w	d0
	move.w	#15359,d1
.c:	cmp.l	(a0)+,d0
	beq.s	.n
	lea	-4(a0),a1
	cmp.l	#H1,a1
	beq.s	.h
	cmp.l	#H2,a1
	beq.s	.h
	cmp.l	#H3,a1
	beq.s	.h
	cmp.l	#H4,a1
	beq.s	.h
	moveq	#1,d7
	bra	fail
.h:	move.l	(a1),d2
	cmp.l	(ndirt).l,d2
	need	eq,4
.n:	addq.w	#4,d0
	dbra	d1,.c
	cinva	dc
	bra	lat

;---------------------------------------------------------------- handlers: d6, d7, a6 are theirs
	cnop	0,64			; (one line to fetch)
h_irq:	move.l	(CLOCK).l,d7
	move.w	#0,(IPLREG).l
	sub.l	(RAISED).l,d7
	move.l	2(sp),a6		; the instruction's own PC or the next one's: further on it is the empty caches that take time
	subq.l	#2,a6
	cmp.l	a2,a6
	bhi.s	.a
	cmp.l	(maxl).l,d7
	bls.s	.a
	move.l	d7,(maxl).l
.a:	cmp.l	2(sp),a2
	bne.s	.b
	addq.l	#1,(nrest).l
.b:	addq.l	#1,(nirq).l
	move.l	(act).l,a6
	jsr	(a6)
	move.w	(rearm).l,d6
	beq.s	.e
	move.w	d6,(IRQIN).l
.e:	rte

act0:	rts
act1:	bsr.s	dirt
	rts
act2:	bsr.s	dirt
	cpusha	dc
	rts
act3:	cpusha	bc
	bsr.s	dirt
	rts
act4:	move.l	#$00008000,d6		; DE off
	movec	d6,cacr
	bsr.s	dirt
	move.l	#$80008000,d6
	movec	d6,cacr
	rts
act5:	move.l	#$0200C000,d6		; write-through
	movec	d6,dtt0
	bsr.s	dirt
	move.l	#$0200C020,d6
	movec	d6,dtt0
	rts
act6:	cmp.b	#$70,2(a2)
	bne.s	.x
	move.l	d0,d6
	jsr	2(a2)			; its line is in the instruction cache again, as memory has it now
	move.l	d6,d0
.x:	rts
act7:	move.l	a4,-(sp)
	lea	(H2).l,a4
	bsr.s	dirt
	cpushp	bc,(a4)
	move.l	(sp)+,a4
	rts
dirt:	addq.l	#1,(ndirt).l
	addq.l	#1,(H1).l
	addq.l	#1,(H2).l
	addq.l	#1,(H3).l
	addq.l	#1,(H4).l
	rts

h_trace: cmp.l	8(sp),a2
	bne.s	.x
	addq.l	#1,(ntr).l
	addq.l	#2,a2			; (an interrupt may come here: not d7)
	cmp.l	2(sp),a2
	need	eq,9
	subq.l	#2,a2
.x:	rte

; the push goes to memory by hand
h_acc:	movem.l	d0/a0-a1,-(sp)
	clr.l	(BERRA).l
	addq.l	#1,(nberr).l
	cmp.w	#$7008,12+6(sp)
	need	eq,9
	move.l	12+20(sp),d0
	and.l	#$000FFFF0,d0
	cmp.l	#M+$4010,d0
	need	eq,9
	move.l	d0,a0
	lea	12+44(sp),a1
	move.l	(a1)+,(a0)+
	move.l	(a1)+,(a0)+
	move.l	(a1)+,(a0)+
	move.l	(a1)+,(a0)+
	movem.l	(sp)+,d0/a0-a1
	rte
