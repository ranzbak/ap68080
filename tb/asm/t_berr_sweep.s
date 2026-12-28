; AP68080: a bus error on every access of an instruction, one after the other
; assembled with vasmm68k_mot -Fbin -m68040
;
; Every program of the table below runs once without an error: its registers,
; flags and the 128 bytes at BUF are the reference.  Then it runs again for
; each long word of BUF, and for each long word of its code, with a bus error
; on every access to that long word until the handler has "repaired" it
; ($F2E0 = 0), completed the write if it was one (MC68040UM 8.4.6: WB1, or
; PD0 to PD3 of a push) and executed RTE.  The results must be the same.
;
; The table names the long words of BUF that the program touches (bit 31: the
; first): these must have given an access error, their neighbours not.  So an
; access that lost its error fails too.
;
; Three times: DE and IE off; write-through; copyback in user mode, where the
; handler and the checks (supervisor: noncachable) push the dirty lines.
;
; A failure prints the program, the mode, the address and the difference.

FAILREG	equ	$F100
DONEREG	equ	$F102
PRINT	equ	$F104
BERRA	equ	$F2E0

BUF	equ	$C000		; 128 bytes: two lines of 64
RES	equ	$C200		; what the program has left
REF	equ	$C400		; ... without an error
NRES	equ	16+2+12+32	; long words of RES

	org	0
	dc.l	$3400,start,h_berr
	rept	29
	dc.l	unexp
	endr
	dc.l	h_end			; TRAP #0: the program's end
	rept	223
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$0000A040,d0		; supervisor data: noncachable
	movec	d0,dtt1
	move.l	($F2E8).l,d0
	btst	#3,d0
	bne.s	.x080
	clr.l	(t_x080).l		; a 68040: the table ends before the 68080's programs
.x080:	moveq	#0,d7			; mode
mode:	move.w	d7,(vmode).l
	cpusha	bc
	lsl.w	#3,d7
	movem.l	(modes,pc,d7.w),d0-d1
	movec	d0,cacr
	movec	d1,dtt0
	lea	table,a6
prog:	move.l	a6,(vprog).l
	clr.l	(vaddr).l
	bsr	run
	tst.l	(nberr).l
	bne	unexp
	lea	(RES).l,a0
	lea	(REF).l,a1
	move.w	#NRES-1,d0
cpref:	move.l	(a0)+,(a1)+
	dbra	d0,cpref
; each long word of BUF
	move.l	(vprog).l,a6
	moveq	#0,d6
data:	move.l	8(a6),d5
	move.l	d5,d3
	lsl.l	d6,d3			; N: it is one that the program touches
	smi	(want).l
	bmi.s	.go
	tst.w	(vmode).l		; the others: only in the first mode, and only the neighbours
	bne.s	.next
	move.l	d5,d3
	lsr.l	#1,d3
	add.l	d5,d5
	or.l	d3,d5
	lsl.l	d6,d5
	bpl.s	.next
.go:	moveq	#0,d0
	move.w	d6,d0
	lsl.w	#2,d0
	add.l	#BUF,d0
	bsr	once
	cmp.w	#2,(vmode).l		; (copyback: a line that is there gives no error)
	beq.s	.next
	tst.l	(nberr).l
	sne	d0
	cmp.b	(want).l,d0
	bne	badmask
.next:	addq.w	#1,d6
	cmp.w	#32,d6
	bne.s	data
; each long word of the code
	cmp.w	#2,(vmode).l		; (copyback changes nothing for them)
	beq.s	last
	move.l	(a6),d6
code:	cinva	ic
	move.l	d6,d0
	bsr	once
	tst.w	12(a6)			; bit 15: not all of it is executed
	bmi.s	.next
	tst.l	(nberr).l
	beq	badmask
.next:	addq.l	#4,d6
	cmp.l	4(a6),d6
	blo.s	code
last:	lea	14(a6),a6
	tst.l	(a6)
	bne	prog
	move.w	(vmode).l,d7
	addq.w	#1,d7
	cmp.w	#3,d7
	bne	mode
	move.w	#$600D,(DONEREG).l
	stop	#$2700

modes:	dc.l	$00008000,0		; (IE only for the frame around the program)
	dc.l	$80008000,0
	dc.l	$80008000,$00008020	; user data: copyback

; one run with the error at d0; the results must be those of the first
once:	movem.l	d5-d6/a6,-(sp)
	move.l	d0,(vaddr).l
	bsr.s	run
	lea	(RES).l,a0
	lea	(REF).l,a1
	move.w	#NRES-1,d0
.cmp:	cmpm.l	(a0)+,(a1)+
	dbne	d0,.cmp
	bne	badres
	movem.l	(sp)+,d5-d6/a6
	rts

; everything as at the start, then the program; its TRAP #0 comes back here
run:	clr.l	(nberr).l
	movem.l	init(pc),d0-d7/a0-a3
	movem.l	d0-d7/a0-a3,(BUF).l
	movem.l	init+48(pc),d0-d7/a0-a3
	movem.l	d0-d7/a0-a3,(BUF+48).l
	movem.l	init+96(pc),d0-d7
	movem.l	d0-d7,(BUF+96).l
	move.l	(vprog).l,a6
	fmovem.x	fpinit(pc),fp0-fp3
	fmove.l	#0,fpsr
	lea	(BUF+64).l,a0
	move.l	a0,usp
	move.l	(a6),(vpc).l
	move.w	12(a6),d0
	and.w	#$2000,d0		; bit 13: a supervisor program
	move.l	sp,(vsp).l
	clr.w	-(sp)
	move.l	(vpc).l,-(sp)
	move.w	d0,-(sp)
	move.l	(vaddr).l,(BERRA).l
	tst.w	(vmode).l
	bne.s	.ie
	moveq	#0,d0
	movec	d0,cacr
.ie:	nop
	movem.l	regs(pc),d0-a6
	rte
h_end:	nop				; (the errors of its last stores come here)
	move.l	d0,(RES).l
	cmp.w	#2,(vmode).l
	bne.s	.nc
	cpusha	dc
	nop
.nc:	move.l	(RES).l,d0
	movem.l	d0-a6,(RES).l
	move.l	usp,a0
	move.l	a0,(RES+60).l
	clr.l	(BERRA).l
	movec	cacr,d0
	or.w	#$8000,d0
	movec	d0,cacr
	moveq	#0,d0
	move.w	(sp),d0
	move.l	d0,(RES+64).l
	fmove.l	fpsr,(RES+68).l
	fmovem.x	fp0-fp3,(RES+72).l
	movem.l	(BUF).l,d0-d7/a0-a3
	movem.l	d0-d7/a0-a3,(RES+120).l
	movem.l	(BUF+48).l,d0-d7/a0-a3
	movem.l	d0-d7/a0-a3,(RES+168).l
	movem.l	(BUF+96).l,d0-d7
	movem.l	d0-d7,(RES+216).l
	move.l	(vsp).l,sp
	rts

; ------------------------------------------------------------- the handler
h_berr:	movem.l	d0-d2/a0-a1,-(sp)	; the frame: 20(sp)
	addq.l	#1,(nberr).l
	move.l	(BERRA).l,d2		; (nothing in the bench reads it: memory)
	clr.l	(BERRA).l
	cmp.w	#$7008,26(sp)
	bne	badfrm
	move.w	32(sp),d1		; SSW
	move.w	d1,d0
	and.w	#$F480,d0		; CP CU CT CM ATC X
	bne	badfrm
	btst	#8,d1
	bne.s	.read
	tst.b	39(sp)			; WB1S
	bmi.s	.wb1
	move.w	d1,d0			; a push
	and.w	#$7F,d0
	cmp.w	#$60,d0
	bne	badfrm
	move.l	40(sp),a0
	move.l	a0,d0
	and.w	#15,d0
	bne	badfrm
	movem.l	64(sp),d0-d1
	movem.l	d0-d1,(a0)
	movem.l	72(sp),d0-d1
	movem.l	d0-d1,8(a0)
	bra.s	.line
.wb1:	move.l	60(sp),a0		; WB1A
	cmp.l	40(sp),a0
	bne	badfrm
	move.l	a0,d1
	and.w	#3,d1
	lsl.w	#3,d1
	move.l	64(sp),d0
	rol.l	d1,d0			; the first byte is on top
	move.w	38(sp),d1
	and.w	#$60,d1			; SIZE: 0 long, $20 byte, $40 word
	bne.s	.wbs
	move.l	d0,(a0)
	bra.s	.near
.wbs:	swap	d0
	cmp.w	#$40,d1
	bne.s	.wbb
	move.w	d0,(a0)
	bra.s	.near
.wbb:	lsr.w	#8,d0
	move.b	d0,(a0)
	bra.s	.near
.read:	tst.b	39(sp)
	bmi	badfrm
	and.w	#2,d1			; code: the address is good to 16 bytes
	bne.s	.line
	btst	#3,33(sp)		; ... and that of a line transfer
	beq.s	.near
.line:	move.l	40(sp),d0
	eor.l	d2,d0
	and.l	#$FFFFFFF0,d0
	beq.s	.ok
	bra.s	.far
.near:	move.l	40(sp),d0		; the operand's address: at most 3 in front or behind
	sub.l	d2,d0
	addq.l	#3,d0
	cmp.l	#7,d0
	blo.s	.ok
; two stores to one long word can both have failed; the first of them has cleared the address
.far:	tst.l	d2
	beq.s	.ok
	bra	badfrm
.ok:	movem.l	(sp)+,d0-d2/a0-a1
	rte

badfrm:	move.l	#$BADF0000,(PRINT).l
	move.l	26(sp),(PRINT).l	; format, EA
	move.l	32(sp),(PRINT).l	; SSW, WB3S
	move.l	36(sp),(PRINT).l	; WB2S, WB1S
	move.l	40(sp),(PRINT).l	; FA
	bra.s	bad
badres:	move.l	-(a0),(PRINT).l		; is
	move.l	-(a1),(PRINT).l		; should be
	move.l	a0,(PRINT).l		; where
	bra.s	bad
badmask: move.l	#$BAD00000,(PRINT).l	; an error that did not come, or one too many
bad:	move.l	(vprog).l,(PRINT).l
	move.l	(vaddr).l,(PRINT).l
	move.l	(vprog).l,d0
	sub.l	#table,d0
	divu.w	#14,d0
	addq.w	#1,d0
	move.w	(vmode).l,d1
	mulu.w	#100,d1
	add.w	d1,d0
	move.w	d0,(FAILREG).l		; 100 * mode + the program's number
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700
unexp:	move.w	#999,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700

	cnop	0,4
nberr:	dc.l	0
vprog:	dc.l	0
vaddr:	dc.l	0
vsp:	dc.l	0
vpc:	dc.l	0
vmode:	dc.w	0
want:	dc.w	0

; ------------------------------------------------------- the start values
	cnop	0,4
regs:	dc.l	$00000004,$89ABCDEF,$FEDCBA98,$00000008,$5A5A1234,$0000000C,$C0C0C0C0,$1F2E3D4C
	dc.l	BUF+32,BUF+64,BUF+96,BUF+16,BUF+78,BUF+13,$66666666
fpinit:	dc.l	$3FFF0000,$80000000,0	; 1
	dc.l	$40000000,$C0000000,0	; 3
	dc.l	$BFFE0000,$A0000000,0	; -0.625
	dc.l	$40010000,$90000000,0	; 4.5
init:	dc.l	$01020304,$11223344,$55667788,$99AABBCC		;  0
	dc.l	$DDEEFF00,$0F1E2D3C,$4B5A6978,$8796A5B4		;  4, BUF+16
	dc.l	$3FFF0000,$C0000000,$00000000,$40000000		;  8, BUF+32: 1.5
	dc.l	$A0000000,$00000000,$40080000,$00000000		; 12, BUF+48; double 3 at 56
	dc.l	$C3D2E1F0,$00112233,$44556677,$8899AABB		; 16, BUF+64
	dc.l	BUF+64,BUF+24,$00000002,p_jt			; 20, BUF+80
	dc.l	$CCDDEEFF,$13579BDF,$2468ACE0,$0BADF00D		; 24, BUF+96
	dc.l	$12345678,$1ABCDEF0,$31415926,$27182818		; 28, BUF+112

; ----------------------------------------------------------- the programs
prg	macro				; name, long words of BUF, flags ($2000 supervisor, $8000 jumps)
	dc.l	\1,\1_e
	dc.l	\2
	dc.w	\3
	endm
table:	prg	p_mml,%00000000111111110000000000000000,0
	prg	p_mmw,%00010000000000001111000000000000,0
	prg	p_mms,%11111111000000000000000000000000,0
	prg	p_mmb,%00001000111100000000000000000000,0
	prg	p_mmi,%00000000000111000000000000000000,0
	prg	p_mmj,%00000000000000001110111100000000,0
	prg	p_mmo,%00011111100000000000000000000000,0
	prg	p_mm7,%00000000000001111111000000000000,0
	prg	p_m16,%00001111111111111111111100000000,0
	prg	p_c2y,%00000000100000001000000000000000,0
	prg	p_c2n,%00000000100000001000000000000000,0
	prg	p_c2w,%00000000100000001000000000000000,0
	prg	p_cas,%00000000110000001000000010000000,0
	prg	p_bfr,%00000000111000000000000000000000,0
	prg	p_bfw,%00011111000000000000110000000000,0
	prg	p_mis,%00011011000110011000000000011001,0
	prg	p_miw,%00000000000000011000000000000000,0
	prg	p_mm,%00000000110001110000000100000000,0
	prg	p_adx,%00000000000000110000001100000000,0
	prg	p_cpm,%00000000111000001000000000000000,0
	prg	p_rmw,%00000000101100000000000000000000,0
	prg	p_ind,%00000010000000001011110000000000,0
	prg	p_stk,%00000000000000110000000010000000,$8000
	prg	p_jmp,%00000000000000110000000100000000,$8000
	prg	p_mvp,%00000000111000000000000000000000,0
	prg	p_fpr,%00000000111111110000000000000000,0
	prg	p_fpd,%00000000111000110000000011100000,0
	prg	p_fpw,%00000000000000001111111111100000,0
	prg	p_fcr,%00000000100000010000000011000000,0
	prg	p_fpi,%00000000000000001100000100000000,0
	prg	p_mvs,%00000000100000001000000000000000,$2000
	prg	p_mul,%00000000110100010000000010000000,0
	prg	p_ao,%00000000100000001000000000000000,0
	prg	p_exg,%00000000110000001000000000000000,0
t_x080:	prg	p_mv2,%00000000110000000000000011000000,0
	dc.l	0

p	macro
	cnop	0,4
\1:
	endm
e	macro
	trap	#0
\1_e:
	endm

	p	p_mml				; MOVEM.L, load, (An)+
	movem.l	(a0)+,d0-d7
	e	p_mml
	p	p_mmw				; MOVEM.W, load, over the end of a line, An, then a store
	movem.w	(a1)+,d1-d4/a2-a5
	move.w	d1,(BUF+12).l
	e	p_mmw
	p	p_mms				; MOVEM.L, store, -(An)
	movem.l	d1-d7/a1,-(a0)
	e	p_mms
	p	p_mmb				; the base is in the list
	movem.l	(a0),d0/a0-a2
	move.l	d0,(a3)
	e	p_mmb
	p	p_mmi				; ... and the index
	movem.l	4(a0,d3.l),d2-d3/a0
	e	p_mmi
	p	p_mmj				; ... of a memory indirect address
	movem.l	([16,a1]),d2/a1-a2
	lea	(BUF+64).l,a1
	movem.l	([16,a1],d0.l*4,4),d0-d2
	e	p_mmj
	p	p_mmo				; odd addresses
	movem.l	d1-d5,(a5)
	e	p_mmo
	p	p_mm7				; the stack pointer, over the end of 64 bytes
	subq.l	#8,a7
	subq.l	#3,a7
	movem.l	(a7)+,d0/d2/d4/a0/a2/a4
	movem.l	d0/d2,-(a7)
	e	p_mm7
	p	p_m16				; MOVE16: every register form
	move16	(a0)+,(a1)+
	move16	(BUF+16).l,(a0)
	move16	(a1)+,(BUF+48).l
	e	p_m16
	p	p_c2y				; CAS2 that writes both
	move.l	#$3FFF0000,d0
	move.l	#$C3D2E1F0,d1
	cas2.l	d0:d1,d2:d3,(a0):(a1)
	e	p_c2y
	p	p_c2n				; ... and does not
	move.l	#$3FFF0000,d0
	cas2.l	d0:d1,d2:d3,(a0):(a1)
	e	p_c2n
	p	p_c2w
	move.w	#$3FFF,d0
	move.w	#$C3D2,d1
	cas2.w	d0:d1,d2:d3,(a0):(a1)
	e	p_c2w
	p	p_cas				; CAS, TAS
	move.l	#$3FFF0000,d0
	cas.l	d0,d1,(a0)+
	cas.b	d0,d4,(a0)
	tas	(a1)+
	cas.w	d0,d4,(a2)
	e	p_cas
	p	p_bfr				; bit fields of five bytes, read
	bfextu	(a0){d0:32},d1
	bfffo	2(a0){7:31},d2
	bfexts	4(a0){d3:28},d4
	e	p_bfr
	p	p_bfw				; ... and written
	bfins	d1,(a5){d0:32}
	bfchg	4(a4){3:30}
	bfset	(BUF+27).l{5:28}
	bfclr	(BUF+20).l{1:6}
	e	p_bfw
	p	p_mis				; misaligned, over the end of 16 and of 64 bytes
	move.l	(BUF+14).l,d0
	move.l	d1,(BUF+46).l
	move.l	d1,(BUF+62).l
	move.w	(BUF+63).l,d2
	move.l	d2,(BUF+109).l
	move.w	d4,(BUF+125).l
	add.l	d1,(BUF+25).l
	e	p_mis
	p	p_miw				; ... a word over the end of 64 bytes, the frame at the first of them
	move.w	d1,(BUF+63).l
	move.l	(BUF+61).l,d3
	e	p_miw
	p	p_mm				; memory to memory
	move.l	(a0)+,-(a1)
	move.w	(a0)+,(a1)+
	move.b	-(a2),(a1)+
	move.l	-6(a0),-(a0)
	move.l	-(a1),-(a1)
	e	p_mm
	p	p_adx				; two operands from memory: the first register was stepped by an uop before
	addx.l	-(a1),-(a2)
	abcd	-(a1),-(a2)
	unpk	-(a1),-(a2),#$1234
	subx.b	-(a1),-(a2)
	e	p_adx
	p	p_cpm
	cmpm.l	(a0)+,(a1)+
	cmpm.w	(a0)+,(a0)+
	cmpm.b	(a0)+,(a0)+
	e	p_cpm
	p	p_rmw				; read, modify, write
	add.l	d1,(a0)+
	addq.w	#3,6(a0)
	not.b	(a0,d3.l)
	neg.w	-(a0)
	rol.w	-(a0)
	e	p_rmw
	p	p_ind				; memory indirect
	move.l	([16,a1]),d2
	move.w	([16,a1,d0.l]),d3
	move.l	([20,a1],d0.l*4,32),d4
	clr.b	([16,a1],d0.w*2,5)
	e	p_ind
	p	p_stk				; the stack
	pea	(a2)
	bsr.s	.sub
	bra.s	.on
	illegal
.sub:	rts
.on:	move.l	(a7)+,a2
	link	a2,#-4
	unlk	a2
	link.l	a0,#-$20
	move.l	a0,a7
	unlk	a0
	move.l	d1,(a2)
	e	p_stk
	p	p_jmp				; a target from memory, a return behind a taken branch
	moveq	#0,d7
	jsr	([p_jp,pc])
	bne.s	.no
	move.l	(BUF+92).l,a0
	jsr	(a0)
	bra.s	.on
.no:	illegal
	illegal
.on:	e	p_jmp
	cnop	0,4
p_jp:	dc.l	p_jt
p_jt:	addq.l	#1,d1
	move.w	d1,-(a7)
	addq.l	#2,a7
	moveq	#0,d2
	rts
	p	p_mvp				; MOVEP
	movep.l	1(a0),d1
	movep.w	d2,8(a0)
	e	p_mvp
	p	p_fpr				; the FPU reads
	fadd.x	(a0)+,fp0
	fmul.x	(a0)+,fp1
	fsub.d	(a0)+,fp2
	e	p_fpr
	p	p_fpd				; ... while earlier operations are still under way
	fdiv.x	fp3,fp1
	fmul.x	(a0),fp0		; does not need it
	fadd.x	fp1,fp2			; waits for it
	fadd.d	24(a0),fp2
	addq.l	#1,d7
	fmove.x	fp2,(a2)
	e	p_fpd
	p	p_fpw				; ... and writes
	fmove.x	fp1,(a1)+
	fmovem.x	fp0/fp3,(a1)
	fmove.d	fp2,24(a1)
	fmove.l	fpsr,-(a1)
	e	p_fpw
	p	p_fcr				; FPCR and FPSR (T080), written once and beside the pipeline
	moveq	#$30,d0
	move.l	d0,(a2)
	fmove.l	(a2)+,fpcr
	fadd.x	fp0,fp2
	fmove.l	fpcr,-(a1)
	fdiv.x	fp1,fp0
	fmove.l	fpsr,(a2)+
	fmove.l	(a0)+,fpsr
	fmove.l	#0,fpcr
	fadd.x	fp0,fp1
	e	p_fcr
	p	p_fpi				; FMOVE to an integer (T080): the pipeline has made it when the store fails
	fadd.x	fp0,fp1
	fmove.l	fp1,(a1)+
	fmove.w	fp2,(a1)+
	fmove.b	fp3,(a1)+
	fmove.l	fp0,d1
	fmove.w	fp2,-(a2)
	fmove.l	fpsr,d2
	e	p_fpi
	p	p_mvs				; MOVES
	moveq	#1,d0
	movec	d0,sfc
	movec	d0,dfc
	moves.l	(a0)+,d1
	moves.w	d1,(a1)+
	moves.b	(a1)+,a2
	e	p_mvs
	p	p_mul				; units that wait for memory
	muls.w	(a0)+,d1
	mulu.l	(a0)+,d2:d4
	divu.l	6(a0),d5
	cmp2.b	(BUF+60).l,d5
	cmp2.w	(a2),d2
	e	p_mul
	p	p_ao				; the loaded register is the one that steps
	move.l	(a0)+,a0
	move.w	(a1)+,a1
	e	p_ao
	p	p_exg				; EXG on both sides of loads and stores, for their data and addresses
	lea	32(a0),a1
	exg	a0,a1
	move.l	(a0),d0
	exg	d0,d1
	move.l	d0,(a1)
	exg	d2,a1
	exg	d2,a1
	move.l	4(a1),d3
	exg	d3,d1
	move.l	d1,(a0)
	exg	d1,a0
	exg	a0,a1
	e	p_exg

	p	p_mv2				; MOVE2 (68080)
	dc.w	$0E92,$A40B		; move2.l (a2),a2:a3
	dc.w	$0E98,$1402		; move2.l (a0)+,d1:d2
	e	p_mv2
