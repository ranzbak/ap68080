; FPU stores over a line's end that wait in EX for their conversion: written by tb/tools/gen_fpx.py
W	equ	16
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
	begin	CB
	jmp	(go).l
	org	$40000			; (the bench has registers at $F000)
go:	lea	(big).l,a5
	fmove.x	(a5),fp0
	fmove.d	#3.14159265,fp1
	fmove.s	#1.5,fp2
	fmove.l	#-123456,fp3
	lea	($203117D).l,a0
	lea	($2031180).l,a1
	lea	($2031140).l,a2
	move.l	#$CB91CE37,(-64,a1)
	move.l	#$B0C11FDE,(-4,a1)
	move.l	#$F1446BEA,(0,a1)
	move.l	#$D76D4330,(4,a1)
	move.l	#$BD69FE29,(8,a1)
	move.l	#$A6EB8C9E,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l0:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b0
	dbra	d2,.l0
	cpusha	dc
	cinva	dc
	lea	($203117D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m0:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b0
	dbra	d2,.m0
	bra.s	.o0
.b0:	move.l	#0,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o0:
	lea	($20318F8).l,a0
	lea	($2031900).l,a1
	lea	($20318C0).l,a2
	move.l	#$617959CE,(-64,a1)
	move.l	#$8B33E968,(-4,a1)
	move.l	#$1A1AFE87,(0,a1)
	move.l	#$92EDCF45,(4,a1)
	move.l	#$3FD42359,(8,a1)
	move.l	#$035B7399,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l1:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b1
	dbra	d2,.l1
	cpusha	dc
	cinva	dc
	lea	($20318F8).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m1:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b1
	dbra	d2,.m1
	bra.s	.o1
.b1:	move.l	#1,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o1:
	lea	($20309F6).l,a0
	lea	($2030A00).l,a1
	lea	($20309C0).l,a2
	move.l	#$206F5C66,(-64,a1)
	move.l	#$21DA8978,(-4,a1)
	move.l	#$00745130,(0,a1)
	move.l	#$F8EB18B9,(4,a1)
	move.l	#$DF1461AA,(8,a1)
	move.l	#$015C33B2,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l2:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b2
	dbra	d2,.l2
	cpusha	dc
	cinva	dc
	lea	($20309F6).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m2:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b2
	dbra	d2,.m2
	bra.s	.o2
.b2:	move.l	#2,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o2:
	lea	($203153E).l,a0
	lea	($2031540).l,a1
	lea	($2031500).l,a2
	move.l	#$2E81D66D,(-64,a1)
	move.l	#$F0E3CD97,(-4,a1)
	move.l	#$F7F35634,(0,a1)
	move.l	#$B0CDE917,(4,a1)
	move.l	#$3266AA3B,(8,a1)
	move.l	#$F770C226,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l3:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b3
	dbra	d2,.l3
	cpusha	dc
	cinva	dc
	lea	($203153E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m3:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b3
	dbra	d2,.m3
	bra.s	.o3
.b3:	move.l	#3,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o3:
	lea	($203053D).l,a0
	lea	($2030540).l,a1
	lea	($2030500).l,a2
	move.l	#$D1412584,(-64,a1)
	move.l	#$9A656AAF,(-4,a1)
	move.l	#$960D5A8F,(0,a1)
	move.l	#$00DDB74D,(4,a1)
	move.l	#$98921396,(8,a1)
	move.l	#$AD8D194A,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	move.w	d3,(20,a1)
	move.b	(-1,a1),d3
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l4:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b4
	dbra	d2,.l4
	cpusha	dc
	cinva	dc
	lea	($203053D).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m4:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b4
	dbra	d2,.m4
	bra.s	.o4
.b4:	move.l	#4,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o4:
	lea	($2031F3D).l,a0
	lea	($2031F40).l,a1
	lea	($2031F00).l,a2
	move.l	#$0E979CF3,(-64,a1)
	move.l	#$419521FE,(-4,a1)
	move.l	#$F9A01FE8,(0,a1)
	move.l	#$F06313FF,(4,a1)
	move.l	#$05DA8467,(8,a1)
	move.l	#$F3001CEE,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.s	fp1,(a0)
	nop
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l5:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b5
	dbra	d2,.l5
	cpusha	dc
	cinva	dc
	lea	($2031F3D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m5:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b5
	dbra	d2,.m5
	bra.s	.o5
.b5:	move.l	#5,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o5:
	lea	($20301BE).l,a0
	lea	($20301C0).l,a1
	lea	($2030180).l,a2
	move.l	#$B52FA53C,(-64,a1)
	move.l	#$2E50BD4E,(-4,a1)
	move.l	#$9FABA827,(0,a1)
	move.l	#$F486AB73,(4,a1)
	move.l	#$F453324E,(8,a1)
	move.l	#$324F3E81,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l6:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b6
	dbra	d2,.l6
	cpusha	dc
	cinva	dc
	lea	($20301BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m6:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b6
	dbra	d2,.m6
	bra.s	.o6
.b6:	move.l	#6,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o6:
	lea	($20322BD).l,a0
	lea	($20322C0).l,a1
	lea	($2032280).l,a2
	move.l	#$1BA95A54,(-64,a1)
	move.l	#$96FABB7B,(-4,a1)
	move.l	#$BF9703C0,(0,a1)
	move.l	#$C7EEC61B,(4,a1)
	move.l	#$CC170C31,(8,a1)
	move.l	#$5E0730B3,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l7:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b7
	dbra	d2,.l7
	cpusha	dc
	cinva	dc
	lea	($20322BD).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m7:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b7
	dbra	d2,.m7
	bra.s	.o7
.b7:	move.l	#7,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o7:
	lea	($203183F).l,a0
	lea	($2031840).l,a1
	lea	($2031800).l,a2
	move.l	#$4692BA03,(-64,a1)
	move.l	#$EC983704,(-4,a1)
	move.l	#$B3DE08F9,(0,a1)
	move.l	#$8B8E8F4E,(4,a1)
	move.l	#$17921E6C,(8,a1)
	move.l	#$4FFCBF42,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l8:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b8
	dbra	d2,.l8
	cpusha	dc
	cinva	dc
	lea	($203183F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m8:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b8
	dbra	d2,.m8
	bra.s	.o8
.b8:	move.l	#8,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o8:
	lea	($2032F3F).l,a0
	lea	($2032F40).l,a1
	lea	($2032F00).l,a2
	move.l	#$FC985000,(-64,a1)
	move.l	#$99C4258B,(-4,a1)
	move.l	#$8895787F,(0,a1)
	move.l	#$EC717F15,(4,a1)
	move.l	#$67E84707,(8,a1)
	move.l	#$0825C7CC,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	nop
	move.b	(-1,a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l9:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b9
	dbra	d2,.l9
	cpusha	dc
	cinva	dc
	lea	($2032F3F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m9:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b9
	dbra	d2,.m9
	bra.s	.o9
.b9:	move.l	#9,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o9:
	lea	($20329FF).l,a0
	lea	($2032A00).l,a1
	lea	($20329C0).l,a2
	move.l	#$558D2ADB,(-64,a1)
	move.l	#$D6A34D3E,(-4,a1)
	move.l	#$3501E088,(0,a1)
	move.l	#$216D27A2,(4,a1)
	move.l	#$FB368220,(8,a1)
	move.l	#$BB4E5C11,(60,a1)
	nop
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l10:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b10
	dbra	d2,.l10
	cpusha	dc
	cinva	dc
	lea	($20329FF).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m10:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b10
	dbra	d2,.m10
	bra.s	.o10
.b10:	move.l	#10,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o10:
	lea	($2031CFA).l,a0
	lea	($2031D00).l,a1
	lea	($2031CC0).l,a2
	move.l	#$0F0B9752,(-64,a1)
	move.l	#$D8407B1A,(-4,a1)
	move.l	#$6BAF71D7,(0,a1)
	move.l	#$4B78DC3D,(4,a1)
	move.l	#$2425D75A,(8,a1)
	move.l	#$7401F5CE,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l11:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b11
	dbra	d2,.l11
	cpusha	dc
	cinva	dc
	lea	($2031CFA).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m11:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b11
	dbra	d2,.m11
	bra.s	.o11
.b11:	move.l	#11,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o11:
	lea	($20312BE).l,a0
	lea	($20312C0).l,a1
	lea	($2031280).l,a2
	move.l	#$675EBE3B,(-64,a1)
	move.l	#$E6E053F7,(-4,a1)
	move.l	#$258170F9,(0,a1)
	move.l	#$1CD0C151,(4,a1)
	move.l	#$60831EF2,(8,a1)
	move.l	#$D2723248,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp3,(a0)
	move.b	(-1,a1),d3
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l12:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b12
	dbra	d2,.l12
	cpusha	dc
	cinva	dc
	lea	($20312BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m12:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b12
	dbra	d2,.m12
	bra.s	.o12
.b12:	move.l	#12,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o12:
	lea	($203207B).l,a0
	lea	($2032080).l,a1
	lea	($2032040).l,a2
	move.l	#$1027E5D3,(-64,a1)
	move.l	#$C938C68D,(-4,a1)
	move.l	#$CB8F1137,(0,a1)
	move.l	#$C65FB8A2,(4,a1)
	move.l	#$5B0F13B0,(8,a1)
	move.l	#$B1D117B7,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l13:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b13
	dbra	d2,.l13
	cpusha	dc
	cinva	dc
	lea	($203207B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m13:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b13
	dbra	d2,.m13
	bra.s	.o13
.b13:	move.l	#13,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o13:
	lea	($2032D3A).l,a0
	lea	($2032D40).l,a1
	lea	($2032D00).l,a2
	move.l	#$F4F6717C,(-64,a1)
	move.l	#$F20F678D,(-4,a1)
	move.l	#$570F0CBE,(0,a1)
	move.l	#$A6523995,(4,a1)
	move.l	#$2DBBF762,(8,a1)
	move.l	#$94A6300C,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	nop
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l14:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b14
	dbra	d2,.l14
	cpusha	dc
	cinva	dc
	lea	($2032D3A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m14:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b14
	dbra	d2,.m14
	bra.s	.o14
.b14:	move.l	#14,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o14:
	lea	($203213A).l,a0
	lea	($2032140).l,a1
	lea	($2032100).l,a2
	move.l	#$590EF594,(-64,a1)
	move.l	#$461CB6E0,(-4,a1)
	move.l	#$A4E15158,(0,a1)
	move.l	#$58780D0A,(4,a1)
	move.l	#$BCE240C6,(8,a1)
	move.l	#$F000FEB0,(60,a1)
	nop
	tst.l	(a1)
	fmove.d	fp2,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l15:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b15
	dbra	d2,.l15
	cpusha	dc
	cinva	dc
	lea	($203213A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m15:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b15
	dbra	d2,.m15
	bra.s	.o15
.b15:	move.l	#15,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o15:
	lea	($203223E).l,a0
	lea	($2032240).l,a1
	lea	($2032200).l,a2
	move.l	#$32DAEF9F,(-64,a1)
	move.l	#$D62CBF25,(-4,a1)
	move.l	#$5CADED41,(0,a1)
	move.l	#$EFF83F04,(4,a1)
	move.l	#$DA963A45,(8,a1)
	move.l	#$7A2C54A0,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.d	fp1,(a0)
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l16:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b16
	dbra	d2,.l16
	cpusha	dc
	cinva	dc
	lea	($203223E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m16:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b16
	dbra	d2,.m16
	bra.s	.o16
.b16:	move.l	#16,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o16:
	lea	($203263D).l,a0
	lea	($2032640).l,a1
	lea	($2032600).l,a2
	move.l	#$4D7B8661,(-64,a1)
	move.l	#$9FAD3BF4,(-4,a1)
	move.l	#$8D9F0711,(0,a1)
	move.l	#$C6530CC3,(4,a1)
	move.l	#$DDFC1C08,(8,a1)
	move.l	#$A309B1A6,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l17:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b17
	dbra	d2,.l17
	cpusha	dc
	cinva	dc
	lea	($203263D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m17:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b17
	dbra	d2,.m17
	bra.s	.o17
.b17:	move.l	#17,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o17:
	lea	($2030CBF).l,a0
	lea	($2030CC0).l,a1
	lea	($2030C80).l,a2
	move.l	#$A1806108,(-64,a1)
	move.l	#$B7ED25DA,(-4,a1)
	move.l	#$0AB772DC,(0,a1)
	move.l	#$FC893150,(4,a1)
	move.l	#$78B9D3D6,(8,a1)
	move.l	#$FAD18C6A,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l18:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b18
	dbra	d2,.l18
	cpusha	dc
	cinva	dc
	lea	($2030CBF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m18:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b18
	dbra	d2,.m18
	bra.s	.o18
.b18:	move.l	#18,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o18:
	lea	($2030D7D).l,a0
	lea	($2030D80).l,a1
	lea	($2030D40).l,a2
	move.l	#$6A5D89BD,(-64,a1)
	move.l	#$771FE0AC,(-4,a1)
	move.l	#$59E1ADC4,(0,a1)
	move.l	#$615B43F3,(4,a1)
	move.l	#$A99B2C28,(8,a1)
	move.l	#$9C9E8752,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l19:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b19
	dbra	d2,.l19
	cpusha	dc
	cinva	dc
	lea	($2030D7D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m19:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b19
	dbra	d2,.m19
	bra.s	.o19
.b19:	move.l	#19,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o19:
	lea	($2031AFD).l,a0
	lea	($2031B00).l,a1
	lea	($2031AC0).l,a2
	move.l	#$DDCC78DE,(-64,a1)
	move.l	#$1D7584AD,(-4,a1)
	move.l	#$B058D2EE,(0,a1)
	move.l	#$D4D4AB0B,(4,a1)
	move.l	#$8C181EA8,(8,a1)
	move.l	#$5FB693A6,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	move.w	d3,(20,a1)
	move.l	(-2,a1),d4
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l20:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b20
	dbra	d2,.l20
	cpusha	dc
	cinva	dc
	lea	($2031AFD).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m20:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b20
	dbra	d2,.m20
	bra.s	.o20
.b20:	move.l	#20,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o20:
	lea	($20317B9).l,a0
	lea	($20317C0).l,a1
	lea	($2031780).l,a2
	move.l	#$6B4A4399,(-64,a1)
	move.l	#$68C422A7,(-4,a1)
	move.l	#$D0201A41,(0,a1)
	move.l	#$905D11DD,(4,a1)
	move.l	#$A46D8BD9,(8,a1)
	move.l	#$89D3A4B7,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l21:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b21
	dbra	d2,.l21
	cpusha	dc
	cinva	dc
	lea	($20317B9).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m21:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b21
	dbra	d2,.m21
	bra.s	.o21
.b21:	move.l	#21,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o21:
	lea	($20327FE).l,a0
	lea	($2032800).l,a1
	lea	($20327C0).l,a2
	move.l	#$D23C6940,(-64,a1)
	move.l	#$E4BA40D5,(-4,a1)
	move.l	#$A962740F,(0,a1)
	move.l	#$003E181A,(4,a1)
	move.l	#$61C12C05,(8,a1)
	move.l	#$1BA0895D,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.l	(-2,a1),d4
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l22:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b22
	dbra	d2,.l22
	cpusha	dc
	cinva	dc
	lea	($20327FE).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m22:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b22
	dbra	d2,.m22
	bra.s	.o22
.b22:	move.l	#22,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o22:
	lea	($2031CBF).l,a0
	lea	($2031CC0).l,a1
	lea	($2031C80).l,a2
	move.l	#$4A9F6396,(-64,a1)
	move.l	#$7AC56992,(-4,a1)
	move.l	#$F8F2C944,(0,a1)
	move.l	#$B5530D8E,(4,a1)
	move.l	#$61394C10,(8,a1)
	move.l	#$6246B759,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.s	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l23:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b23
	dbra	d2,.l23
	cpusha	dc
	cinva	dc
	lea	($2031CBF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m23:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b23
	dbra	d2,.m23
	bra.s	.o23
.b23:	move.l	#23,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o23:
	lea	($203027E).l,a0
	lea	($2030280).l,a1
	lea	($2030240).l,a2
	move.l	#$7DE3A31C,(-64,a1)
	move.l	#$EDF6A199,(-4,a1)
	move.l	#$49516704,(0,a1)
	move.l	#$24AEBF16,(4,a1)
	move.l	#$7A18755F,(8,a1)
	move.l	#$06161D01,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp2,(a0)
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l24:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b24
	dbra	d2,.l24
	cpusha	dc
	cinva	dc
	lea	($203027E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m24:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b24
	dbra	d2,.m24
	bra.s	.o24
.b24:	move.l	#24,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o24:
	lea	($2031A3F).l,a0
	lea	($2031A40).l,a1
	lea	($2031A00).l,a2
	move.l	#$88562827,(-64,a1)
	move.l	#$8F70D465,(-4,a1)
	move.l	#$4616F203,(0,a1)
	move.l	#$3E5429DF,(4,a1)
	move.l	#$EF6CBFC5,(8,a1)
	move.l	#$796A48A1,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l25:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b25
	dbra	d2,.l25
	cpusha	dc
	cinva	dc
	lea	($2031A3F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m25:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b25
	dbra	d2,.m25
	bra.s	.o25
.b25:	move.l	#25,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o25:
	lea	($20327FE).l,a0
	lea	($2032800).l,a1
	lea	($20327C0).l,a2
	move.l	#$0423E5E2,(-64,a1)
	move.l	#$C2A97CE2,(-4,a1)
	move.l	#$2043A7E2,(0,a1)
	move.l	#$4CFA0116,(4,a1)
	move.l	#$4847EC0E,(8,a1)
	move.l	#$889351CD,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.w	d3,(20,a1)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l26:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b26
	dbra	d2,.l26
	cpusha	dc
	cinva	dc
	lea	($20327FE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m26:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b26
	dbra	d2,.m26
	bra.s	.o26
.b26:	move.l	#26,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o26:
	lea	($20330BF).l,a0
	lea	($20330C0).l,a1
	lea	($2033080).l,a2
	move.l	#$00B9DEAF,(-64,a1)
	move.l	#$409ECA59,(-4,a1)
	move.l	#$8DA05D44,(0,a1)
	move.l	#$74A319DC,(4,a1)
	move.l	#$AF8C30A0,(8,a1)
	move.l	#$EAA48AED,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l27:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b27
	dbra	d2,.l27
	cpusha	dc
	cinva	dc
	lea	($20330BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m27:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b27
	dbra	d2,.m27
	bra.s	.o27
.b27:	move.l	#27,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o27:
	lea	($2032D3D).l,a0
	lea	($2032D40).l,a1
	lea	($2032D00).l,a2
	move.l	#$DBD34BEC,(-64,a1)
	move.l	#$E9662CA3,(-4,a1)
	move.l	#$D758E8C7,(0,a1)
	move.l	#$62AE5E51,(4,a1)
	move.l	#$79C8C490,(8,a1)
	move.l	#$64514F42,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l28:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b28
	dbra	d2,.l28
	cpusha	dc
	cinva	dc
	lea	($2032D3D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m28:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b28
	dbra	d2,.m28
	bra.s	.o28
.b28:	move.l	#28,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o28:
	lea	($2031CBF).l,a0
	lea	($2031CC0).l,a1
	lea	($2031C80).l,a2
	move.l	#$E922098F,(-64,a1)
	move.l	#$4F9A7669,(-4,a1)
	move.l	#$2486F35E,(0,a1)
	move.l	#$2A5AE45F,(4,a1)
	move.l	#$7A793FBE,(8,a1)
	move.l	#$B1FAC644,(60,a1)
	nop
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l29:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b29
	dbra	d2,.l29
	cpusha	dc
	cinva	dc
	lea	($2031CBF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m29:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b29
	dbra	d2,.m29
	bra.s	.o29
.b29:	move.l	#29,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o29:
	lea	($203043F).l,a0
	lea	($2030440).l,a1
	lea	($2030400).l,a2
	move.l	#$4467893C,(-64,a1)
	move.l	#$D1D0E536,(-4,a1)
	move.l	#$15CF6AF5,(0,a1)
	move.l	#$CAB0294C,(4,a1)
	move.l	#$101B5DFD,(8,a1)
	move.l	#$A9E1C814,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l30:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b30
	dbra	d2,.l30
	cpusha	dc
	cinva	dc
	lea	($203043F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m30:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b30
	dbra	d2,.m30
	bra.s	.o30
.b30:	move.l	#30,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o30:
	lea	($20308FE).l,a0
	lea	($2030900).l,a1
	lea	($20308C0).l,a2
	move.l	#$9D53827C,(-64,a1)
	move.l	#$A54F0C36,(-4,a1)
	move.l	#$D3089014,(0,a1)
	move.l	#$F3C6544C,(4,a1)
	move.l	#$1C74B6BF,(8,a1)
	move.l	#$B662B035,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l31:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b31
	dbra	d2,.l31
	cpusha	dc
	cinva	dc
	lea	($20308FE).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m31:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b31
	dbra	d2,.m31
	bra.s	.o31
.b31:	move.l	#31,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o31:
	lea	($2030CFE).l,a0
	lea	($2030D00).l,a1
	lea	($2030CC0).l,a2
	move.l	#$1135D98C,(-64,a1)
	move.l	#$9F55EFF4,(-4,a1)
	move.l	#$369043D5,(0,a1)
	move.l	#$0B26EFFF,(4,a1)
	move.l	#$8E35F901,(8,a1)
	move.l	#$1BB3F5BD,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l32:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b32
	dbra	d2,.l32
	cpusha	dc
	cinva	dc
	lea	($2030CFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m32:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b32
	dbra	d2,.m32
	bra.s	.o32
.b32:	move.l	#32,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o32:
	lea	($2031ABF).l,a0
	lea	($2031AC0).l,a1
	lea	($2031A80).l,a2
	move.l	#$6E81F549,(-64,a1)
	move.l	#$1768774C,(-4,a1)
	move.l	#$5087A27E,(0,a1)
	move.l	#$AF7B6245,(4,a1)
	move.l	#$99A7DCD1,(8,a1)
	move.l	#$7D4C2FE8,(60,a1)
	nop
	tst.l	(a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l33:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b33
	dbra	d2,.l33
	cpusha	dc
	cinva	dc
	lea	($2031ABF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m33:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b33
	dbra	d2,.m33
	bra.s	.o33
.b33:	move.l	#33,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o33:
	lea	($20313FF).l,a0
	lea	($2031400).l,a1
	lea	($20313C0).l,a2
	move.l	#$E911738D,(-64,a1)
	move.l	#$F12501D9,(-4,a1)
	move.l	#$8E0D53F3,(0,a1)
	move.l	#$8CC52C86,(4,a1)
	move.l	#$9EF1D978,(8,a1)
	move.l	#$3878A081,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l34:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b34
	dbra	d2,.l34
	cpusha	dc
	cinva	dc
	lea	($20313FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m34:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b34
	dbra	d2,.m34
	bra.s	.o34
.b34:	move.l	#34,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o34:
	lea	($203103A).l,a0
	lea	($2031040).l,a1
	lea	($2031000).l,a2
	move.l	#$BC9BD675,(-64,a1)
	move.l	#$638F301D,(-4,a1)
	move.l	#$2DE7F0F5,(0,a1)
	move.l	#$21953251,(4,a1)
	move.l	#$B69A9650,(8,a1)
	move.l	#$04C8F393,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l35:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b35
	dbra	d2,.l35
	cpusha	dc
	cinva	dc
	lea	($203103A).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m35:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b35
	dbra	d2,.m35
	bra.s	.o35
.b35:	move.l	#35,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o35:
	lea	($203273E).l,a0
	lea	($2032740).l,a1
	lea	($2032700).l,a2
	move.l	#$63CD591A,(-64,a1)
	move.l	#$E07E43D1,(-4,a1)
	move.l	#$766F4868,(0,a1)
	move.l	#$7AFFF23A,(4,a1)
	move.l	#$F69ADD7A,(8,a1)
	move.l	#$52C2E316,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l36:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b36
	dbra	d2,.l36
	cpusha	dc
	cinva	dc
	lea	($203273E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m36:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b36
	dbra	d2,.m36
	bra.s	.o36
.b36:	move.l	#36,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o36:
	lea	($2031C75).l,a0
	lea	($2031C80).l,a1
	lea	($2031C40).l,a2
	move.l	#$BFE647A7,(-64,a1)
	move.l	#$1DB745E7,(-4,a1)
	move.l	#$15726AE7,(0,a1)
	move.l	#$F902B366,(4,a1)
	move.l	#$E9520CA2,(8,a1)
	move.l	#$AA418D7D,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l37:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b37
	dbra	d2,.l37
	cpusha	dc
	cinva	dc
	lea	($2031C75).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m37:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b37
	dbra	d2,.m37
	bra.s	.o37
.b37:	move.l	#37,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o37:
	lea	($203167B).l,a0
	lea	($2031680).l,a1
	lea	($2031640).l,a2
	move.l	#$CBC9602B,(-64,a1)
	move.l	#$62C060BC,(-4,a1)
	move.l	#$60CDB5D6,(0,a1)
	move.l	#$22ECC67E,(4,a1)
	move.l	#$B90457D5,(8,a1)
	move.l	#$D4C300E7,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l38:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b38
	dbra	d2,.l38
	cpusha	dc
	cinva	dc
	lea	($203167B).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m38:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b38
	dbra	d2,.m38
	bra.s	.o38
.b38:	move.l	#38,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o38:
	lea	($20326F6).l,a0
	lea	($2032700).l,a1
	lea	($20326C0).l,a2
	move.l	#$BD7B20AA,(-64,a1)
	move.l	#$2E37975C,(-4,a1)
	move.l	#$65402308,(0,a1)
	move.l	#$103336B2,(4,a1)
	move.l	#$18D4E90D,(8,a1)
	move.l	#$097F87CF,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l39:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b39
	dbra	d2,.l39
	cpusha	dc
	cinva	dc
	lea	($20326F6).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m39:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b39
	dbra	d2,.m39
	bra.s	.o39
.b39:	move.l	#39,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o39:
	lea	($2031C78).l,a0
	lea	($2031C80).l,a1
	lea	($2031C40).l,a2
	move.l	#$E3C86AE4,(-64,a1)
	move.l	#$EF4253AF,(-4,a1)
	move.l	#$9E954868,(0,a1)
	move.l	#$EBF56F64,(4,a1)
	move.l	#$6DBBAB09,(8,a1)
	move.l	#$52C1114E,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l40:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b40
	dbra	d2,.l40
	cpusha	dc
	cinva	dc
	lea	($2031C78).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m40:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b40
	dbra	d2,.m40
	bra.s	.o40
.b40:	move.l	#40,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o40:
	lea	($20319B9).l,a0
	lea	($20319C0).l,a1
	lea	($2031980).l,a2
	move.l	#$26F0F010,(-64,a1)
	move.l	#$8D540165,(-4,a1)
	move.l	#$410A8AAB,(0,a1)
	move.l	#$1C387B1F,(4,a1)
	move.l	#$4705C2D9,(8,a1)
	move.l	#$D1845C1A,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l41:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b41
	dbra	d2,.l41
	cpusha	dc
	cinva	dc
	lea	($20319B9).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m41:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b41
	dbra	d2,.m41
	bra.s	.o41
.b41:	move.l	#41,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o41:
	lea	($203313D).l,a0
	lea	($2033140).l,a1
	lea	($2033100).l,a2
	move.l	#$F01CF87E,(-64,a1)
	move.l	#$0F13A784,(-4,a1)
	move.l	#$B00E0A92,(0,a1)
	move.l	#$0590EA6E,(4,a1)
	move.l	#$AC7F0EBA,(8,a1)
	move.l	#$74E78E85,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.d	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l42:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b42
	dbra	d2,.l42
	cpusha	dc
	cinva	dc
	lea	($203313D).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m42:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b42
	dbra	d2,.m42
	bra.s	.o42
.b42:	move.l	#42,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o42:
	lea	($2032C3F).l,a0
	lea	($2032C40).l,a1
	lea	($2032C00).l,a2
	move.l	#$08958FDC,(-64,a1)
	move.l	#$337634D6,(-4,a1)
	move.l	#$B6FD96EB,(0,a1)
	move.l	#$0661D563,(4,a1)
	move.l	#$9320DAF7,(8,a1)
	move.l	#$3B003E6D,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.s	fp1,(a0)
	move.w	d3,(20,a1)
	move.b	(-1,a1),d3
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l43:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b43
	dbra	d2,.l43
	cpusha	dc
	cinva	dc
	lea	($2032C3F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m43:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b43
	dbra	d2,.m43
	bra.s	.o43
.b43:	move.l	#43,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o43:
	lea	($203183E).l,a0
	lea	($2031840).l,a1
	lea	($2031800).l,a2
	move.l	#$BB7B239D,(-64,a1)
	move.l	#$FE5DE21E,(-4,a1)
	move.l	#$B7CA27C3,(0,a1)
	move.l	#$77D15690,(4,a1)
	move.l	#$29D18400,(8,a1)
	move.l	#$C69D944E,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l44:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b44
	dbra	d2,.l44
	cpusha	dc
	cinva	dc
	lea	($203183E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m44:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b44
	dbra	d2,.m44
	bra.s	.o44
.b44:	move.l	#44,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o44:
	lea	($2031EBF).l,a0
	lea	($2031EC0).l,a1
	lea	($2031E80).l,a2
	move.l	#$C77DCCF4,(-64,a1)
	move.l	#$AE6B7660,(-4,a1)
	move.l	#$6900D2A5,(0,a1)
	move.l	#$2B753913,(4,a1)
	move.l	#$0B81BBC0,(8,a1)
	move.l	#$08845C34,(60,a1)
	nop
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l45:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b45
	dbra	d2,.l45
	cpusha	dc
	cinva	dc
	lea	($2031EBF).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m45:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b45
	dbra	d2,.m45
	bra.s	.o45
.b45:	move.l	#45,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o45:
	lea	($20305BF).l,a0
	lea	($20305C0).l,a1
	lea	($2030580).l,a2
	move.l	#$1789D0F0,(-64,a1)
	move.l	#$EF8C68AE,(-4,a1)
	move.l	#$78A4D2C9,(0,a1)
	move.l	#$0DC35004,(4,a1)
	move.l	#$AECB6137,(8,a1)
	move.l	#$3E53A1AB,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l46:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b46
	dbra	d2,.l46
	cpusha	dc
	cinva	dc
	lea	($20305BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m46:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b46
	dbra	d2,.m46
	bra.s	.o46
.b46:	move.l	#46,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o46:
	lea	($20329FF).l,a0
	lea	($2032A00).l,a1
	lea	($20329C0).l,a2
	move.l	#$F33C17DE,(-64,a1)
	move.l	#$F8BC6540,(-4,a1)
	move.l	#$31CA918B,(0,a1)
	move.l	#$2DEC451D,(4,a1)
	move.l	#$B21B5B05,(8,a1)
	move.l	#$82358598,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp0,(a0)
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l47:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b47
	dbra	d2,.l47
	cpusha	dc
	cinva	dc
	lea	($20329FF).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m47:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b47
	dbra	d2,.m47
	bra.s	.o47
.b47:	move.l	#47,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o47:
	lea	($20323BD).l,a0
	lea	($20323C0).l,a1
	lea	($2032380).l,a2
	move.l	#$DB55125E,(-64,a1)
	move.l	#$BAEA9318,(-4,a1)
	move.l	#$36E38ED3,(0,a1)
	move.l	#$9FFC9C03,(4,a1)
	move.l	#$0474DE4E,(8,a1)
	move.l	#$70F33D90,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp0,(a0)
	move.b	(-1,a1),d3
	move.l	(a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l48:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b48
	dbra	d2,.l48
	cpusha	dc
	cinva	dc
	lea	($20323BD).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m48:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b48
	dbra	d2,.m48
	bra.s	.o48
.b48:	move.l	#48,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o48:
	lea	($2032D3C).l,a0
	lea	($2032D40).l,a1
	lea	($2032D00).l,a2
	move.l	#$8DF16B71,(-64,a1)
	move.l	#$1D9DA6D2,(-4,a1)
	move.l	#$2382ED24,(0,a1)
	move.l	#$4FCCB885,(4,a1)
	move.l	#$7BB47F94,(8,a1)
	move.l	#$166F39D9,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l49:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b49
	dbra	d2,.l49
	cpusha	dc
	cinva	dc
	lea	($2032D3C).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m49:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b49
	dbra	d2,.m49
	bra.s	.o49
.b49:	move.l	#49,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o49:
	lea	($20310BD).l,a0
	lea	($20310C0).l,a1
	lea	($2031080).l,a2
	move.l	#$CC7EC116,(-64,a1)
	move.l	#$6DBC037B,(-4,a1)
	move.l	#$F7BFC066,(0,a1)
	move.l	#$93B5250F,(4,a1)
	move.l	#$AA928F72,(8,a1)
	move.l	#$3ED1A553,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l50:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b50
	dbra	d2,.l50
	cpusha	dc
	cinva	dc
	lea	($20310BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m50:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b50
	dbra	d2,.m50
	bra.s	.o50
.b50:	move.l	#50,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o50:
	lea	($20318FF).l,a0
	lea	($2031900).l,a1
	lea	($20318C0).l,a2
	move.l	#$6BAAFF8E,(-64,a1)
	move.l	#$C4FB2176,(-4,a1)
	move.l	#$505DAEAF,(0,a1)
	move.l	#$613ECB00,(4,a1)
	move.l	#$C097DC2B,(8,a1)
	move.l	#$C4EE5AC4,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp0,(a0)
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l51:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b51
	dbra	d2,.l51
	cpusha	dc
	cinva	dc
	lea	($20318FF).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m51:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b51
	dbra	d2,.m51
	bra.s	.o51
.b51:	move.l	#51,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o51:
	lea	($20302FE).l,a0
	lea	($2030300).l,a1
	lea	($20302C0).l,a2
	move.l	#$D119D988,(-64,a1)
	move.l	#$B004F8FA,(-4,a1)
	move.l	#$A7CC21FA,(0,a1)
	move.l	#$C805EA60,(4,a1)
	move.l	#$F46B73A3,(8,a1)
	move.l	#$04CA738F,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l52:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b52
	dbra	d2,.l52
	cpusha	dc
	cinva	dc
	lea	($20302FE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m52:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b52
	dbra	d2,.m52
	bra.s	.o52
.b52:	move.l	#52,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o52:
	lea	($20315BE).l,a0
	lea	($20315C0).l,a1
	lea	($2031580).l,a2
	move.l	#$2B5B5B9B,(-64,a1)
	move.l	#$23281166,(-4,a1)
	move.l	#$43393AF7,(0,a1)
	move.l	#$7F6A81AB,(4,a1)
	move.l	#$AD078F03,(8,a1)
	move.l	#$52BE237B,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l53:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b53
	dbra	d2,.l53
	cpusha	dc
	cinva	dc
	lea	($20315BE).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m53:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b53
	dbra	d2,.m53
	bra.s	.o53
.b53:	move.l	#53,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o53:
	lea	($20308FF).l,a0
	lea	($2030900).l,a1
	lea	($20308C0).l,a2
	move.l	#$D393CB56,(-64,a1)
	move.l	#$5B6E138F,(-4,a1)
	move.l	#$6F9AC07C,(0,a1)
	move.l	#$DC1BBB58,(4,a1)
	move.l	#$42174CE5,(8,a1)
	move.l	#$F30010A5,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l54:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b54
	dbra	d2,.l54
	cpusha	dc
	cinva	dc
	lea	($20308FF).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m54:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b54
	dbra	d2,.m54
	bra.s	.o54
.b54:	move.l	#54,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o54:
	lea	($20317FF).l,a0
	lea	($2031800).l,a1
	lea	($20317C0).l,a2
	move.l	#$959C8352,(-64,a1)
	move.l	#$9E84879D,(-4,a1)
	move.l	#$D3B13A5E,(0,a1)
	move.l	#$29C52A30,(4,a1)
	move.l	#$BA11BCD6,(8,a1)
	move.l	#$FBA1BCB4,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.d	fp1,(a0)
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l55:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b55
	dbra	d2,.l55
	cpusha	dc
	cinva	dc
	lea	($20317FF).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m55:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b55
	dbra	d2,.m55
	bra.s	.o55
.b55:	move.l	#55,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o55:
	lea	($2031CFE).l,a0
	lea	($2031D00).l,a1
	lea	($2031CC0).l,a2
	move.l	#$555F4213,(-64,a1)
	move.l	#$512BD129,(-4,a1)
	move.l	#$7221EA95,(0,a1)
	move.l	#$EA3CE349,(4,a1)
	move.l	#$3A715E61,(8,a1)
	move.l	#$7603E85F,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l56:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b56
	dbra	d2,.l56
	cpusha	dc
	cinva	dc
	lea	($2031CFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m56:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b56
	dbra	d2,.m56
	bra.s	.o56
.b56:	move.l	#56,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o56:
	lea	($2031F7E).l,a0
	lea	($2031F80).l,a1
	lea	($2031F40).l,a2
	move.l	#$1A831BB1,(-64,a1)
	move.l	#$207B235B,(-4,a1)
	move.l	#$D07344CC,(0,a1)
	move.l	#$D9BADE75,(4,a1)
	move.l	#$6B618D75,(8,a1)
	move.l	#$AF7CCEF6,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l57:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b57
	dbra	d2,.l57
	cpusha	dc
	cinva	dc
	lea	($2031F7E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m57:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b57
	dbra	d2,.m57
	bra.s	.o57
.b57:	move.l	#57,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o57:
	lea	($2032E3E).l,a0
	lea	($2032E40).l,a1
	lea	($2032E00).l,a2
	move.l	#$76D527C1,(-64,a1)
	move.l	#$3732DBDF,(-4,a1)
	move.l	#$338A27A0,(0,a1)
	move.l	#$46EC672E,(4,a1)
	move.l	#$D25B636F,(8,a1)
	move.l	#$337EFCB1,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.s	fp3,(a0)
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l58:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b58
	dbra	d2,.l58
	cpusha	dc
	cinva	dc
	lea	($2032E3E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m58:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b58
	dbra	d2,.m58
	bra.s	.o58
.b58:	move.l	#58,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o58:
	lea	($20317B9).l,a0
	lea	($20317C0).l,a1
	lea	($2031780).l,a2
	move.l	#$D071784B,(-64,a1)
	move.l	#$FB7FEA77,(-4,a1)
	move.l	#$A9C36A37,(0,a1)
	move.l	#$D717FF34,(4,a1)
	move.l	#$E88E0E07,(8,a1)
	move.l	#$D98EBB9B,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l59:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b59
	dbra	d2,.l59
	cpusha	dc
	cinva	dc
	lea	($20317B9).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m59:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b59
	dbra	d2,.m59
	bra.s	.o59
.b59:	move.l	#59,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o59:
	lea	($203197F).l,a0
	lea	($2031980).l,a1
	lea	($2031940).l,a2
	move.l	#$2B68069C,(-64,a1)
	move.l	#$65A136E7,(-4,a1)
	move.l	#$1945B7ED,(0,a1)
	move.l	#$C0EC7F3C,(4,a1)
	move.l	#$B7BAA5EE,(8,a1)
	move.l	#$480CF6F1,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.l	(-2,a1),d4
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l60:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b60
	dbra	d2,.l60
	cpusha	dc
	cinva	dc
	lea	($203197F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m60:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b60
	dbra	d2,.m60
	bra.s	.o60
.b60:	move.l	#60,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o60:
	lea	($20306FF).l,a0
	lea	($2030700).l,a1
	lea	($20306C0).l,a2
	move.l	#$B04CA530,(-64,a1)
	move.l	#$0294BE10,(-4,a1)
	move.l	#$1A817CE4,(0,a1)
	move.l	#$8301A34D,(4,a1)
	move.l	#$9AF70B6A,(8,a1)
	move.l	#$963072A7,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l61:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b61
	dbra	d2,.l61
	cpusha	dc
	cinva	dc
	lea	($20306FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m61:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b61
	dbra	d2,.m61
	bra.s	.o61
.b61:	move.l	#61,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o61:
	lea	($20314FD).l,a0
	lea	($2031500).l,a1
	lea	($20314C0).l,a2
	move.l	#$804DB86B,(-64,a1)
	move.l	#$79E1DB20,(-4,a1)
	move.l	#$8BB00BEF,(0,a1)
	move.l	#$B40E8BE1,(4,a1)
	move.l	#$B0CBD8F5,(8,a1)
	move.l	#$662BB95C,(60,a1)
	nop
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	move.l	(a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l62:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b62
	dbra	d2,.l62
	cpusha	dc
	cinva	dc
	lea	($20314FD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m62:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b62
	dbra	d2,.m62
	bra.s	.o62
.b62:	move.l	#62,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o62:
	lea	($2030A7E).l,a0
	lea	($2030A80).l,a1
	lea	($2030A40).l,a2
	move.l	#$F553D66F,(-64,a1)
	move.l	#$97F346C3,(-4,a1)
	move.l	#$05290C66,(0,a1)
	move.l	#$ADF133AE,(4,a1)
	move.l	#$C51C24A8,(8,a1)
	move.l	#$85AF703A,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l63:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b63
	dbra	d2,.l63
	cpusha	dc
	cinva	dc
	lea	($2030A7E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m63:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b63
	dbra	d2,.m63
	bra.s	.o63
.b63:	move.l	#63,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o63:
	lea	($20331BD).l,a0
	lea	($20331C0).l,a1
	lea	($2033180).l,a2
	move.l	#$4E89F41A,(-64,a1)
	move.l	#$F7F7D1D8,(-4,a1)
	move.l	#$EDDF602C,(0,a1)
	move.l	#$03B3A739,(4,a1)
	move.l	#$464C1FBF,(8,a1)
	move.l	#$EDE019A2,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l64:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b64
	dbra	d2,.l64
	cpusha	dc
	cinva	dc
	lea	($20331BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m64:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b64
	dbra	d2,.m64
	bra.s	.o64
.b64:	move.l	#64,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o64:
	lea	($203307F).l,a0
	lea	($2033080).l,a1
	lea	($2033040).l,a2
	move.l	#$8445D4C1,(-64,a1)
	move.l	#$17894BD8,(-4,a1)
	move.l	#$E568D379,(0,a1)
	move.l	#$1EFE323C,(4,a1)
	move.l	#$3D34B769,(8,a1)
	move.l	#$578A9AFD,(60,a1)
	nop
	tst.l	(a1)
	fmove.w	fp2,(a0)
	move.b	(-1,a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l65:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b65
	dbra	d2,.l65
	cpusha	dc
	cinva	dc
	lea	($203307F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m65:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b65
	dbra	d2,.m65
	bra.s	.o65
.b65:	move.l	#65,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o65:
	lea	($20322FF).l,a0
	lea	($2032300).l,a1
	lea	($20322C0).l,a2
	move.l	#$62FC6DF4,(-64,a1)
	move.l	#$52FFDF39,(-4,a1)
	move.l	#$1BE12BF5,(0,a1)
	move.l	#$D7D6B811,(4,a1)
	move.l	#$B0545546,(8,a1)
	move.l	#$E3A807ED,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l66:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b66
	dbra	d2,.l66
	cpusha	dc
	cinva	dc
	lea	($20322FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m66:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b66
	dbra	d2,.m66
	bra.s	.o66
.b66:	move.l	#66,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o66:
	lea	($20313FB).l,a0
	lea	($2031400).l,a1
	lea	($20313C0).l,a2
	move.l	#$CC138D27,(-64,a1)
	move.l	#$9F46C9B1,(-4,a1)
	move.l	#$13F3B25A,(0,a1)
	move.l	#$E5B2E215,(4,a1)
	move.l	#$F3532FB7,(8,a1)
	move.l	#$2ADC2863,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l67:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b67
	dbra	d2,.l67
	cpusha	dc
	cinva	dc
	lea	($20313FB).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m67:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b67
	dbra	d2,.m67
	bra.s	.o67
.b67:	move.l	#67,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o67:
	lea	($203253D).l,a0
	lea	($2032540).l,a1
	lea	($2032500).l,a2
	move.l	#$6AB69D51,(-64,a1)
	move.l	#$3B13411C,(-4,a1)
	move.l	#$6CE68987,(0,a1)
	move.l	#$7BB54B7E,(4,a1)
	move.l	#$875D73BA,(8,a1)
	move.l	#$98A211A2,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l68:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b68
	dbra	d2,.l68
	cpusha	dc
	cinva	dc
	lea	($203253D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m68:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b68
	dbra	d2,.m68
	bra.s	.o68
.b68:	move.l	#68,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o68:
	lea	($20302FF).l,a0
	lea	($2030300).l,a1
	lea	($20302C0).l,a2
	move.l	#$4BB01A07,(-64,a1)
	move.l	#$9004EE95,(-4,a1)
	move.l	#$8E157487,(0,a1)
	move.l	#$9A7B9315,(4,a1)
	move.l	#$90396F27,(8,a1)
	move.l	#$2F129C45,(60,a1)
	nop
	tst.l	(a1)
	fmove.s	fp0,(a0)
	move.w	d3,(20,a1)
	move.l	(a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l69:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b69
	dbra	d2,.l69
	cpusha	dc
	cinva	dc
	lea	($20302FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m69:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b69
	dbra	d2,.m69
	bra.s	.o69
.b69:	move.l	#69,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o69:
	lea	($203203D).l,a0
	lea	($2032040).l,a1
	lea	($2032000).l,a2
	move.l	#$5185B247,(-64,a1)
	move.l	#$3079F9A6,(-4,a1)
	move.l	#$D9AFB9DC,(0,a1)
	move.l	#$77CE16C4,(4,a1)
	move.l	#$A52A9A8E,(8,a1)
	move.l	#$6256500A,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l70:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b70
	dbra	d2,.l70
	cpusha	dc
	cinva	dc
	lea	($203203D).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m70:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b70
	dbra	d2,.m70
	bra.s	.o70
.b70:	move.l	#70,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o70:
	lea	($2030D75).l,a0
	lea	($2030D80).l,a1
	lea	($2030D40).l,a2
	move.l	#$1C91E49D,(-64,a1)
	move.l	#$17C3B2AF,(-4,a1)
	move.l	#$55F2CB98,(0,a1)
	move.l	#$26E69E70,(4,a1)
	move.l	#$5E212208,(8,a1)
	move.l	#$9DA09F0C,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l71:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b71
	dbra	d2,.l71
	cpusha	dc
	cinva	dc
	lea	($2030D75).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m71:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b71
	dbra	d2,.m71
	bra.s	.o71
.b71:	move.l	#71,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o71:
	lea	($203243F).l,a0
	lea	($2032440).l,a1
	lea	($2032400).l,a2
	move.l	#$1A567C25,(-64,a1)
	move.l	#$D06F6439,(-4,a1)
	move.l	#$1080489F,(0,a1)
	move.l	#$320BE6F1,(4,a1)
	move.l	#$34D7D284,(8,a1)
	move.l	#$52FD37EA,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l72:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b72
	dbra	d2,.l72
	cpusha	dc
	cinva	dc
	lea	($203243F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m72:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b72
	dbra	d2,.m72
	bra.s	.o72
.b72:	move.l	#72,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o72:
	lea	($2031AF7).l,a0
	lea	($2031B00).l,a1
	lea	($2031AC0).l,a2
	move.l	#$600BEC54,(-64,a1)
	move.l	#$01704A6B,(-4,a1)
	move.l	#$1E17AC01,(0,a1)
	move.l	#$FAF8A581,(4,a1)
	move.l	#$98DA9997,(8,a1)
	move.l	#$F64C11E7,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l73:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b73
	dbra	d2,.l73
	cpusha	dc
	cinva	dc
	lea	($2031AF7).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m73:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b73
	dbra	d2,.m73
	bra.s	.o73
.b73:	move.l	#73,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o73:
	lea	($20331BD).l,a0
	lea	($20331C0).l,a1
	lea	($2033180).l,a2
	move.l	#$040D85C6,(-64,a1)
	move.l	#$1DE9B546,(-4,a1)
	move.l	#$CF3E76B0,(0,a1)
	move.l	#$7AA0A361,(4,a1)
	move.l	#$FFC24E07,(8,a1)
	move.l	#$5AA8DFB5,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp2,(a0)
	move.l	(a1),d3
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l74:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b74
	dbra	d2,.l74
	cpusha	dc
	cinva	dc
	lea	($20331BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m74:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b74
	dbra	d2,.m74
	bra.s	.o74
.b74:	move.l	#74,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o74:
	lea	($203083E).l,a0
	lea	($2030840).l,a1
	lea	($2030800).l,a2
	move.l	#$5642204B,(-64,a1)
	move.l	#$F16D3226,(-4,a1)
	move.l	#$D9176B4B,(0,a1)
	move.l	#$1030CF78,(4,a1)
	move.l	#$84ED29CF,(8,a1)
	move.l	#$6EB13038,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l75:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b75
	dbra	d2,.l75
	cpusha	dc
	cinva	dc
	lea	($203083E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m75:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b75
	dbra	d2,.m75
	bra.s	.o75
.b75:	move.l	#75,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o75:
	lea	($203073B).l,a0
	lea	($2030740).l,a1
	lea	($2030700).l,a2
	move.l	#$6EB4D104,(-64,a1)
	move.l	#$FC117648,(-4,a1)
	move.l	#$2E0EACE7,(0,a1)
	move.l	#$8A968CA6,(4,a1)
	move.l	#$D805C43F,(8,a1)
	move.l	#$62E3AE86,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l76:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b76
	dbra	d2,.l76
	cpusha	dc
	cinva	dc
	lea	($203073B).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m76:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b76
	dbra	d2,.m76
	bra.s	.o76
.b76:	move.l	#76,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o76:
	lea	($203183F).l,a0
	lea	($2031840).l,a1
	lea	($2031800).l,a2
	move.l	#$4037F2E9,(-64,a1)
	move.l	#$8FF4DBE4,(-4,a1)
	move.l	#$754E9EE5,(0,a1)
	move.l	#$F4EECADF,(4,a1)
	move.l	#$6200599D,(8,a1)
	move.l	#$DE3F1FCB,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	move.l	(a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l77:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b77
	dbra	d2,.l77
	cpusha	dc
	cinva	dc
	lea	($203183F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m77:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b77
	dbra	d2,.m77
	bra.s	.o77
.b77:	move.l	#77,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o77:
	lea	($203223F).l,a0
	lea	($2032240).l,a1
	lea	($2032200).l,a2
	move.l	#$992D296F,(-64,a1)
	move.l	#$F46ABE22,(-4,a1)
	move.l	#$D6D46FE3,(0,a1)
	move.l	#$AFE385C7,(4,a1)
	move.l	#$786933C3,(8,a1)
	move.l	#$82000AD1,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l78:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b78
	dbra	d2,.l78
	cpusha	dc
	cinva	dc
	lea	($203223F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m78:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b78
	dbra	d2,.m78
	bra.s	.o78
.b78:	move.l	#78,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o78:
	lea	($2032A7F).l,a0
	lea	($2032A80).l,a1
	lea	($2032A40).l,a2
	move.l	#$061905FA,(-64,a1)
	move.l	#$6BF00CDF,(-4,a1)
	move.l	#$C501DEC1,(0,a1)
	move.l	#$B927B94F,(4,a1)
	move.l	#$69CB1B18,(8,a1)
	move.l	#$CFFE4C85,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l79:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b79
	dbra	d2,.l79
	cpusha	dc
	cinva	dc
	lea	($2032A7F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m79:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b79
	dbra	d2,.m79
	bra.s	.o79
.b79:	move.l	#79,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o79:
	lea	($2030A7D).l,a0
	lea	($2030A80).l,a1
	lea	($2030A40).l,a2
	move.l	#$6C110513,(-64,a1)
	move.l	#$D58EA187,(-4,a1)
	move.l	#$F8DAC455,(0,a1)
	move.l	#$13A43EA9,(4,a1)
	move.l	#$FE82163B,(8,a1)
	move.l	#$5E977ED7,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l80:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b80
	dbra	d2,.l80
	cpusha	dc
	cinva	dc
	lea	($2030A7D).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m80:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b80
	dbra	d2,.m80
	bra.s	.o80
.b80:	move.l	#80,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o80:
	lea	($2032BB5).l,a0
	lea	($2032BC0).l,a1
	lea	($2032B80).l,a2
	move.l	#$C4EEC4E6,(-64,a1)
	move.l	#$2B524E31,(-4,a1)
	move.l	#$C20EF69A,(0,a1)
	move.l	#$75298E3E,(4,a1)
	move.l	#$13B09D70,(8,a1)
	move.l	#$12EB90A3,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	move.l	(a1),d3
	nop
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l81:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b81
	dbra	d2,.l81
	cpusha	dc
	cinva	dc
	lea	($2032BB5).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m81:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b81
	dbra	d2,.m81
	bra.s	.o81
.b81:	move.l	#81,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o81:
	lea	($203277C).l,a0
	lea	($2032780).l,a1
	lea	($2032740).l,a2
	move.l	#$77D91E6B,(-64,a1)
	move.l	#$3C8EF45E,(-4,a1)
	move.l	#$13C760E4,(0,a1)
	move.l	#$EB90E81F,(4,a1)
	move.l	#$5D656194,(8,a1)
	move.l	#$F004452B,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l82:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b82
	dbra	d2,.l82
	cpusha	dc
	cinva	dc
	lea	($203277C).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m82:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b82
	dbra	d2,.m82
	bra.s	.o82
.b82:	move.l	#82,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o82:
	lea	($20318FF).l,a0
	lea	($2031900).l,a1
	lea	($20318C0).l,a2
	move.l	#$26E815DD,(-64,a1)
	move.l	#$4B35741D,(-4,a1)
	move.l	#$84B0A927,(0,a1)
	move.l	#$E57339CB,(4,a1)
	move.l	#$F997F844,(8,a1)
	move.l	#$E4742D65,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l83:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b83
	dbra	d2,.l83
	cpusha	dc
	cinva	dc
	lea	($20318FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m83:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b83
	dbra	d2,.m83
	bra.s	.o83
.b83:	move.l	#83,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o83:
	lea	($2031FBB).l,a0
	lea	($2031FC0).l,a1
	lea	($2031F80).l,a2
	move.l	#$F7422F47,(-64,a1)
	move.l	#$DEEC3AA3,(-4,a1)
	move.l	#$3DACA445,(0,a1)
	move.l	#$F70BC0C6,(4,a1)
	move.l	#$91946A1D,(8,a1)
	move.l	#$23F5A857,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l84:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b84
	dbra	d2,.l84
	cpusha	dc
	cinva	dc
	lea	($2031FBB).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m84:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b84
	dbra	d2,.m84
	bra.s	.o84
.b84:	move.l	#84,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o84:
	lea	($2032BBD).l,a0
	lea	($2032BC0).l,a1
	lea	($2032B80).l,a2
	move.l	#$021587D9,(-64,a1)
	move.l	#$03E51CD3,(-4,a1)
	move.l	#$C568DA75,(0,a1)
	move.l	#$361938F6,(4,a1)
	move.l	#$6B39F5A8,(8,a1)
	move.l	#$3B800E10,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.b	(-1,a1),d3
	move.l	(a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l85:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b85
	dbra	d2,.l85
	cpusha	dc
	cinva	dc
	lea	($2032BBD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m85:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b85
	dbra	d2,.m85
	bra.s	.o85
.b85:	move.l	#85,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o85:
	lea	($20319BF).l,a0
	lea	($20319C0).l,a1
	lea	($2031980).l,a2
	move.l	#$8EC94575,(-64,a1)
	move.l	#$4C38F981,(-4,a1)
	move.l	#$708873E7,(0,a1)
	move.l	#$7334BFED,(4,a1)
	move.l	#$1A402800,(8,a1)
	move.l	#$A7A604EE,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l86:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b86
	dbra	d2,.l86
	cpusha	dc
	cinva	dc
	lea	($20319BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m86:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b86
	dbra	d2,.m86
	bra.s	.o86
.b86:	move.l	#86,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o86:
	lea	($203193E).l,a0
	lea	($2031940).l,a1
	lea	($2031900).l,a2
	move.l	#$974396FE,(-64,a1)
	move.l	#$EE90654E,(-4,a1)
	move.l	#$AEB0BE7D,(0,a1)
	move.l	#$13CF4CEE,(4,a1)
	move.l	#$A508AD48,(8,a1)
	move.l	#$72DF94D7,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	move.w	d3,(20,a1)
	move.l	(-2,a1),d4
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l87:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b87
	dbra	d2,.l87
	cpusha	dc
	cinva	dc
	lea	($203193E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m87:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b87
	dbra	d2,.m87
	bra.s	.o87
.b87:	move.l	#87,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o87:
	lea	($2031B3E).l,a0
	lea	($2031B40).l,a1
	lea	($2031B00).l,a2
	move.l	#$59D8E351,(-64,a1)
	move.l	#$102B4A8F,(-4,a1)
	move.l	#$7E8962C8,(0,a1)
	move.l	#$00FB0917,(4,a1)
	move.l	#$90E00355,(8,a1)
	move.l	#$909089AE,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l88:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b88
	dbra	d2,.l88
	cpusha	dc
	cinva	dc
	lea	($2031B3E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m88:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b88
	dbra	d2,.m88
	bra.s	.o88
.b88:	move.l	#88,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o88:
	lea	($2030A3D).l,a0
	lea	($2030A40).l,a1
	lea	($2030A00).l,a2
	move.l	#$4367C393,(-64,a1)
	move.l	#$D0AC8D48,(-4,a1)
	move.l	#$46971A3D,(0,a1)
	move.l	#$7BE47079,(4,a1)
	move.l	#$C8A001BB,(8,a1)
	move.l	#$24D32721,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.d	fp2,(a0)
	move.b	(-1,a1),d3
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l89:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b89
	dbra	d2,.l89
	cpusha	dc
	cinva	dc
	lea	($2030A3D).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m89:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b89
	dbra	d2,.m89
	bra.s	.o89
.b89:	move.l	#89,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o89:
	lea	($20310BF).l,a0
	lea	($20310C0).l,a1
	lea	($2031080).l,a2
	move.l	#$EA4859F4,(-64,a1)
	move.l	#$E5B44C76,(-4,a1)
	move.l	#$D61B263E,(0,a1)
	move.l	#$2D4B5FAD,(4,a1)
	move.l	#$98084B47,(8,a1)
	move.l	#$232639FC,(60,a1)
	nop
	tst.l	(a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l90:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b90
	dbra	d2,.l90
	cpusha	dc
	cinva	dc
	lea	($20310BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m90:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b90
	dbra	d2,.m90
	bra.s	.o90
.b90:	move.l	#90,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o90:
	lea	($20303FD).l,a0
	lea	($2030400).l,a1
	lea	($20303C0).l,a2
	move.l	#$AC8C92DB,(-64,a1)
	move.l	#$DF0EBE0A,(-4,a1)
	move.l	#$A64BB19F,(0,a1)
	move.l	#$0A2E3792,(4,a1)
	move.l	#$06A809A0,(8,a1)
	move.l	#$96BF3646,(60,a1)
	nop
	tst.l	(a1)
	fmove.s	fp3,(a0)
	move.l	(-2,a1),d4
	move.b	(-1,a1),d3
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l91:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b91
	dbra	d2,.l91
	cpusha	dc
	cinva	dc
	lea	($20303FD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m91:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b91
	dbra	d2,.m91
	bra.s	.o91
.b91:	move.l	#91,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o91:
	lea	($2032DBF).l,a0
	lea	($2032DC0).l,a1
	lea	($2032D80).l,a2
	move.l	#$B81DCA84,(-64,a1)
	move.l	#$AF1DCC3B,(-4,a1)
	move.l	#$97799891,(0,a1)
	move.l	#$17C21CDB,(4,a1)
	move.l	#$0AE39273,(8,a1)
	move.l	#$111C13B6,(60,a1)
	nop
	tst.l	(a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l92:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b92
	dbra	d2,.l92
	cpusha	dc
	cinva	dc
	lea	($2032DBF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m92:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b92
	dbra	d2,.m92
	bra.s	.o92
.b92:	move.l	#92,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o92:
	lea	($2032CBF).l,a0
	lea	($2032CC0).l,a1
	lea	($2032C80).l,a2
	move.l	#$67B70CF5,(-64,a1)
	move.l	#$C126DC84,(-4,a1)
	move.l	#$4E287273,(0,a1)
	move.l	#$42370021,(4,a1)
	move.l	#$7413FC85,(8,a1)
	move.l	#$4C73D7AF,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.w	fp2,(a0)
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l93:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b93
	dbra	d2,.l93
	cpusha	dc
	cinva	dc
	lea	($2032CBF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m93:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b93
	dbra	d2,.m93
	bra.s	.o93
.b93:	move.l	#93,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o93:
	lea	($2030AFD).l,a0
	lea	($2030B00).l,a1
	lea	($2030AC0).l,a2
	move.l	#$F182A828,(-64,a1)
	move.l	#$436B87AC,(-4,a1)
	move.l	#$508B65D6,(0,a1)
	move.l	#$F25FC1C8,(4,a1)
	move.l	#$9C995769,(8,a1)
	move.l	#$348B0DCD,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	nop
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l94:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b94
	dbra	d2,.l94
	cpusha	dc
	cinva	dc
	lea	($2030AFD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m94:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b94
	dbra	d2,.m94
	bra.s	.o94
.b94:	move.l	#94,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o94:
	lea	($203223D).l,a0
	lea	($2032240).l,a1
	lea	($2032200).l,a2
	move.l	#$2CC03EFB,(-64,a1)
	move.l	#$32597331,(-4,a1)
	move.l	#$2388E649,(0,a1)
	move.l	#$EA44A1D6,(4,a1)
	move.l	#$7DBFA7E6,(8,a1)
	move.l	#$2B77E4AA,(60,a1)
	nop
	tst.l	(a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l95:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b95
	dbra	d2,.l95
	cpusha	dc
	cinva	dc
	lea	($203223D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m95:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b95
	dbra	d2,.m95
	bra.s	.o95
.b95:	move.l	#95,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o95:
	lea	($203123D).l,a0
	lea	($2031240).l,a1
	lea	($2031200).l,a2
	move.l	#$80AC87D1,(-64,a1)
	move.l	#$893ED296,(-4,a1)
	move.l	#$F36FDCA2,(0,a1)
	move.l	#$E672846D,(4,a1)
	move.l	#$377A370B,(8,a1)
	move.l	#$8E283F40,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.s	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l96:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b96
	dbra	d2,.l96
	cpusha	dc
	cinva	dc
	lea	($203123D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m96:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b96
	dbra	d2,.m96
	bra.s	.o96
.b96:	move.l	#96,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o96:
	lea	($20307FF).l,a0
	lea	($2030800).l,a1
	lea	($20307C0).l,a2
	move.l	#$6CE7582E,(-64,a1)
	move.l	#$5B89B9D8,(-4,a1)
	move.l	#$D894FD40,(0,a1)
	move.l	#$E3C2730C,(4,a1)
	move.l	#$842935D0,(8,a1)
	move.l	#$43BCAA3D,(60,a1)
	nop
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l97:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b97
	dbra	d2,.l97
	cpusha	dc
	cinva	dc
	lea	($20307FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m97:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b97
	dbra	d2,.m97
	bra.s	.o97
.b97:	move.l	#97,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o97:
	lea	($203083F).l,a0
	lea	($2030840).l,a1
	lea	($2030800).l,a2
	move.l	#$1A5B2E96,(-64,a1)
	move.l	#$DEE89585,(-4,a1)
	move.l	#$A1CD14B2,(0,a1)
	move.l	#$48D9644D,(4,a1)
	move.l	#$D8269F8C,(8,a1)
	move.l	#$C17BAAAF,(60,a1)
	nop
	tst.l	(a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l98:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b98
	dbra	d2,.l98
	cpusha	dc
	cinva	dc
	lea	($203083F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m98:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b98
	dbra	d2,.m98
	bra.s	.o98
.b98:	move.l	#98,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o98:
	lea	($203167F).l,a0
	lea	($2031680).l,a1
	lea	($2031640).l,a2
	move.l	#$688989CE,(-64,a1)
	move.l	#$DB983B14,(-4,a1)
	move.l	#$544DCBF8,(0,a1)
	move.l	#$E1EA02A8,(4,a1)
	move.l	#$188E9969,(8,a1)
	move.l	#$4FDA9D77,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l99:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b99
	dbra	d2,.l99
	cpusha	dc
	cinva	dc
	lea	($203167F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m99:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b99
	dbra	d2,.m99
	bra.s	.o99
.b99:	move.l	#99,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o99:
	lea	($203147E).l,a0
	lea	($2031480).l,a1
	lea	($2031440).l,a2
	move.l	#$0A14C3DE,(-64,a1)
	move.l	#$F1837889,(-4,a1)
	move.l	#$1831E63B,(0,a1)
	move.l	#$CA60AF69,(4,a1)
	move.l	#$BCBB0E66,(8,a1)
	move.l	#$E576BE4B,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.l	(a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l100:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b100
	dbra	d2,.l100
	cpusha	dc
	cinva	dc
	lea	($203147E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m100:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b100
	dbra	d2,.m100
	bra.s	.o100
.b100:	move.l	#100,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o100:
	lea	($20323BE).l,a0
	lea	($20323C0).l,a1
	lea	($2032380).l,a2
	move.l	#$AE7F6633,(-64,a1)
	move.l	#$82F601FB,(-4,a1)
	move.l	#$52C37AD5,(0,a1)
	move.l	#$EEE496F1,(4,a1)
	move.l	#$5CB77A95,(8,a1)
	move.l	#$F22BBB06,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l101:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b101
	dbra	d2,.l101
	cpusha	dc
	cinva	dc
	lea	($20323BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m101:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b101
	dbra	d2,.m101
	bra.s	.o101
.b101:	move.l	#101,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o101:
	lea	($203237F).l,a0
	lea	($2032380).l,a1
	lea	($2032340).l,a2
	move.l	#$A79A36D6,(-64,a1)
	move.l	#$FCBACB1F,(-4,a1)
	move.l	#$A9ED8669,(0,a1)
	move.l	#$8AF007F0,(4,a1)
	move.l	#$616D9976,(8,a1)
	move.l	#$6FFE7379,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l102:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b102
	dbra	d2,.l102
	cpusha	dc
	cinva	dc
	lea	($203237F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m102:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b102
	dbra	d2,.m102
	bra.s	.o102
.b102:	move.l	#102,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o102:
	lea	($20321FD).l,a0
	lea	($2032200).l,a1
	lea	($20321C0).l,a2
	move.l	#$A80104A5,(-64,a1)
	move.l	#$A2444ADE,(-4,a1)
	move.l	#$2E4C83B2,(0,a1)
	move.l	#$EB31F2D8,(4,a1)
	move.l	#$31222B97,(8,a1)
	move.l	#$53601E0C,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l103:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b103
	dbra	d2,.l103
	cpusha	dc
	cinva	dc
	lea	($20321FD).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m103:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b103
	dbra	d2,.m103
	bra.s	.o103
.b103:	move.l	#103,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o103:
	lea	($203247D).l,a0
	lea	($2032480).l,a1
	lea	($2032440).l,a2
	move.l	#$48BD449F,(-64,a1)
	move.l	#$2A803477,(-4,a1)
	move.l	#$BE81558F,(0,a1)
	move.l	#$A0E9FEB9,(4,a1)
	move.l	#$41989C6C,(8,a1)
	move.l	#$74E961A5,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp2,(a0)
	move.b	(-1,a1),d3
	nop
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l104:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b104
	dbra	d2,.l104
	cpusha	dc
	cinva	dc
	lea	($203247D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m104:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b104
	dbra	d2,.m104
	bra.s	.o104
.b104:	move.l	#104,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o104:
	lea	($2032FBF).l,a0
	lea	($2032FC0).l,a1
	lea	($2032F80).l,a2
	move.l	#$FF5D13C2,(-64,a1)
	move.l	#$3BE7B960,(-4,a1)
	move.l	#$222573CF,(0,a1)
	move.l	#$3FEE8565,(4,a1)
	move.l	#$2AEE8E6B,(8,a1)
	move.l	#$A4802A19,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.b	(-1,a1),d3
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l105:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b105
	dbra	d2,.l105
	cpusha	dc
	cinva	dc
	lea	($2032FBF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m105:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b105
	dbra	d2,.m105
	bra.s	.o105
.b105:	move.l	#105,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o105:
	lea	($2031436).l,a0
	lea	($2031440).l,a1
	lea	($2031400).l,a2
	move.l	#$A0B28D9E,(-64,a1)
	move.l	#$5B3475BF,(-4,a1)
	move.l	#$B29E2F2A,(0,a1)
	move.l	#$0D70134C,(4,a1)
	move.l	#$8AE23FF1,(8,a1)
	move.l	#$B8798DFA,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	nop
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l106:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b106
	dbra	d2,.l106
	cpusha	dc
	cinva	dc
	lea	($2031436).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m106:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b106
	dbra	d2,.m106
	bra.s	.o106
.b106:	move.l	#106,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o106:
	lea	($20327BE).l,a0
	lea	($20327C0).l,a1
	lea	($2032780).l,a2
	move.l	#$0ED09C3B,(-64,a1)
	move.l	#$E07F62DB,(-4,a1)
	move.l	#$49E3B4BA,(0,a1)
	move.l	#$2200D1C4,(4,a1)
	move.l	#$861FBB6C,(8,a1)
	move.l	#$6B891940,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	move.l	(a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l107:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b107
	dbra	d2,.l107
	cpusha	dc
	cinva	dc
	lea	($20327BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m107:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b107
	dbra	d2,.m107
	bra.s	.o107
.b107:	move.l	#107,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o107:
	lea	($203203D).l,a0
	lea	($2032040).l,a1
	lea	($2032000).l,a2
	move.l	#$F6ACF80C,(-64,a1)
	move.l	#$DA626D15,(-4,a1)
	move.l	#$6AE02676,(0,a1)
	move.l	#$A94D900D,(4,a1)
	move.l	#$4838A777,(8,a1)
	move.l	#$6BBA1018,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	move.l	(-2,a1),d4
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l108:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b108
	dbra	d2,.l108
	cpusha	dc
	cinva	dc
	lea	($203203D).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m108:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b108
	dbra	d2,.m108
	bra.s	.o108
.b108:	move.l	#108,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o108:
	lea	($2030B36).l,a0
	lea	($2030B40).l,a1
	lea	($2030B00).l,a2
	move.l	#$A6E706CA,(-64,a1)
	move.l	#$004F5AC9,(-4,a1)
	move.l	#$89FD9E54,(0,a1)
	move.l	#$CA72AF82,(4,a1)
	move.l	#$7B955038,(8,a1)
	move.l	#$C5816E2D,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l109:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b109
	dbra	d2,.l109
	cpusha	dc
	cinva	dc
	lea	($2030B36).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m109:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b109
	dbra	d2,.m109
	bra.s	.o109
.b109:	move.l	#109,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o109:
	lea	($2030DFF).l,a0
	lea	($2030E00).l,a1
	lea	($2030DC0).l,a2
	move.l	#$DA4690E2,(-64,a1)
	move.l	#$81DE8EB8,(-4,a1)
	move.l	#$3CF929DE,(0,a1)
	move.l	#$AA7A16A9,(4,a1)
	move.l	#$D44144CC,(8,a1)
	move.l	#$663FC056,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l110:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b110
	dbra	d2,.l110
	cpusha	dc
	cinva	dc
	lea	($2030DFF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m110:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b110
	dbra	d2,.m110
	bra.s	.o110
.b110:	move.l	#110,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o110:
	lea	($2032B3C).l,a0
	lea	($2032B40).l,a1
	lea	($2032B00).l,a2
	move.l	#$BE503805,(-64,a1)
	move.l	#$EE56AD15,(-4,a1)
	move.l	#$80F7EFD5,(0,a1)
	move.l	#$5F879CEC,(4,a1)
	move.l	#$6F53515B,(8,a1)
	move.l	#$950A3D21,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp0,(a0)
	nop
	move.l	(a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l111:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b111
	dbra	d2,.l111
	cpusha	dc
	cinva	dc
	lea	($2032B3C).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m111:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b111
	dbra	d2,.m111
	bra.s	.o111
.b111:	move.l	#111,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o111:
	lea	($20322F9).l,a0
	lea	($2032300).l,a1
	lea	($20322C0).l,a2
	move.l	#$25BF7C84,(-64,a1)
	move.l	#$6CFC5B62,(-4,a1)
	move.l	#$0E8CA9FA,(0,a1)
	move.l	#$76AA77D0,(4,a1)
	move.l	#$03B4BCE5,(8,a1)
	move.l	#$3085583B,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	nop
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l112:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b112
	dbra	d2,.l112
	cpusha	dc
	cinva	dc
	lea	($20322F9).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m112:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b112
	dbra	d2,.m112
	bra.s	.o112
.b112:	move.l	#112,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o112:
	lea	($203227F).l,a0
	lea	($2032280).l,a1
	lea	($2032240).l,a2
	move.l	#$C4EE30C8,(-64,a1)
	move.l	#$CB967A2C,(-4,a1)
	move.l	#$B2F7543C,(0,a1)
	move.l	#$C4741052,(4,a1)
	move.l	#$9CD0A699,(8,a1)
	move.l	#$9F9E12D8,(60,a1)
	nop
	fmove.d	fp0,(a0)
	move.b	(-1,a1),d3
	move.l	(a1),d3
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l113:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b113
	dbra	d2,.l113
	cpusha	dc
	cinva	dc
	lea	($203227F).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m113:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b113
	dbra	d2,.m113
	bra.s	.o113
.b113:	move.l	#113,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o113:
	lea	($2031D7F).l,a0
	lea	($2031D80).l,a1
	lea	($2031D40).l,a2
	move.l	#$B249CD6F,(-64,a1)
	move.l	#$57077871,(-4,a1)
	move.l	#$3372DF49,(0,a1)
	move.l	#$19A27E0B,(4,a1)
	move.l	#$88B9FBFB,(8,a1)
	move.l	#$5E8DE99C,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l114:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b114
	dbra	d2,.l114
	cpusha	dc
	cinva	dc
	lea	($2031D7F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m114:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b114
	dbra	d2,.m114
	bra.s	.o114
.b114:	move.l	#114,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o114:
	lea	($2030D3A).l,a0
	lea	($2030D40).l,a1
	lea	($2030D00).l,a2
	move.l	#$6435B786,(-64,a1)
	move.l	#$2A809360,(-4,a1)
	move.l	#$C5975FA8,(0,a1)
	move.l	#$F411C933,(4,a1)
	move.l	#$1D4C52B3,(8,a1)
	move.l	#$E4FCD85F,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	move.b	(-1,a1),d3
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l115:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b115
	dbra	d2,.l115
	cpusha	dc
	cinva	dc
	lea	($2030D3A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m115:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b115
	dbra	d2,.m115
	bra.s	.o115
.b115:	move.l	#115,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o115:
	lea	($20302BE).l,a0
	lea	($20302C0).l,a1
	lea	($2030280).l,a2
	move.l	#$865A7F36,(-64,a1)
	move.l	#$C485D53F,(-4,a1)
	move.l	#$338A8940,(0,a1)
	move.l	#$B1853F2D,(4,a1)
	move.l	#$B002D614,(8,a1)
	move.l	#$DC3BC1C8,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.s	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l116:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b116
	dbra	d2,.l116
	cpusha	dc
	cinva	dc
	lea	($20302BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m116:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b116
	dbra	d2,.m116
	bra.s	.o116
.b116:	move.l	#116,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o116:
	lea	($203303F).l,a0
	lea	($2033040).l,a1
	lea	($2033000).l,a2
	move.l	#$33DE93FC,(-64,a1)
	move.l	#$53D4A088,(-4,a1)
	move.l	#$9500E0EC,(0,a1)
	move.l	#$4017052B,(4,a1)
	move.l	#$B74F921F,(8,a1)
	move.l	#$AE91B268,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l117:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b117
	dbra	d2,.l117
	cpusha	dc
	cinva	dc
	lea	($203303F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m117:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b117
	dbra	d2,.m117
	bra.s	.o117
.b117:	move.l	#117,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o117:
	lea	($20327FF).l,a0
	lea	($2032800).l,a1
	lea	($20327C0).l,a2
	move.l	#$D0C01C39,(-64,a1)
	move.l	#$24D46819,(-4,a1)
	move.l	#$A095BD5D,(0,a1)
	move.l	#$49BBCB71,(4,a1)
	move.l	#$2E9F6408,(8,a1)
	move.l	#$01C358E0,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l118:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b118
	dbra	d2,.l118
	cpusha	dc
	cinva	dc
	lea	($20327FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m118:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b118
	dbra	d2,.m118
	bra.s	.o118
.b118:	move.l	#118,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o118:
	lea	($203243F).l,a0
	lea	($2032440).l,a1
	lea	($2032400).l,a2
	move.l	#$B9F6A51D,(-64,a1)
	move.l	#$ECA98A76,(-4,a1)
	move.l	#$E2B073CF,(0,a1)
	move.l	#$146FDC17,(4,a1)
	move.l	#$7CDEEF8C,(8,a1)
	move.l	#$2681FA28,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l119:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b119
	dbra	d2,.l119
	cpusha	dc
	cinva	dc
	lea	($203243F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m119:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b119
	dbra	d2,.m119
	bra.s	.o119
.b119:	move.l	#119,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o119:
	lea	($2031DFE).l,a0
	lea	($2031E00).l,a1
	lea	($2031DC0).l,a2
	move.l	#$2BB2148F,(-64,a1)
	move.l	#$64A9A8A1,(-4,a1)
	move.l	#$6D2F64EE,(0,a1)
	move.l	#$8F0A577C,(4,a1)
	move.l	#$70B96765,(8,a1)
	move.l	#$FA6368FA,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l120:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b120
	dbra	d2,.l120
	cpusha	dc
	cinva	dc
	lea	($2031DFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m120:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b120
	dbra	d2,.m120
	bra.s	.o120
.b120:	move.l	#120,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o120:
	lea	($2031FFF).l,a0
	lea	($2032000).l,a1
	lea	($2031FC0).l,a2
	move.l	#$AA48E80C,(-64,a1)
	move.l	#$A7AAC223,(-4,a1)
	move.l	#$982B4B4A,(0,a1)
	move.l	#$505A034F,(4,a1)
	move.l	#$1824D4BC,(8,a1)
	move.l	#$14BEA560,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l121:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b121
	dbra	d2,.l121
	cpusha	dc
	cinva	dc
	lea	($2031FFF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m121:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b121
	dbra	d2,.m121
	bra.s	.o121
.b121:	move.l	#121,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o121:
	lea	($203297A).l,a0
	lea	($2032980).l,a1
	lea	($2032940).l,a2
	move.l	#$ED4BD279,(-64,a1)
	move.l	#$84D55BFC,(-4,a1)
	move.l	#$E3EBDAD4,(0,a1)
	move.l	#$151F0DF3,(4,a1)
	move.l	#$C3BA7B1C,(8,a1)
	move.l	#$A4090802,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	move.w	d3,(20,a1)
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l122:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b122
	dbra	d2,.l122
	cpusha	dc
	cinva	dc
	lea	($203297A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m122:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b122
	dbra	d2,.m122
	bra.s	.o122
.b122:	move.l	#122,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o122:
	lea	($2031C3B).l,a0
	lea	($2031C40).l,a1
	lea	($2031C00).l,a2
	move.l	#$9288A6BF,(-64,a1)
	move.l	#$1234C98E,(-4,a1)
	move.l	#$F84EB2CE,(0,a1)
	move.l	#$ACA4607C,(4,a1)
	move.l	#$84444F03,(8,a1)
	move.l	#$3E594A4A,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l123:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b123
	dbra	d2,.l123
	cpusha	dc
	cinva	dc
	lea	($2031C3B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m123:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b123
	dbra	d2,.m123
	bra.s	.o123
.b123:	move.l	#123,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o123:
	lea	($203073F).l,a0
	lea	($2030740).l,a1
	lea	($2030700).l,a2
	move.l	#$A03B8122,(-64,a1)
	move.l	#$F1EE98E0,(-4,a1)
	move.l	#$6C876D2C,(0,a1)
	move.l	#$16831C72,(4,a1)
	move.l	#$FD020190,(8,a1)
	move.l	#$57AC1965,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l124:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b124
	dbra	d2,.l124
	cpusha	dc
	cinva	dc
	lea	($203073F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m124:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b124
	dbra	d2,.m124
	bra.s	.o124
.b124:	move.l	#124,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o124:
	lea	($2032CF8).l,a0
	lea	($2032D00).l,a1
	lea	($2032CC0).l,a2
	move.l	#$984D2D10,(-64,a1)
	move.l	#$3A636BEC,(-4,a1)
	move.l	#$E3B3ADEC,(0,a1)
	move.l	#$491EB3E1,(4,a1)
	move.l	#$4F3BA27A,(8,a1)
	move.l	#$43ABC360,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	move.l	(a1),d3
	move.l	(-2,a1),d4
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l125:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b125
	dbra	d2,.l125
	cpusha	dc
	cinva	dc
	lea	($2032CF8).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m125:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b125
	dbra	d2,.m125
	bra.s	.o125
.b125:	move.l	#125,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o125:
	lea	($2031DFE).l,a0
	lea	($2031E00).l,a1
	lea	($2031DC0).l,a2
	move.l	#$9D76A139,(-64,a1)
	move.l	#$BA8437FA,(-4,a1)
	move.l	#$67CE001E,(0,a1)
	move.l	#$EF2227D0,(4,a1)
	move.l	#$6D2366D0,(8,a1)
	move.l	#$1FBEF09F,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l126:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b126
	dbra	d2,.l126
	cpusha	dc
	cinva	dc
	lea	($2031DFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m126:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b126
	dbra	d2,.m126
	bra.s	.o126
.b126:	move.l	#126,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o126:
	lea	($20326FF).l,a0
	lea	($2032700).l,a1
	lea	($20326C0).l,a2
	move.l	#$02643B20,(-64,a1)
	move.l	#$722742A6,(-4,a1)
	move.l	#$24A50760,(0,a1)
	move.l	#$BBE2E3C6,(4,a1)
	move.l	#$4E29141C,(8,a1)
	move.l	#$0A9A7DCE,(60,a1)
	nop
	tst.l	(a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l127:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b127
	dbra	d2,.l127
	cpusha	dc
	cinva	dc
	lea	($20326FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m127:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b127
	dbra	d2,.m127
	bra.s	.o127
.b127:	move.l	#127,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o127:
	lea	($20313F5).l,a0
	lea	($2031400).l,a1
	lea	($20313C0).l,a2
	move.l	#$48D68B0A,(-64,a1)
	move.l	#$6E942AC3,(-4,a1)
	move.l	#$A811B92F,(0,a1)
	move.l	#$3B6085BD,(4,a1)
	move.l	#$08C330A6,(8,a1)
	move.l	#$6EF9EEF8,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp2,(a0)
	move.l	(-2,a1),d4
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l128:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b128
	dbra	d2,.l128
	cpusha	dc
	cinva	dc
	lea	($20313F5).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m128:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b128
	dbra	d2,.m128
	bra.s	.o128
.b128:	move.l	#128,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o128:
	lea	($20328BE).l,a0
	lea	($20328C0).l,a1
	lea	($2032880).l,a2
	move.l	#$2D696E95,(-64,a1)
	move.l	#$5D90744F,(-4,a1)
	move.l	#$79793CE8,(0,a1)
	move.l	#$FF2A4E1C,(4,a1)
	move.l	#$51CEA4F6,(8,a1)
	move.l	#$D976D3F9,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.l	(a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l129:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b129
	dbra	d2,.l129
	cpusha	dc
	cinva	dc
	lea	($20328BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m129:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b129
	dbra	d2,.m129
	bra.s	.o129
.b129:	move.l	#129,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o129:
	lea	($2031ABE).l,a0
	lea	($2031AC0).l,a1
	lea	($2031A80).l,a2
	move.l	#$2152E611,(-64,a1)
	move.l	#$250297BB,(-4,a1)
	move.l	#$BF5A1B65,(0,a1)
	move.l	#$CCE24985,(4,a1)
	move.l	#$BA2B53BE,(8,a1)
	move.l	#$8AD35DC9,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp2,(a0)
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l130:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b130
	dbra	d2,.l130
	cpusha	dc
	cinva	dc
	lea	($2031ABE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m130:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b130
	dbra	d2,.m130
	bra.s	.o130
.b130:	move.l	#130,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o130:
	lea	($2031ABF).l,a0
	lea	($2031AC0).l,a1
	lea	($2031A80).l,a2
	move.l	#$31DF3437,(-64,a1)
	move.l	#$9E93953C,(-4,a1)
	move.l	#$27D41B1E,(0,a1)
	move.l	#$6FF7336B,(4,a1)
	move.l	#$E9436C19,(8,a1)
	move.l	#$9D11F245,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l131:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b131
	dbra	d2,.l131
	cpusha	dc
	cinva	dc
	lea	($2031ABF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m131:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b131
	dbra	d2,.m131
	bra.s	.o131
.b131:	move.l	#131,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o131:
	lea	($2031AFF).l,a0
	lea	($2031B00).l,a1
	lea	($2031AC0).l,a2
	move.l	#$E00C0E4B,(-64,a1)
	move.l	#$94B72095,(-4,a1)
	move.l	#$AAF6F94D,(0,a1)
	move.l	#$80EA5766,(4,a1)
	move.l	#$06BB7DD4,(8,a1)
	move.l	#$E6A39A46,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	move.b	(-1,a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l132:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b132
	dbra	d2,.l132
	cpusha	dc
	cinva	dc
	lea	($2031AFF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m132:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b132
	dbra	d2,.m132
	bra.s	.o132
.b132:	move.l	#132,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o132:
	lea	($20303FC).l,a0
	lea	($2030400).l,a1
	lea	($20303C0).l,a2
	move.l	#$0876F218,(-64,a1)
	move.l	#$45FA7F1E,(-4,a1)
	move.l	#$79B482C7,(0,a1)
	move.l	#$86ABB712,(4,a1)
	move.l	#$347390CB,(8,a1)
	move.l	#$0BACC1F9,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	nop
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l133:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b133
	dbra	d2,.l133
	cpusha	dc
	cinva	dc
	lea	($20303FC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m133:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b133
	dbra	d2,.m133
	bra.s	.o133
.b133:	move.l	#133,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o133:
	lea	($203033E).l,a0
	lea	($2030340).l,a1
	lea	($2030300).l,a2
	move.l	#$1BD110B0,(-64,a1)
	move.l	#$FBFA8283,(-4,a1)
	move.l	#$B18BE4A1,(0,a1)
	move.l	#$4FD18925,(4,a1)
	move.l	#$1E9C34D0,(8,a1)
	move.l	#$3F69AA27,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	move.w	d3,(20,a1)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l134:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b134
	dbra	d2,.l134
	cpusha	dc
	cinva	dc
	lea	($203033E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m134:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b134
	dbra	d2,.m134
	bra.s	.o134
.b134:	move.l	#134,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o134:
	lea	($2031B7E).l,a0
	lea	($2031B80).l,a1
	lea	($2031B40).l,a2
	move.l	#$4E66CC57,(-64,a1)
	move.l	#$10BFE7C4,(-4,a1)
	move.l	#$642C2CA7,(0,a1)
	move.l	#$2CE9A85B,(4,a1)
	move.l	#$3DB41F25,(8,a1)
	move.l	#$B84A6E56,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l135:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b135
	dbra	d2,.l135
	cpusha	dc
	cinva	dc
	lea	($2031B7E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m135:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b135
	dbra	d2,.m135
	bra.s	.o135
.b135:	move.l	#135,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o135:
	lea	($2032FB7).l,a0
	lea	($2032FC0).l,a1
	lea	($2032F80).l,a2
	move.l	#$6220E0F0,(-64,a1)
	move.l	#$AA4662B7,(-4,a1)
	move.l	#$92BD206C,(0,a1)
	move.l	#$18D6A095,(4,a1)
	move.l	#$484D441B,(8,a1)
	move.l	#$7C04BA03,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l136:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b136
	dbra	d2,.l136
	cpusha	dc
	cinva	dc
	lea	($2032FB7).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m136:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b136
	dbra	d2,.m136
	bra.s	.o136
.b136:	move.l	#136,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o136:
	lea	($20318BE).l,a0
	lea	($20318C0).l,a1
	lea	($2031880).l,a2
	move.l	#$01B11584,(-64,a1)
	move.l	#$D64239B4,(-4,a1)
	move.l	#$B25583B0,(0,a1)
	move.l	#$BE8F7DF8,(4,a1)
	move.l	#$007EEEE0,(8,a1)
	move.l	#$97A6D9F8,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l137:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b137
	dbra	d2,.l137
	cpusha	dc
	cinva	dc
	lea	($20318BE).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m137:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b137
	dbra	d2,.m137
	bra.s	.o137
.b137:	move.l	#137,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o137:
	lea	($20313FE).l,a0
	lea	($2031400).l,a1
	lea	($20313C0).l,a2
	move.l	#$AF88B0ED,(-64,a1)
	move.l	#$0248E24B,(-4,a1)
	move.l	#$9784C384,(0,a1)
	move.l	#$95A333DA,(4,a1)
	move.l	#$32DCDFB8,(8,a1)
	move.l	#$3A628760,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l138:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b138
	dbra	d2,.l138
	cpusha	dc
	cinva	dc
	lea	($20313FE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m138:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b138
	dbra	d2,.m138
	bra.s	.o138
.b138:	move.l	#138,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o138:
	lea	($203133D).l,a0
	lea	($2031340).l,a1
	lea	($2031300).l,a2
	move.l	#$C27B231F,(-64,a1)
	move.l	#$EBD675AC,(-4,a1)
	move.l	#$2B560805,(0,a1)
	move.l	#$1E6E2576,(4,a1)
	move.l	#$9B1FB325,(8,a1)
	move.l	#$978D5A7A,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l139:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b139
	dbra	d2,.l139
	cpusha	dc
	cinva	dc
	lea	($203133D).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m139:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b139
	dbra	d2,.m139
	bra.s	.o139
.b139:	move.l	#139,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o139:
	lea	($203117F).l,a0
	lea	($2031180).l,a1
	lea	($2031140).l,a2
	move.l	#$96FE17CB,(-64,a1)
	move.l	#$773BF69C,(-4,a1)
	move.l	#$CCF41536,(0,a1)
	move.l	#$8B958E46,(4,a1)
	move.l	#$A669A3D8,(8,a1)
	move.l	#$185D83A0,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l140:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b140
	dbra	d2,.l140
	cpusha	dc
	cinva	dc
	lea	($203117F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m140:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b140
	dbra	d2,.m140
	bra.s	.o140
.b140:	move.l	#140,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o140:
	lea	($20301FB).l,a0
	lea	($2030200).l,a1
	lea	($20301C0).l,a2
	move.l	#$9AFF3540,(-64,a1)
	move.l	#$28DDC12B,(-4,a1)
	move.l	#$A7C7A3D9,(0,a1)
	move.l	#$C9601200,(4,a1)
	move.l	#$4FEC8F8B,(8,a1)
	move.l	#$6102BFFE,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.d	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l141:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b141
	dbra	d2,.l141
	cpusha	dc
	cinva	dc
	lea	($20301FB).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m141:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b141
	dbra	d2,.m141
	bra.s	.o141
.b141:	move.l	#141,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o141:
	lea	($2031DB7).l,a0
	lea	($2031DC0).l,a1
	lea	($2031D80).l,a2
	move.l	#$BDD2C10E,(-64,a1)
	move.l	#$1A287297,(-4,a1)
	move.l	#$9C53A7F9,(0,a1)
	move.l	#$EDCF75E5,(4,a1)
	move.l	#$D7A2990E,(8,a1)
	move.l	#$05535916,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.b	(-1,a1),d3
	move.w	d3,(20,a1)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l142:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b142
	dbra	d2,.l142
	cpusha	dc
	cinva	dc
	lea	($2031DB7).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m142:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b142
	dbra	d2,.m142
	bra.s	.o142
.b142:	move.l	#142,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o142:
	lea	($203127F).l,a0
	lea	($2031280).l,a1
	lea	($2031240).l,a2
	move.l	#$4FCB04AC,(-64,a1)
	move.l	#$B1E95FC9,(-4,a1)
	move.l	#$1CDA05DC,(0,a1)
	move.l	#$9FFA271D,(4,a1)
	move.l	#$3E4320C8,(8,a1)
	move.l	#$0554E65D,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l143:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b143
	dbra	d2,.l143
	cpusha	dc
	cinva	dc
	lea	($203127F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m143:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b143
	dbra	d2,.m143
	bra.s	.o143
.b143:	move.l	#143,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o143:
	lea	($2031FB9).l,a0
	lea	($2031FC0).l,a1
	lea	($2031F80).l,a2
	move.l	#$FAA946BC,(-64,a1)
	move.l	#$2642647E,(-4,a1)
	move.l	#$67F374DA,(0,a1)
	move.l	#$AAC52855,(4,a1)
	move.l	#$E43C6F08,(8,a1)
	move.l	#$B88D6F73,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l144:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b144
	dbra	d2,.l144
	cpusha	dc
	cinva	dc
	lea	($2031FB9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m144:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b144
	dbra	d2,.m144
	bra.s	.o144
.b144:	move.l	#144,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o144:
	lea	($20303FF).l,a0
	lea	($2030400).l,a1
	lea	($20303C0).l,a2
	move.l	#$54B632E5,(-64,a1)
	move.l	#$80C73E9B,(-4,a1)
	move.l	#$AF2BDE29,(0,a1)
	move.l	#$2CDD2806,(4,a1)
	move.l	#$5E28658F,(8,a1)
	move.l	#$6E6FDDC0,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l145:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b145
	dbra	d2,.l145
	cpusha	dc
	cinva	dc
	lea	($20303FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m145:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b145
	dbra	d2,.m145
	bra.s	.o145
.b145:	move.l	#145,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o145:
	lea	($203287D).l,a0
	lea	($2032880).l,a1
	lea	($2032840).l,a2
	move.l	#$48770BA7,(-64,a1)
	move.l	#$C11991E2,(-4,a1)
	move.l	#$FB0CCD1F,(0,a1)
	move.l	#$3A0E7376,(4,a1)
	move.l	#$6AC046C9,(8,a1)
	move.l	#$7DFACD94,(60,a1)
	nop
	fmove.l	fp3,(a0)
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l146:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b146
	dbra	d2,.l146
	cpusha	dc
	cinva	dc
	lea	($203287D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m146:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b146
	dbra	d2,.m146
	bra.s	.o146
.b146:	move.l	#146,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o146:
	lea	($2031D7D).l,a0
	lea	($2031D80).l,a1
	lea	($2031D40).l,a2
	move.l	#$FDD6503C,(-64,a1)
	move.l	#$3C82C8E4,(-4,a1)
	move.l	#$52E2D4A6,(0,a1)
	move.l	#$B5E6A098,(4,a1)
	move.l	#$B6C98DB8,(8,a1)
	move.l	#$386AEAD1,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.s	fp1,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l147:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b147
	dbra	d2,.l147
	cpusha	dc
	cinva	dc
	lea	($2031D7D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m147:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b147
	dbra	d2,.m147
	bra.s	.o147
.b147:	move.l	#147,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o147:
	lea	($2032036).l,a0
	lea	($2032040).l,a1
	lea	($2032000).l,a2
	move.l	#$F55D10DB,(-64,a1)
	move.l	#$1CA2D719,(-4,a1)
	move.l	#$CD8B9BEB,(0,a1)
	move.l	#$0BFE06DC,(4,a1)
	move.l	#$D4134758,(8,a1)
	move.l	#$C2F1950B,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l148:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b148
	dbra	d2,.l148
	cpusha	dc
	cinva	dc
	lea	($2032036).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m148:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b148
	dbra	d2,.m148
	bra.s	.o148
.b148:	move.l	#148,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o148:
	lea	($2031679).l,a0
	lea	($2031680).l,a1
	lea	($2031640).l,a2
	move.l	#$B6D5EFB0,(-64,a1)
	move.l	#$39581A87,(-4,a1)
	move.l	#$F8706703,(0,a1)
	move.l	#$29EF43E0,(4,a1)
	move.l	#$7E58A171,(8,a1)
	move.l	#$83242B07,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	move.l	(a1),d3
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l149:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b149
	dbra	d2,.l149
	cpusha	dc
	cinva	dc
	lea	($2031679).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m149:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b149
	dbra	d2,.m149
	bra.s	.o149
.b149:	move.l	#149,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o149:
	lea	($10303BF).l,a0
	lea	($10303C0).l,a1
	lea	($1030380).l,a2
	move.l	#$8C653664,(-64,a1)
	move.l	#$EDC1A740,(-4,a1)
	move.l	#$40DDBC47,(0,a1)
	move.l	#$470185EB,(4,a1)
	move.l	#$F8D111C1,(8,a1)
	move.l	#$4C71C56C,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.s	fp1,(a0)
	nop
	nop
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l150:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b150
	dbra	d2,.l150
	cpusha	dc
	cinva	dc
	lea	($10303BF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m150:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b150
	dbra	d2,.m150
	bra.s	.o150
.b150:	move.l	#150,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o150:
	lea	($1031639).l,a0
	lea	($1031640).l,a1
	lea	($1031600).l,a2
	move.l	#$3756ED52,(-64,a1)
	move.l	#$5D22E05D,(-4,a1)
	move.l	#$6FADD05B,(0,a1)
	move.l	#$00079C02,(4,a1)
	move.l	#$50885A11,(8,a1)
	move.l	#$1E978354,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.b	(-1,a1),d3
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l151:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b151
	dbra	d2,.l151
	cpusha	dc
	cinva	dc
	lea	($1031639).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m151:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b151
	dbra	d2,.m151
	bra.s	.o151
.b151:	move.l	#151,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o151:
	lea	($10307BA).l,a0
	lea	($10307C0).l,a1
	lea	($1030780).l,a2
	move.l	#$40C536D4,(-64,a1)
	move.l	#$1E14A02C,(-4,a1)
	move.l	#$8811F97C,(0,a1)
	move.l	#$861627A7,(4,a1)
	move.l	#$A149BBF1,(8,a1)
	move.l	#$44D912F7,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l152:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b152
	dbra	d2,.l152
	cpusha	dc
	cinva	dc
	lea	($10307BA).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m152:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b152
	dbra	d2,.m152
	bra.s	.o152
.b152:	move.l	#152,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o152:
	lea	($10323BC).l,a0
	lea	($10323C0).l,a1
	lea	($1032380).l,a2
	move.l	#$53740765,(-64,a1)
	move.l	#$F241A655,(-4,a1)
	move.l	#$2F26E6DB,(0,a1)
	move.l	#$0B2AB14D,(4,a1)
	move.l	#$6E636A5E,(8,a1)
	move.l	#$E52C101E,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	nop
	move.l	(a1),d3
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l153:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b153
	dbra	d2,.l153
	cpusha	dc
	cinva	dc
	lea	($10323BC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m153:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b153
	dbra	d2,.m153
	bra.s	.o153
.b153:	move.l	#153,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o153:
	lea	($103017A).l,a0
	lea	($1030180).l,a1
	lea	($1030140).l,a2
	move.l	#$8F7472EE,(-64,a1)
	move.l	#$7738AB28,(-4,a1)
	move.l	#$238068B9,(0,a1)
	move.l	#$E8C44BC2,(4,a1)
	move.l	#$B8490318,(8,a1)
	move.l	#$E8732E37,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.x	fp2,(a0)
	move.l	(a1),d3
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l154:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b154
	dbra	d2,.l154
	cpusha	dc
	cinva	dc
	lea	($103017A).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m154:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b154
	dbra	d2,.m154
	bra.s	.o154
.b154:	move.l	#154,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o154:
	lea	($1031C7D).l,a0
	lea	($1031C80).l,a1
	lea	($1031C40).l,a2
	move.l	#$74148802,(-64,a1)
	move.l	#$7ADD77FD,(-4,a1)
	move.l	#$4F7933DB,(0,a1)
	move.l	#$BD0D6AE1,(4,a1)
	move.l	#$F2A1353A,(8,a1)
	move.l	#$FDC8B680,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.l	(a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l155:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b155
	dbra	d2,.l155
	cpusha	dc
	cinva	dc
	lea	($1031C7D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m155:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b155
	dbra	d2,.m155
	bra.s	.o155
.b155:	move.l	#155,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o155:
	lea	($103267C).l,a0
	lea	($1032680).l,a1
	lea	($1032640).l,a2
	move.l	#$860CB0F1,(-64,a1)
	move.l	#$31299108,(-4,a1)
	move.l	#$AC5CEA2B,(0,a1)
	move.l	#$AC299136,(4,a1)
	move.l	#$AC143460,(8,a1)
	move.l	#$7947A83C,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l156:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b156
	dbra	d2,.l156
	cpusha	dc
	cinva	dc
	lea	($103267C).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m156:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b156
	dbra	d2,.m156
	bra.s	.o156
.b156:	move.l	#156,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o156:
	lea	($10328B9).l,a0
	lea	($10328C0).l,a1
	lea	($1032880).l,a2
	move.l	#$029DCC91,(-64,a1)
	move.l	#$F5D17C88,(-4,a1)
	move.l	#$ACB36BFF,(0,a1)
	move.l	#$77E7425F,(4,a1)
	move.l	#$56568BA4,(8,a1)
	move.l	#$8F98C202,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l157:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b157
	dbra	d2,.l157
	cpusha	dc
	cinva	dc
	lea	($10328B9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m157:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b157
	dbra	d2,.m157
	bra.s	.o157
.b157:	move.l	#157,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o157:
	lea	($1031FFE).l,a0
	lea	($1032000).l,a1
	lea	($1031FC0).l,a2
	move.l	#$442A074F,(-64,a1)
	move.l	#$15D09266,(-4,a1)
	move.l	#$9D673514,(0,a1)
	move.l	#$E3EB3AE4,(4,a1)
	move.l	#$F76E48F3,(8,a1)
	move.l	#$94026328,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.l	(a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l158:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b158
	dbra	d2,.l158
	cpusha	dc
	cinva	dc
	lea	($1031FFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m158:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b158
	dbra	d2,.m158
	bra.s	.o158
.b158:	move.l	#158,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o158:
	lea	($1030C3F).l,a0
	lea	($1030C40).l,a1
	lea	($1030C00).l,a2
	move.l	#$6CFF3161,(-64,a1)
	move.l	#$8479CB9C,(-4,a1)
	move.l	#$D63B583B,(0,a1)
	move.l	#$DEE38FD9,(4,a1)
	move.l	#$97ECAE5B,(8,a1)
	move.l	#$267D1333,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.w	fp2,(a0)
	move.b	(-1,a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l159:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b159
	dbra	d2,.l159
	cpusha	dc
	cinva	dc
	lea	($1030C3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m159:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b159
	dbra	d2,.m159
	bra.s	.o159
.b159:	move.l	#159,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o159:
	lea	($1031DB5).l,a0
	lea	($1031DC0).l,a1
	lea	($1031D80).l,a2
	move.l	#$92C90F9A,(-64,a1)
	move.l	#$C8B225EA,(-4,a1)
	move.l	#$DD1FB135,(0,a1)
	move.l	#$22509B43,(4,a1)
	move.l	#$71D7D491,(8,a1)
	move.l	#$F2A01CFC,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l160:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b160
	dbra	d2,.l160
	cpusha	dc
	cinva	dc
	lea	($1031DB5).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m160:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b160
	dbra	d2,.m160
	bra.s	.o160
.b160:	move.l	#160,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o160:
	lea	($10315BD).l,a0
	lea	($10315C0).l,a1
	lea	($1031580).l,a2
	move.l	#$D64E421A,(-64,a1)
	move.l	#$9B773C4D,(-4,a1)
	move.l	#$EF3D1EDA,(0,a1)
	move.l	#$FB17D4AC,(4,a1)
	move.l	#$BA1A3568,(8,a1)
	move.l	#$3E7B0288,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l161:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b161
	dbra	d2,.l161
	cpusha	dc
	cinva	dc
	lea	($10315BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m161:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b161
	dbra	d2,.m161
	bra.s	.o161
.b161:	move.l	#161,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o161:
	lea	($10330BA).l,a0
	lea	($10330C0).l,a1
	lea	($1033080).l,a2
	move.l	#$5856CCD3,(-64,a1)
	move.l	#$C91ACC9D,(-4,a1)
	move.l	#$2BD321EE,(0,a1)
	move.l	#$D99378C3,(4,a1)
	move.l	#$399B0E38,(8,a1)
	move.l	#$618B8112,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l162:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b162
	dbra	d2,.l162
	cpusha	dc
	cinva	dc
	lea	($10330BA).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m162:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b162
	dbra	d2,.m162
	bra.s	.o162
.b162:	move.l	#162,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o162:
	lea	($1030CBD).l,a0
	lea	($1030CC0).l,a1
	lea	($1030C80).l,a2
	move.l	#$5783E86A,(-64,a1)
	move.l	#$E163918F,(-4,a1)
	move.l	#$0B6AA5E4,(0,a1)
	move.l	#$185B904D,(4,a1)
	move.l	#$C6E85317,(8,a1)
	move.l	#$323EEC46,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l163:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b163
	dbra	d2,.l163
	cpusha	dc
	cinva	dc
	lea	($1030CBD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m163:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b163
	dbra	d2,.m163
	bra.s	.o163
.b163:	move.l	#163,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o163:
	lea	($10318BC).l,a0
	lea	($10318C0).l,a1
	lea	($1031880).l,a2
	move.l	#$1CD9B0C3,(-64,a1)
	move.l	#$905068B5,(-4,a1)
	move.l	#$0966B1B3,(0,a1)
	move.l	#$60CC0447,(4,a1)
	move.l	#$F3B47E07,(8,a1)
	move.l	#$508F3CA0,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	nop
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l164:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b164
	dbra	d2,.l164
	cpusha	dc
	cinva	dc
	lea	($10318BC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m164:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b164
	dbra	d2,.m164
	bra.s	.o164
.b164:	move.l	#164,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o164:
	lea	($1030BFE).l,a0
	lea	($1030C00).l,a1
	lea	($1030BC0).l,a2
	move.l	#$C1F2A9B6,(-64,a1)
	move.l	#$758AB456,(-4,a1)
	move.l	#$53FE0B99,(0,a1)
	move.l	#$3891CE33,(4,a1)
	move.l	#$164DD19F,(8,a1)
	move.l	#$A39C5D58,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	move.w	d3,(20,a1)
	move.l	(-2,a1),d4
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l165:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b165
	dbra	d2,.l165
	cpusha	dc
	cinva	dc
	lea	($1030BFE).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m165:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b165
	dbra	d2,.m165
	bra.s	.o165
.b165:	move.l	#165,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o165:
	lea	($103203F).l,a0
	lea	($1032040).l,a1
	lea	($1032000).l,a2
	move.l	#$32918D69,(-64,a1)
	move.l	#$F264BC0D,(-4,a1)
	move.l	#$64B65B77,(0,a1)
	move.l	#$704B2BDF,(4,a1)
	move.l	#$FBED81F5,(8,a1)
	move.l	#$CAAD5822,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	move.b	(-1,a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l166:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b166
	dbra	d2,.l166
	cpusha	dc
	cinva	dc
	lea	($103203F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m166:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b166
	dbra	d2,.m166
	bra.s	.o166
.b166:	move.l	#166,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o166:
	lea	($1031BBD).l,a0
	lea	($1031BC0).l,a1
	lea	($1031B80).l,a2
	move.l	#$B50FA9FD,(-64,a1)
	move.l	#$AFF18A4D,(-4,a1)
	move.l	#$92F92A10,(0,a1)
	move.l	#$542B1B55,(4,a1)
	move.l	#$B3077D36,(8,a1)
	move.l	#$4138AF7F,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.x	fp0,(a0)
	move.l	(a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l167:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b167
	dbra	d2,.l167
	cpusha	dc
	cinva	dc
	lea	($1031BBD).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m167:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b167
	dbra	d2,.m167
	bra.s	.o167
.b167:	move.l	#167,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o167:
	lea	($10322BF).l,a0
	lea	($10322C0).l,a1
	lea	($1032280).l,a2
	move.l	#$B0DF86A7,(-64,a1)
	move.l	#$94AC3F72,(-4,a1)
	move.l	#$FBA76563,(0,a1)
	move.l	#$A4DD55F2,(4,a1)
	move.l	#$51913C85,(8,a1)
	move.l	#$499430DB,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l168:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b168
	dbra	d2,.l168
	cpusha	dc
	cinva	dc
	lea	($10322BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m168:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b168
	dbra	d2,.m168
	bra.s	.o168
.b168:	move.l	#168,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o168:
	lea	($1031A7D).l,a0
	lea	($1031A80).l,a1
	lea	($1031A40).l,a2
	move.l	#$527BC31D,(-64,a1)
	move.l	#$B7CD0863,(-4,a1)
	move.l	#$43E65B0F,(0,a1)
	move.l	#$5082E9C9,(4,a1)
	move.l	#$549560B8,(8,a1)
	move.l	#$08DB3691,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l169:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b169
	dbra	d2,.l169
	cpusha	dc
	cinva	dc
	lea	($1031A7D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m169:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b169
	dbra	d2,.m169
	bra.s	.o169
.b169:	move.l	#169,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o169:
	lea	($10307FE).l,a0
	lea	($1030800).l,a1
	lea	($10307C0).l,a2
	move.l	#$9945D722,(-64,a1)
	move.l	#$68514AA4,(-4,a1)
	move.l	#$FA5BECA2,(0,a1)
	move.l	#$A5848767,(4,a1)
	move.l	#$9EF6A771,(8,a1)
	move.l	#$1B530206,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	move.l	(-2,a1),d4
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l170:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b170
	dbra	d2,.l170
	cpusha	dc
	cinva	dc
	lea	($10307FE).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m170:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b170
	dbra	d2,.m170
	bra.s	.o170
.b170:	move.l	#170,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o170:
	lea	($10315B9).l,a0
	lea	($10315C0).l,a1
	lea	($1031580).l,a2
	move.l	#$1F6009EE,(-64,a1)
	move.l	#$D8C7FEEB,(-4,a1)
	move.l	#$F4976028,(0,a1)
	move.l	#$FD89D6A5,(4,a1)
	move.l	#$86C453D9,(8,a1)
	move.l	#$C9C1A071,(60,a1)
	nop
	tst.l	(a1)
	fmove.d	fp2,(a0)
	move.b	(-1,a1),d3
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l171:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b171
	dbra	d2,.l171
	cpusha	dc
	cinva	dc
	lea	($10315B9).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m171:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b171
	dbra	d2,.m171
	bra.s	.o171
.b171:	move.l	#171,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o171:
	lea	($103057F).l,a0
	lea	($1030580).l,a1
	lea	($1030540).l,a2
	move.l	#$20F9309E,(-64,a1)
	move.l	#$A02813E0,(-4,a1)
	move.l	#$D0C2F07F,(0,a1)
	move.l	#$9831162C,(4,a1)
	move.l	#$BF790291,(8,a1)
	move.l	#$3BF7438C,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l172:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b172
	dbra	d2,.l172
	cpusha	dc
	cinva	dc
	lea	($103057F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m172:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b172
	dbra	d2,.m172
	bra.s	.o172
.b172:	move.l	#172,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o172:
	lea	($1031D3F).l,a0
	lea	($1031D40).l,a1
	lea	($1031D00).l,a2
	move.l	#$BF77FCF0,(-64,a1)
	move.l	#$008F7F1B,(-4,a1)
	move.l	#$19903189,(0,a1)
	move.l	#$9720AAC7,(4,a1)
	move.l	#$84ECC793,(8,a1)
	move.l	#$CA530621,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	nop
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l173:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b173
	dbra	d2,.l173
	cpusha	dc
	cinva	dc
	lea	($1031D3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m173:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b173
	dbra	d2,.m173
	bra.s	.o173
.b173:	move.l	#173,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o173:
	lea	($10320FE).l,a0
	lea	($1032100).l,a1
	lea	($10320C0).l,a2
	move.l	#$3AFD29A7,(-64,a1)
	move.l	#$23BCDB90,(-4,a1)
	move.l	#$8C641C53,(0,a1)
	move.l	#$7C0CD8E2,(4,a1)
	move.l	#$9B81D3C8,(8,a1)
	move.l	#$5E1F3BD6,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l174:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b174
	dbra	d2,.l174
	cpusha	dc
	cinva	dc
	lea	($10320FE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m174:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b174
	dbra	d2,.m174
	bra.s	.o174
.b174:	move.l	#174,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o174:
	lea	($1032CBF).l,a0
	lea	($1032CC0).l,a1
	lea	($1032C80).l,a2
	move.l	#$C0BA475B,(-64,a1)
	move.l	#$098B2518,(-4,a1)
	move.l	#$6A612F6A,(0,a1)
	move.l	#$2B854F68,(4,a1)
	move.l	#$FD17DA8D,(8,a1)
	move.l	#$5BE61854,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l175:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b175
	dbra	d2,.l175
	cpusha	dc
	cinva	dc
	lea	($1032CBF).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m175:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b175
	dbra	d2,.m175
	bra.s	.o175
.b175:	move.l	#175,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o175:
	lea	($103177C).l,a0
	lea	($1031780).l,a1
	lea	($1031740).l,a2
	move.l	#$1EBFDD33,(-64,a1)
	move.l	#$E3B04E98,(-4,a1)
	move.l	#$B8E3FCC5,(0,a1)
	move.l	#$06BEDA72,(4,a1)
	move.l	#$F172E4F7,(8,a1)
	move.l	#$8950726E,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l176:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b176
	dbra	d2,.l176
	cpusha	dc
	cinva	dc
	lea	($103177C).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m176:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b176
	dbra	d2,.m176
	bra.s	.o176
.b176:	move.l	#176,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o176:
	lea	($10315FA).l,a0
	lea	($1031600).l,a1
	lea	($10315C0).l,a2
	move.l	#$FD925AC5,(-64,a1)
	move.l	#$1465655E,(-4,a1)
	move.l	#$56D36086,(0,a1)
	move.l	#$45E67CA8,(4,a1)
	move.l	#$63BEA561,(8,a1)
	move.l	#$1311D6BE,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp3,(a0)
	move.b	(-1,a1),d3
	move.l	(a1),d3
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l177:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b177
	dbra	d2,.l177
	cpusha	dc
	cinva	dc
	lea	($10315FA).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m177:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b177
	dbra	d2,.m177
	bra.s	.o177
.b177:	move.l	#177,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o177:
	lea	($10320F9).l,a0
	lea	($1032100).l,a1
	lea	($10320C0).l,a2
	move.l	#$61D80ED5,(-64,a1)
	move.l	#$3E14C137,(-4,a1)
	move.l	#$994A7E90,(0,a1)
	move.l	#$5E5807F6,(4,a1)
	move.l	#$30E52172,(8,a1)
	move.l	#$FB974B20,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l178:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b178
	dbra	d2,.l178
	cpusha	dc
	cinva	dc
	lea	($10320F9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m178:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b178
	dbra	d2,.m178
	bra.s	.o178
.b178:	move.l	#178,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o178:
	lea	($1032FF9).l,a0
	lea	($1033000).l,a1
	lea	($1032FC0).l,a2
	move.l	#$38559454,(-64,a1)
	move.l	#$DFE8874A,(-4,a1)
	move.l	#$9C1D9BCB,(0,a1)
	move.l	#$522CBC5F,(4,a1)
	move.l	#$F4DE17D5,(8,a1)
	move.l	#$207A5BCF,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l179:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b179
	dbra	d2,.l179
	cpusha	dc
	cinva	dc
	lea	($1032FF9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m179:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b179
	dbra	d2,.m179
	bra.s	.o179
.b179:	move.l	#179,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o179:
	lea	($1030135).l,a0
	lea	($1030140).l,a1
	lea	($1030100).l,a2
	move.l	#$C8E44E54,(-64,a1)
	move.l	#$41E5CA62,(-4,a1)
	move.l	#$7EE724FA,(0,a1)
	move.l	#$7E59FA49,(4,a1)
	move.l	#$7E399C27,(8,a1)
	move.l	#$12CD9341,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.l	(-2,a1),d4
	move.l	(a1),d3
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l180:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b180
	dbra	d2,.l180
	cpusha	dc
	cinva	dc
	lea	($1030135).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m180:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b180
	dbra	d2,.m180
	bra.s	.o180
.b180:	move.l	#180,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o180:
	lea	($103053D).l,a0
	lea	($1030540).l,a1
	lea	($1030500).l,a2
	move.l	#$905167E2,(-64,a1)
	move.l	#$537989F6,(-4,a1)
	move.l	#$D2AA37F9,(0,a1)
	move.l	#$FBD813AC,(4,a1)
	move.l	#$18B355FD,(8,a1)
	move.l	#$D2D03783,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l181:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b181
	dbra	d2,.l181
	cpusha	dc
	cinva	dc
	lea	($103053D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m181:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b181
	dbra	d2,.m181
	bra.s	.o181
.b181:	move.l	#181,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o181:
	lea	($10302BD).l,a0
	lea	($10302C0).l,a1
	lea	($1030280).l,a2
	move.l	#$604E92F2,(-64,a1)
	move.l	#$59F49FD2,(-4,a1)
	move.l	#$1D249A08,(0,a1)
	move.l	#$0A4801EA,(4,a1)
	move.l	#$C3C3E7DB,(8,a1)
	move.l	#$1C888A3E,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	nop
	move.l	(-2,a1),d4
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l182:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b182
	dbra	d2,.l182
	cpusha	dc
	cinva	dc
	lea	($10302BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m182:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b182
	dbra	d2,.m182
	bra.s	.o182
.b182:	move.l	#182,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o182:
	lea	($103103C).l,a0
	lea	($1031040).l,a1
	lea	($1031000).l,a2
	move.l	#$E1EC9D74,(-64,a1)
	move.l	#$32677183,(-4,a1)
	move.l	#$1FEB0EF4,(0,a1)
	move.l	#$BAD18806,(4,a1)
	move.l	#$9762D243,(8,a1)
	move.l	#$6309D5DD,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l183:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b183
	dbra	d2,.l183
	cpusha	dc
	cinva	dc
	lea	($103103C).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m183:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b183
	dbra	d2,.m183
	bra.s	.o183
.b183:	move.l	#183,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o183:
	lea	($1030F3F).l,a0
	lea	($1030F40).l,a1
	lea	($1030F00).l,a2
	move.l	#$EF19571F,(-64,a1)
	move.l	#$E4FF9867,(-4,a1)
	move.l	#$27FADD74,(0,a1)
	move.l	#$24A812CC,(4,a1)
	move.l	#$625B2000,(8,a1)
	move.l	#$EA8E12D4,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.x	fp3,(a0)
	move.b	(-1,a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l184:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b184
	dbra	d2,.l184
	cpusha	dc
	cinva	dc
	lea	($1030F3F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m184:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b184
	dbra	d2,.m184
	bra.s	.o184
.b184:	move.l	#184,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o184:
	lea	($1032AB9).l,a0
	lea	($1032AC0).l,a1
	lea	($1032A80).l,a2
	move.l	#$2F2D6F89,(-64,a1)
	move.l	#$C3524CD9,(-4,a1)
	move.l	#$6E7426BA,(0,a1)
	move.l	#$B9771705,(4,a1)
	move.l	#$2AC5C06E,(8,a1)
	move.l	#$7D6DE23C,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.d	fp2,(a0)
	move.l	(-2,a1),d4
	move.w	d3,(20,a1)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l185:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b185
	dbra	d2,.l185
	cpusha	dc
	cinva	dc
	lea	($1032AB9).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m185:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b185
	dbra	d2,.m185
	bra.s	.o185
.b185:	move.l	#185,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o185:
	lea	($1030A3F).l,a0
	lea	($1030A40).l,a1
	lea	($1030A00).l,a2
	move.l	#$F801E2EA,(-64,a1)
	move.l	#$132EB47E,(-4,a1)
	move.l	#$1F3469B5,(0,a1)
	move.l	#$85C857CD,(4,a1)
	move.l	#$201D0FC1,(8,a1)
	move.l	#$415CEE6D,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l186:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b186
	dbra	d2,.l186
	cpusha	dc
	cinva	dc
	lea	($1030A3F).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m186:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b186
	dbra	d2,.m186
	bra.s	.o186
.b186:	move.l	#186,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o186:
	lea	($1031F3F).l,a0
	lea	($1031F40).l,a1
	lea	($1031F00).l,a2
	move.l	#$2CFAA6A4,(-64,a1)
	move.l	#$8A7E9EA2,(-4,a1)
	move.l	#$29595D1F,(0,a1)
	move.l	#$423C1EFC,(4,a1)
	move.l	#$D7191A24,(8,a1)
	move.l	#$C1E9689F,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l187:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b187
	dbra	d2,.l187
	cpusha	dc
	cinva	dc
	lea	($1031F3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m187:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b187
	dbra	d2,.m187
	bra.s	.o187
.b187:	move.l	#187,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o187:
	lea	($103123A).l,a0
	lea	($1031240).l,a1
	lea	($1031200).l,a2
	move.l	#$3A443C72,(-64,a1)
	move.l	#$5ECCF78C,(-4,a1)
	move.l	#$1C6106AA,(0,a1)
	move.l	#$952AD7DB,(4,a1)
	move.l	#$E2CFF406,(8,a1)
	move.l	#$0156A8DF,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.l	(-2,a1),d4
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l188:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b188
	dbra	d2,.l188
	cpusha	dc
	cinva	dc
	lea	($103123A).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m188:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b188
	dbra	d2,.m188
	bra.s	.o188
.b188:	move.l	#188,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o188:
	lea	($1031E7A).l,a0
	lea	($1031E80).l,a1
	lea	($1031E40).l,a2
	move.l	#$636CE307,(-64,a1)
	move.l	#$F0834A5F,(-4,a1)
	move.l	#$C4FFA9E7,(0,a1)
	move.l	#$8D3FCACE,(4,a1)
	move.l	#$14596369,(8,a1)
	move.l	#$9929E69D,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l189:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b189
	dbra	d2,.l189
	cpusha	dc
	cinva	dc
	lea	($1031E7A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m189:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b189
	dbra	d2,.m189
	bra.s	.o189
.b189:	move.l	#189,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o189:
	lea	($103117F).l,a0
	lea	($1031180).l,a1
	lea	($1031140).l,a2
	move.l	#$5CCD2DE7,(-64,a1)
	move.l	#$56D1AA18,(-4,a1)
	move.l	#$6DB32177,(0,a1)
	move.l	#$D3A87D6B,(4,a1)
	move.l	#$5E72D6C3,(8,a1)
	move.l	#$8EE9B64B,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.s	fp0,(a0)
	move.b	(-1,a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l190:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b190
	dbra	d2,.l190
	cpusha	dc
	cinva	dc
	lea	($103117F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m190:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b190
	dbra	d2,.m190
	bra.s	.o190
.b190:	move.l	#190,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o190:
	lea	($103063F).l,a0
	lea	($1030640).l,a1
	lea	($1030600).l,a2
	move.l	#$2ABA6380,(-64,a1)
	move.l	#$5F10AC21,(-4,a1)
	move.l	#$9EB13C60,(0,a1)
	move.l	#$124C2EC9,(4,a1)
	move.l	#$21699DCC,(8,a1)
	move.l	#$EB684193,(60,a1)
	nop
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l191:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b191
	dbra	d2,.l191
	cpusha	dc
	cinva	dc
	lea	($103063F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m191:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b191
	dbra	d2,.m191
	bra.s	.o191
.b191:	move.l	#191,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o191:
	lea	($103197B).l,a0
	lea	($1031980).l,a1
	lea	($1031940).l,a2
	move.l	#$FCEF3FE8,(-64,a1)
	move.l	#$E98BE85A,(-4,a1)
	move.l	#$714DED37,(0,a1)
	move.l	#$6FA033D1,(4,a1)
	move.l	#$3EB4983C,(8,a1)
	move.l	#$CC96FFB5,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l192:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b192
	dbra	d2,.l192
	cpusha	dc
	cinva	dc
	lea	($103197B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m192:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b192
	dbra	d2,.m192
	bra.s	.o192
.b192:	move.l	#192,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o192:
	lea	($10310FE).l,a0
	lea	($1031100).l,a1
	lea	($10310C0).l,a2
	move.l	#$29ACC0F6,(-64,a1)
	move.l	#$7582E98D,(-4,a1)
	move.l	#$5A129B1E,(0,a1)
	move.l	#$6B87DBB5,(4,a1)
	move.l	#$D3C484FE,(8,a1)
	move.l	#$ECC891F0,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l193:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b193
	dbra	d2,.l193
	cpusha	dc
	cinva	dc
	lea	($10310FE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m193:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b193
	dbra	d2,.m193
	bra.s	.o193
.b193:	move.l	#193,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o193:
	lea	($1031A3F).l,a0
	lea	($1031A40).l,a1
	lea	($1031A00).l,a2
	move.l	#$1D1C261C,(-64,a1)
	move.l	#$8F5903C6,(-4,a1)
	move.l	#$E1CDC480,(0,a1)
	move.l	#$8E386CDC,(4,a1)
	move.l	#$4B9E924B,(8,a1)
	move.l	#$2D2F1598,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l194:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b194
	dbra	d2,.l194
	cpusha	dc
	cinva	dc
	lea	($1031A3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m194:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b194
	dbra	d2,.m194
	bra.s	.o194
.b194:	move.l	#194,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o194:
	lea	($1032A3A).l,a0
	lea	($1032A40).l,a1
	lea	($1032A00).l,a2
	move.l	#$2820E1A6,(-64,a1)
	move.l	#$3D1112BF,(-4,a1)
	move.l	#$EC2E5162,(0,a1)
	move.l	#$A15AD7B8,(4,a1)
	move.l	#$70FC3379,(8,a1)
	move.l	#$8D82D4A5,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	move.l	(-2,a1),d4
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l195:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b195
	dbra	d2,.l195
	cpusha	dc
	cinva	dc
	lea	($1032A3A).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m195:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b195
	dbra	d2,.m195
	bra.s	.o195
.b195:	move.l	#195,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o195:
	lea	($103237E).l,a0
	lea	($1032380).l,a1
	lea	($1032340).l,a2
	move.l	#$3E565840,(-64,a1)
	move.l	#$A0E0D9F8,(-4,a1)
	move.l	#$3F35BD6E,(0,a1)
	move.l	#$2E9F7658,(4,a1)
	move.l	#$EC24E20E,(8,a1)
	move.l	#$E8453179,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	nop
	move.b	(-1,a1),d3
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l196:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b196
	dbra	d2,.l196
	cpusha	dc
	cinva	dc
	lea	($103237E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m196:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b196
	dbra	d2,.m196
	bra.s	.o196
.b196:	move.l	#196,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o196:
	lea	($1031B77).l,a0
	lea	($1031B80).l,a1
	lea	($1031B40).l,a2
	move.l	#$DDCA4901,(-64,a1)
	move.l	#$2482F3F0,(-4,a1)
	move.l	#$2C878242,(0,a1)
	move.l	#$BD269654,(4,a1)
	move.l	#$C9C48069,(8,a1)
	move.l	#$5F0A05AE,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l197:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b197
	dbra	d2,.l197
	cpusha	dc
	cinva	dc
	lea	($1031B77).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m197:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b197
	dbra	d2,.m197
	bra.s	.o197
.b197:	move.l	#197,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o197:
	lea	($1031A7F).l,a0
	lea	($1031A80).l,a1
	lea	($1031A40).l,a2
	move.l	#$A29B26FE,(-64,a1)
	move.l	#$7117EE57,(-4,a1)
	move.l	#$412D7A7D,(0,a1)
	move.l	#$B4934409,(4,a1)
	move.l	#$D7B32600,(8,a1)
	move.l	#$2726351A,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l198:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b198
	dbra	d2,.l198
	cpusha	dc
	cinva	dc
	lea	($1031A7F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m198:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b198
	dbra	d2,.m198
	bra.s	.o198
.b198:	move.l	#198,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o198:
	lea	($10323BC).l,a0
	lea	($10323C0).l,a1
	lea	($1032380).l,a2
	move.l	#$314A001C,(-64,a1)
	move.l	#$A1D3121A,(-4,a1)
	move.l	#$AEDD8395,(0,a1)
	move.l	#$ED27D3C1,(4,a1)
	move.l	#$5B439354,(8,a1)
	move.l	#$7FDE5DAE,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l199:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b199
	dbra	d2,.l199
	cpusha	dc
	cinva	dc
	lea	($10323BC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m199:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b199
	dbra	d2,.m199
	bra.s	.o199
.b199:	move.l	#199,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o199:
	lea	($10307BE).l,a0
	lea	($10307C0).l,a1
	lea	($1030780).l,a2
	move.l	#$6DA31936,(-64,a1)
	move.l	#$DD6C53F7,(-4,a1)
	move.l	#$76820A9A,(0,a1)
	move.l	#$39C457AC,(4,a1)
	move.l	#$3B90106C,(8,a1)
	move.l	#$EE98A623,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l200:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b200
	dbra	d2,.l200
	cpusha	dc
	cinva	dc
	lea	($10307BE).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m200:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b200
	dbra	d2,.m200
	bra.s	.o200
.b200:	move.l	#200,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o200:
	lea	($10310BC).l,a0
	lea	($10310C0).l,a1
	lea	($1031080).l,a2
	move.l	#$F658E8E6,(-64,a1)
	move.l	#$FFD59D78,(-4,a1)
	move.l	#$CD327E7C,(0,a1)
	move.l	#$C8EDC319,(4,a1)
	move.l	#$229DFE4B,(8,a1)
	move.l	#$0753767C,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.d	fp0,(a0)
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l201:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b201
	dbra	d2,.l201
	cpusha	dc
	cinva	dc
	lea	($10310BC).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m201:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b201
	dbra	d2,.m201
	bra.s	.o201
.b201:	move.l	#201,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o201:
	lea	($103293D).l,a0
	lea	($1032940).l,a1
	lea	($1032900).l,a2
	move.l	#$39744FB2,(-64,a1)
	move.l	#$776B086D,(-4,a1)
	move.l	#$159F2AFD,(0,a1)
	move.l	#$8C60085E,(4,a1)
	move.l	#$8E230676,(8,a1)
	move.l	#$DC0DE309,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp3,(a0)
	nop
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l202:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b202
	dbra	d2,.l202
	cpusha	dc
	cinva	dc
	lea	($103293D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m202:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b202
	dbra	d2,.m202
	bra.s	.o202
.b202:	move.l	#202,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o202:
	lea	($1030CBA).l,a0
	lea	($1030CC0).l,a1
	lea	($1030C80).l,a2
	move.l	#$93CB0C90,(-64,a1)
	move.l	#$DAF15F4D,(-4,a1)
	move.l	#$39B58ADD,(0,a1)
	move.l	#$EB5B73AC,(4,a1)
	move.l	#$E4BB6D4B,(8,a1)
	move.l	#$33693043,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	move.l	(-2,a1),d4
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l203:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b203
	dbra	d2,.l203
	cpusha	dc
	cinva	dc
	lea	($1030CBA).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m203:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b203
	dbra	d2,.m203
	bra.s	.o203
.b203:	move.l	#203,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o203:
	lea	($103137F).l,a0
	lea	($1031380).l,a1
	lea	($1031340).l,a2
	move.l	#$F74D541E,(-64,a1)
	move.l	#$BABDC6E1,(-4,a1)
	move.l	#$B284E7D7,(0,a1)
	move.l	#$5B753DA0,(4,a1)
	move.l	#$43EDC4FC,(8,a1)
	move.l	#$5C440200,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l204:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b204
	dbra	d2,.l204
	cpusha	dc
	cinva	dc
	lea	($103137F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m204:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b204
	dbra	d2,.m204
	bra.s	.o204
.b204:	move.l	#204,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o204:
	lea	($10319FF).l,a0
	lea	($1031A00).l,a1
	lea	($10319C0).l,a2
	move.l	#$0336E92B,(-64,a1)
	move.l	#$5452CE37,(-4,a1)
	move.l	#$5019C59C,(0,a1)
	move.l	#$202A4B0F,(4,a1)
	move.l	#$23B550E2,(8,a1)
	move.l	#$DFFB6457,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l205:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b205
	dbra	d2,.l205
	cpusha	dc
	cinva	dc
	lea	($10319FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m205:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b205
	dbra	d2,.m205
	bra.s	.o205
.b205:	move.l	#205,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o205:
	lea	($103257B).l,a0
	lea	($1032580).l,a1
	lea	($1032540).l,a2
	move.l	#$FCFE23E6,(-64,a1)
	move.l	#$21D20612,(-4,a1)
	move.l	#$86E12400,(0,a1)
	move.l	#$35F79AC2,(4,a1)
	move.l	#$A7D6A70D,(8,a1)
	move.l	#$65BCD709,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l206:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b206
	dbra	d2,.l206
	cpusha	dc
	cinva	dc
	lea	($103257B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m206:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b206
	dbra	d2,.m206
	bra.s	.o206
.b206:	move.l	#206,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o206:
	lea	($10306BF).l,a0
	lea	($10306C0).l,a1
	lea	($1030680).l,a2
	move.l	#$26CE9F25,(-64,a1)
	move.l	#$DEB3EAE7,(-4,a1)
	move.l	#$CB59C90D,(0,a1)
	move.l	#$6C77E61E,(4,a1)
	move.l	#$35693A5A,(8,a1)
	move.l	#$B11AE582,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l207:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b207
	dbra	d2,.l207
	cpusha	dc
	cinva	dc
	lea	($10306BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m207:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b207
	dbra	d2,.m207
	bra.s	.o207
.b207:	move.l	#207,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o207:
	lea	($10318BE).l,a0
	lea	($10318C0).l,a1
	lea	($1031880).l,a2
	move.l	#$2B8557C1,(-64,a1)
	move.l	#$483CEE38,(-4,a1)
	move.l	#$F19994D7,(0,a1)
	move.l	#$4F387A53,(4,a1)
	move.l	#$E225566F,(8,a1)
	move.l	#$70B7C9A4,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l208:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b208
	dbra	d2,.l208
	cpusha	dc
	cinva	dc
	lea	($10318BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m208:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b208
	dbra	d2,.m208
	bra.s	.o208
.b208:	move.l	#208,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o208:
	lea	($10316B6).l,a0
	lea	($10316C0).l,a1
	lea	($1031680).l,a2
	move.l	#$73E92195,(-64,a1)
	move.l	#$8964DF90,(-4,a1)
	move.l	#$A560F3DB,(0,a1)
	move.l	#$478BFB0D,(4,a1)
	move.l	#$8344E00F,(8,a1)
	move.l	#$97AA8679,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l209:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b209
	dbra	d2,.l209
	cpusha	dc
	cinva	dc
	lea	($10316B6).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m209:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b209
	dbra	d2,.m209
	bra.s	.o209
.b209:	move.l	#209,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o209:
	lea	($1030DF9).l,a0
	lea	($1030E00).l,a1
	lea	($1030DC0).l,a2
	move.l	#$BFACA602,(-64,a1)
	move.l	#$04E9C6E8,(-4,a1)
	move.l	#$C06F150D,(0,a1)
	move.l	#$3576824D,(4,a1)
	move.l	#$253FA5A0,(8,a1)
	move.l	#$9195DBCE,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l210:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b210
	dbra	d2,.l210
	cpusha	dc
	cinva	dc
	lea	($1030DF9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m210:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b210
	dbra	d2,.m210
	bra.s	.o210
.b210:	move.l	#210,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o210:
	lea	($10313FF).l,a0
	lea	($1031400).l,a1
	lea	($10313C0).l,a2
	move.l	#$DA734629,(-64,a1)
	move.l	#$FE01A209,(-4,a1)
	move.l	#$2E48357F,(0,a1)
	move.l	#$21330CE0,(4,a1)
	move.l	#$4A200612,(8,a1)
	move.l	#$F180A064,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l211:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b211
	dbra	d2,.l211
	cpusha	dc
	cinva	dc
	lea	($10313FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m211:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b211
	dbra	d2,.m211
	bra.s	.o211
.b211:	move.l	#211,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o211:
	lea	($1031D3F).l,a0
	lea	($1031D40).l,a1
	lea	($1031D00).l,a2
	move.l	#$ECB586A8,(-64,a1)
	move.l	#$A4683C0C,(-4,a1)
	move.l	#$922A67A4,(0,a1)
	move.l	#$98A52FA1,(4,a1)
	move.l	#$D787A306,(8,a1)
	move.l	#$93ABFC6B,(60,a1)
	nop
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l212:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b212
	dbra	d2,.l212
	cpusha	dc
	cinva	dc
	lea	($1031D3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m212:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b212
	dbra	d2,.m212
	bra.s	.o212
.b212:	move.l	#212,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o212:
	lea	($10326BD).l,a0
	lea	($10326C0).l,a1
	lea	($1032680).l,a2
	move.l	#$883C9BF4,(-64,a1)
	move.l	#$80B44C28,(-4,a1)
	move.l	#$38129924,(0,a1)
	move.l	#$E5AA6C5A,(4,a1)
	move.l	#$5340F85D,(8,a1)
	move.l	#$89A91B98,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l213:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b213
	dbra	d2,.l213
	cpusha	dc
	cinva	dc
	lea	($10326BD).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m213:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b213
	dbra	d2,.m213
	bra.s	.o213
.b213:	move.l	#213,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o213:
	lea	($10304BD).l,a0
	lea	($10304C0).l,a1
	lea	($1030480).l,a2
	move.l	#$9D68EC2A,(-64,a1)
	move.l	#$44ECDC4A,(-4,a1)
	move.l	#$7D04B517,(0,a1)
	move.l	#$4E1D0B75,(4,a1)
	move.l	#$E748EE64,(8,a1)
	move.l	#$A494155E,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.s	fp2,(a0)
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l214:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b214
	dbra	d2,.l214
	cpusha	dc
	cinva	dc
	lea	($10304BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m214:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b214
	dbra	d2,.m214
	bra.s	.o214
.b214:	move.l	#214,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o214:
	lea	($103207B).l,a0
	lea	($1032080).l,a1
	lea	($1032040).l,a2
	move.l	#$2826C940,(-64,a1)
	move.l	#$F333D7B6,(-4,a1)
	move.l	#$C0255FE3,(0,a1)
	move.l	#$3B1CDCE7,(4,a1)
	move.l	#$3264D507,(8,a1)
	move.l	#$D0A42872,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l215:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b215
	dbra	d2,.l215
	cpusha	dc
	cinva	dc
	lea	($103207B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m215:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b215
	dbra	d2,.m215
	bra.s	.o215
.b215:	move.l	#215,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o215:
	lea	($1032A7D).l,a0
	lea	($1032A80).l,a1
	lea	($1032A40).l,a2
	move.l	#$B2EAD4F3,(-64,a1)
	move.l	#$9973C70B,(-4,a1)
	move.l	#$6529FE08,(0,a1)
	move.l	#$29B9B46D,(4,a1)
	move.l	#$6ACF8BF1,(8,a1)
	move.l	#$A8675E78,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.x	fp2,(a0)
	move.l	(a1),d3
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l216:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b216
	dbra	d2,.l216
	cpusha	dc
	cinva	dc
	lea	($1032A7D).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m216:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b216
	dbra	d2,.m216
	bra.s	.o216
.b216:	move.l	#216,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o216:
	lea	($10310FC).l,a0
	lea	($1031100).l,a1
	lea	($10310C0).l,a2
	move.l	#$C351CB66,(-64,a1)
	move.l	#$12CFEE31,(-4,a1)
	move.l	#$2470E859,(0,a1)
	move.l	#$F5154446,(4,a1)
	move.l	#$996E0A98,(8,a1)
	move.l	#$AEFB98FF,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	move.b	(-1,a1),d3
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l217:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b217
	dbra	d2,.l217
	cpusha	dc
	cinva	dc
	lea	($10310FC).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m217:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b217
	dbra	d2,.m217
	bra.s	.o217
.b217:	move.l	#217,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o217:
	lea	($1031CFE).l,a0
	lea	($1031D00).l,a1
	lea	($1031CC0).l,a2
	move.l	#$2E4078CA,(-64,a1)
	move.l	#$D17F2789,(-4,a1)
	move.l	#$737A8457,(0,a1)
	move.l	#$A48846E1,(4,a1)
	move.l	#$9AF934D9,(8,a1)
	move.l	#$57F73028,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.s	fp1,(a0)
	nop
	move.l	(-2,a1),d4
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l218:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b218
	dbra	d2,.l218
	cpusha	dc
	cinva	dc
	lea	($1031CFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m218:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b218
	dbra	d2,.m218
	bra.s	.o218
.b218:	move.l	#218,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o218:
	lea	($10304B7).l,a0
	lea	($10304C0).l,a1
	lea	($1030480).l,a2
	move.l	#$4B16E835,(-64,a1)
	move.l	#$5416E559,(-4,a1)
	move.l	#$B8F7B79F,(0,a1)
	move.l	#$17E3B742,(4,a1)
	move.l	#$1DCD9AFE,(8,a1)
	move.l	#$255D6AFC,(60,a1)
	nop
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l219:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b219
	dbra	d2,.l219
	cpusha	dc
	cinva	dc
	lea	($10304B7).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m219:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b219
	dbra	d2,.m219
	bra.s	.o219
.b219:	move.l	#219,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o219:
	lea	($10303F9).l,a0
	lea	($1030400).l,a1
	lea	($10303C0).l,a2
	move.l	#$3CCBDA25,(-64,a1)
	move.l	#$80FE3453,(-4,a1)
	move.l	#$2CD9FD4E,(0,a1)
	move.l	#$E31EB3DC,(4,a1)
	move.l	#$54DBB08F,(8,a1)
	move.l	#$C1E34B32,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l220:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b220
	dbra	d2,.l220
	cpusha	dc
	cinva	dc
	lea	($10303F9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m220:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b220
	dbra	d2,.m220
	bra.s	.o220
.b220:	move.l	#220,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o220:
	lea	($103143F).l,a0
	lea	($1031440).l,a1
	lea	($1031400).l,a2
	move.l	#$6DD19E82,(-64,a1)
	move.l	#$9FD649D7,(-4,a1)
	move.l	#$81D52306,(0,a1)
	move.l	#$57ACAB6A,(4,a1)
	move.l	#$0E3EC21E,(8,a1)
	move.l	#$9F36FB05,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.b	(-1,a1),d3
	nop
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l221:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b221
	dbra	d2,.l221
	cpusha	dc
	cinva	dc
	lea	($103143F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m221:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b221
	dbra	d2,.m221
	bra.s	.o221
.b221:	move.l	#221,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o221:
	lea	($103283D).l,a0
	lea	($1032840).l,a1
	lea	($1032800).l,a2
	move.l	#$1E330ECD,(-64,a1)
	move.l	#$8C53674E,(-4,a1)
	move.l	#$3F300B30,(0,a1)
	move.l	#$CF767604,(4,a1)
	move.l	#$DD96A9C7,(8,a1)
	move.l	#$DD9C71AB,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l222:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b222
	dbra	d2,.l222
	cpusha	dc
	cinva	dc
	lea	($103283D).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m222:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b222
	dbra	d2,.m222
	bra.s	.o222
.b222:	move.l	#222,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o222:
	lea	($1031FFE).l,a0
	lea	($1032000).l,a1
	lea	($1031FC0).l,a2
	move.l	#$73D9AA61,(-64,a1)
	move.l	#$7AB7B3B8,(-4,a1)
	move.l	#$9E92FAFD,(0,a1)
	move.l	#$9D77506F,(4,a1)
	move.l	#$69598250,(8,a1)
	move.l	#$F9DEF1C9,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l223:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b223
	dbra	d2,.l223
	cpusha	dc
	cinva	dc
	lea	($1031FFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m223:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b223
	dbra	d2,.m223
	bra.s	.o223
.b223:	move.l	#223,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o223:
	lea	($103127F).l,a0
	lea	($1031280).l,a1
	lea	($1031240).l,a2
	move.l	#$31539587,(-64,a1)
	move.l	#$7C1E08B6,(-4,a1)
	move.l	#$A39F9685,(0,a1)
	move.l	#$0840F046,(4,a1)
	move.l	#$4D29DC1B,(8,a1)
	move.l	#$5C5A776B,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l224:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b224
	dbra	d2,.l224
	cpusha	dc
	cinva	dc
	lea	($103127F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m224:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b224
	dbra	d2,.m224
	bra.s	.o224
.b224:	move.l	#224,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o224:
	lea	($1032D3E).l,a0
	lea	($1032D40).l,a1
	lea	($1032D00).l,a2
	move.l	#$8E43D6AA,(-64,a1)
	move.l	#$B4965934,(-4,a1)
	move.l	#$4B982368,(0,a1)
	move.l	#$591FF480,(4,a1)
	move.l	#$E398909E,(8,a1)
	move.l	#$A3710153,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l225:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b225
	dbra	d2,.l225
	cpusha	dc
	cinva	dc
	lea	($1032D3E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m225:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b225
	dbra	d2,.m225
	bra.s	.o225
.b225:	move.l	#225,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o225:
	lea	($10312F8).l,a0
	lea	($1031300).l,a1
	lea	($10312C0).l,a2
	move.l	#$D80A95D0,(-64,a1)
	move.l	#$190C97FC,(-4,a1)
	move.l	#$CE5CBB2D,(0,a1)
	move.l	#$965A6289,(4,a1)
	move.l	#$F77A454C,(8,a1)
	move.l	#$4FE95E47,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.b	(-1,a1),d3
	move.w	d3,(20,a1)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l226:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b226
	dbra	d2,.l226
	cpusha	dc
	cinva	dc
	lea	($10312F8).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m226:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b226
	dbra	d2,.m226
	bra.s	.o226
.b226:	move.l	#226,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o226:
	lea	($1032FBE).l,a0
	lea	($1032FC0).l,a1
	lea	($1032F80).l,a2
	move.l	#$E8A91158,(-64,a1)
	move.l	#$66A5810C,(-4,a1)
	move.l	#$359C66C4,(0,a1)
	move.l	#$AFFB956E,(4,a1)
	move.l	#$3C4776BE,(8,a1)
	move.l	#$5D4C16F8,(60,a1)
	nop
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l227:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b227
	dbra	d2,.l227
	cpusha	dc
	cinva	dc
	lea	($1032FBE).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m227:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b227
	dbra	d2,.m227
	bra.s	.o227
.b227:	move.l	#227,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o227:
	lea	($1032C7D).l,a0
	lea	($1032C80).l,a1
	lea	($1032C40).l,a2
	move.l	#$DC620BCE,(-64,a1)
	move.l	#$6B0E3771,(-4,a1)
	move.l	#$54B2CF67,(0,a1)
	move.l	#$D92213D7,(4,a1)
	move.l	#$0AAF115C,(8,a1)
	move.l	#$923F76F3,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l228:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b228
	dbra	d2,.l228
	cpusha	dc
	cinva	dc
	lea	($1032C7D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m228:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b228
	dbra	d2,.m228
	bra.s	.o228
.b228:	move.l	#228,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o228:
	lea	($10329BF).l,a0
	lea	($10329C0).l,a1
	lea	($1032980).l,a2
	move.l	#$D6904721,(-64,a1)
	move.l	#$B9E542EA,(-4,a1)
	move.l	#$D0BA0989,(0,a1)
	move.l	#$A3AF0DA7,(4,a1)
	move.l	#$DDF11F65,(8,a1)
	move.l	#$381210B5,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l229:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b229
	dbra	d2,.l229
	cpusha	dc
	cinva	dc
	lea	($10329BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m229:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b229
	dbra	d2,.m229
	bra.s	.o229
.b229:	move.l	#229,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o229:
	lea	($1032B7E).l,a0
	lea	($1032B80).l,a1
	lea	($1032B40).l,a2
	move.l	#$D79831E5,(-64,a1)
	move.l	#$F111B3E5,(-4,a1)
	move.l	#$84E2931F,(0,a1)
	move.l	#$CA7347EA,(4,a1)
	move.l	#$95CED896,(8,a1)
	move.l	#$BB61DA76,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l230:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b230
	dbra	d2,.l230
	cpusha	dc
	cinva	dc
	lea	($1032B7E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m230:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b230
	dbra	d2,.m230
	bra.s	.o230
.b230:	move.l	#230,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o230:
	lea	($1030DBF).l,a0
	lea	($1030DC0).l,a1
	lea	($1030D80).l,a2
	move.l	#$78485F90,(-64,a1)
	move.l	#$C4DBC516,(-4,a1)
	move.l	#$14730728,(0,a1)
	move.l	#$67949852,(4,a1)
	move.l	#$70442BC3,(8,a1)
	move.l	#$1FEB1093,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l231:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b231
	dbra	d2,.l231
	cpusha	dc
	cinva	dc
	lea	($1030DBF).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m231:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b231
	dbra	d2,.m231
	bra.s	.o231
.b231:	move.l	#231,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o231:
	lea	($1031039).l,a0
	lea	($1031040).l,a1
	lea	($1031000).l,a2
	move.l	#$F7CC6485,(-64,a1)
	move.l	#$2F9E2B7F,(-4,a1)
	move.l	#$7576026E,(0,a1)
	move.l	#$62B62A2F,(4,a1)
	move.l	#$C1D0E061,(8,a1)
	move.l	#$916DF909,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.x	fp3,(a0)
	nop
	move.l	(-2,a1),d4
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l232:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b232
	dbra	d2,.l232
	cpusha	dc
	cinva	dc
	lea	($1031039).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m232:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b232
	dbra	d2,.m232
	bra.s	.o232
.b232:	move.l	#232,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o232:
	lea	($10304FD).l,a0
	lea	($1030500).l,a1
	lea	($10304C0).l,a2
	move.l	#$664FB7A6,(-64,a1)
	move.l	#$14C6BF7D,(-4,a1)
	move.l	#$304F973C,(0,a1)
	move.l	#$7FC69A89,(4,a1)
	move.l	#$BB4EF594,(8,a1)
	move.l	#$9BEBCD13,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l233:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b233
	dbra	d2,.l233
	cpusha	dc
	cinva	dc
	lea	($10304FD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m233:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b233
	dbra	d2,.m233
	bra.s	.o233
.b233:	move.l	#233,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o233:
	lea	($1031FFF).l,a0
	lea	($1032000).l,a1
	lea	($1031FC0).l,a2
	move.l	#$1C52589A,(-64,a1)
	move.l	#$96CC93C9,(-4,a1)
	move.l	#$8B712D92,(0,a1)
	move.l	#$FCC2EB5A,(4,a1)
	move.l	#$9832544F,(8,a1)
	move.l	#$5543A9F9,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l234:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b234
	dbra	d2,.l234
	cpusha	dc
	cinva	dc
	lea	($1031FFF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m234:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b234
	dbra	d2,.m234
	bra.s	.o234
.b234:	move.l	#234,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o234:
	lea	($1032FFB).l,a0
	lea	($1033000).l,a1
	lea	($1032FC0).l,a2
	move.l	#$438BAE22,(-64,a1)
	move.l	#$90F243E6,(-4,a1)
	move.l	#$438C63F7,(0,a1)
	move.l	#$FDDDB48F,(4,a1)
	move.l	#$075DEC3B,(8,a1)
	move.l	#$DD90BE8B,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	nop
	move.l	(a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l235:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b235
	dbra	d2,.l235
	cpusha	dc
	cinva	dc
	lea	($1032FFB).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m235:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b235
	dbra	d2,.m235
	bra.s	.o235
.b235:	move.l	#235,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o235:
	lea	($103247B).l,a0
	lea	($1032480).l,a1
	lea	($1032440).l,a2
	move.l	#$C7380710,(-64,a1)
	move.l	#$89E652D4,(-4,a1)
	move.l	#$76841855,(0,a1)
	move.l	#$4E1B3176,(4,a1)
	move.l	#$B2E040F3,(8,a1)
	move.l	#$E5342B47,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.b	(-1,a1),d3
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l236:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b236
	dbra	d2,.l236
	cpusha	dc
	cinva	dc
	lea	($103247B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m236:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b236
	dbra	d2,.m236
	bra.s	.o236
.b236:	move.l	#236,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o236:
	lea	($10312FF).l,a0
	lea	($1031300).l,a1
	lea	($10312C0).l,a2
	move.l	#$C7E73DE8,(-64,a1)
	move.l	#$659F080E,(-4,a1)
	move.l	#$C29BAF36,(0,a1)
	move.l	#$0FC35915,(4,a1)
	move.l	#$8AF4C401,(8,a1)
	move.l	#$674F87C9,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l237:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b237
	dbra	d2,.l237
	cpusha	dc
	cinva	dc
	lea	($10312FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m237:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b237
	dbra	d2,.m237
	bra.s	.o237
.b237:	move.l	#237,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o237:
	lea	($10306BE).l,a0
	lea	($10306C0).l,a1
	lea	($1030680).l,a2
	move.l	#$13DCB65E,(-64,a1)
	move.l	#$D6D3CA9A,(-4,a1)
	move.l	#$A45EA4CE,(0,a1)
	move.l	#$09F030D0,(4,a1)
	move.l	#$BCF81B12,(8,a1)
	move.l	#$DF97F00C,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp2,(a0)
	nop
	move.l	(a1),d3
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l238:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b238
	dbra	d2,.l238
	cpusha	dc
	cinva	dc
	lea	($10306BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m238:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b238
	dbra	d2,.m238
	bra.s	.o238
.b238:	move.l	#238,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o238:
	lea	($1030D7B).l,a0
	lea	($1030D80).l,a1
	lea	($1030D40).l,a2
	move.l	#$96465B89,(-64,a1)
	move.l	#$3A145289,(-4,a1)
	move.l	#$EA3F050F,(0,a1)
	move.l	#$199C5DEF,(4,a1)
	move.l	#$A991D3B4,(8,a1)
	move.l	#$958B5416,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l239:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b239
	dbra	d2,.l239
	cpusha	dc
	cinva	dc
	lea	($1030D7B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m239:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b239
	dbra	d2,.m239
	bra.s	.o239
.b239:	move.l	#239,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o239:
	lea	($103187E).l,a0
	lea	($1031880).l,a1
	lea	($1031840).l,a2
	move.l	#$E9369B1F,(-64,a1)
	move.l	#$07EAED18,(-4,a1)
	move.l	#$E53458EB,(0,a1)
	move.l	#$5F4A35F5,(4,a1)
	move.l	#$2209E1F5,(8,a1)
	move.l	#$F8D98929,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.x	fp0,(a0)
	move.b	(-1,a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l240:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b240
	dbra	d2,.l240
	cpusha	dc
	cinva	dc
	lea	($103187E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m240:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b240
	dbra	d2,.m240
	bra.s	.o240
.b240:	move.l	#240,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o240:
	lea	($103047F).l,a0
	lea	($1030480).l,a1
	lea	($1030440).l,a2
	move.l	#$40E1522A,(-64,a1)
	move.l	#$C692A31C,(-4,a1)
	move.l	#$E1C04D42,(0,a1)
	move.l	#$12366543,(4,a1)
	move.l	#$BA136145,(8,a1)
	move.l	#$7DD0AE57,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l241:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b241
	dbra	d2,.l241
	cpusha	dc
	cinva	dc
	lea	($103047F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m241:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b241
	dbra	d2,.m241
	bra.s	.o241
.b241:	move.l	#241,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o241:
	lea	($1030BFF).l,a0
	lea	($1030C00).l,a1
	lea	($1030BC0).l,a2
	move.l	#$A4568104,(-64,a1)
	move.l	#$C67342DD,(-4,a1)
	move.l	#$2BFB4032,(0,a1)
	move.l	#$4CB4FAA2,(4,a1)
	move.l	#$EC771DDE,(8,a1)
	move.l	#$E46A04D4,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l242:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b242
	dbra	d2,.l242
	cpusha	dc
	cinva	dc
	lea	($1030BFF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m242:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b242
	dbra	d2,.m242
	bra.s	.o242
.b242:	move.l	#242,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o242:
	lea	($1031CBE).l,a0
	lea	($1031CC0).l,a1
	lea	($1031C80).l,a2
	move.l	#$CC05B514,(-64,a1)
	move.l	#$8BE0C0EC,(-4,a1)
	move.l	#$629E24BF,(0,a1)
	move.l	#$883F8FB8,(4,a1)
	move.l	#$7790008F,(8,a1)
	move.l	#$B32EC0D3,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l243:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b243
	dbra	d2,.l243
	cpusha	dc
	cinva	dc
	lea	($1031CBE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m243:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b243
	dbra	d2,.m243
	bra.s	.o243
.b243:	move.l	#243,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o243:
	lea	($1030D3F).l,a0
	lea	($1030D40).l,a1
	lea	($1030D00).l,a2
	move.l	#$0B4F1F77,(-64,a1)
	move.l	#$4C9C757A,(-4,a1)
	move.l	#$2E74FB3C,(0,a1)
	move.l	#$8A8CF4E9,(4,a1)
	move.l	#$9938D5AB,(8,a1)
	move.l	#$3A6A6A8E,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l244:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b244
	dbra	d2,.l244
	cpusha	dc
	cinva	dc
	lea	($1030D3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m244:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b244
	dbra	d2,.m244
	bra.s	.o244
.b244:	move.l	#244,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o244:
	lea	($1031ABE).l,a0
	lea	($1031AC0).l,a1
	lea	($1031A80).l,a2
	move.l	#$8BB05D1F,(-64,a1)
	move.l	#$F1DDF0A4,(-4,a1)
	move.l	#$55B085B1,(0,a1)
	move.l	#$8D32F7A1,(4,a1)
	move.l	#$80525003,(8,a1)
	move.l	#$1ADADFA6,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	move.l	(-2,a1),d4
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l245:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b245
	dbra	d2,.l245
	cpusha	dc
	cinva	dc
	lea	($1031ABE).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m245:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b245
	dbra	d2,.m245
	bra.s	.o245
.b245:	move.l	#245,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o245:
	lea	($10313BD).l,a0
	lea	($10313C0).l,a1
	lea	($1031380).l,a2
	move.l	#$AD70C968,(-64,a1)
	move.l	#$EFB2B072,(-4,a1)
	move.l	#$BE8AA372,(0,a1)
	move.l	#$8325E849,(4,a1)
	move.l	#$B0DD396C,(8,a1)
	move.l	#$2D240EB4,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l246:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b246
	dbra	d2,.l246
	cpusha	dc
	cinva	dc
	lea	($10313BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m246:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b246
	dbra	d2,.m246
	bra.s	.o246
.b246:	move.l	#246,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o246:
	lea	($1031F3D).l,a0
	lea	($1031F40).l,a1
	lea	($1031F00).l,a2
	move.l	#$FB083C7B,(-64,a1)
	move.l	#$91FAF916,(-4,a1)
	move.l	#$89780DC0,(0,a1)
	move.l	#$340C5412,(4,a1)
	move.l	#$6BFEA4ED,(8,a1)
	move.l	#$B2E42F73,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l247:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b247
	dbra	d2,.l247
	cpusha	dc
	cinva	dc
	lea	($1031F3D).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m247:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b247
	dbra	d2,.m247
	bra.s	.o247
.b247:	move.l	#247,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o247:
	lea	($10311FF).l,a0
	lea	($1031200).l,a1
	lea	($10311C0).l,a2
	move.l	#$D92F8866,(-64,a1)
	move.l	#$B09D2887,(-4,a1)
	move.l	#$9113F993,(0,a1)
	move.l	#$5CD72C0A,(4,a1)
	move.l	#$CD115D4B,(8,a1)
	move.l	#$79EFC112,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l248:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b248
	dbra	d2,.l248
	cpusha	dc
	cinva	dc
	lea	($10311FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m248:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b248
	dbra	d2,.m248
	bra.s	.o248
.b248:	move.l	#248,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o248:
	lea	($103257F).l,a0
	lea	($1032580).l,a1
	lea	($1032540).l,a2
	move.l	#$90F44228,(-64,a1)
	move.l	#$E1C79683,(-4,a1)
	move.l	#$CC12237F,(0,a1)
	move.l	#$CDF4E0C8,(4,a1)
	move.l	#$E391575E,(8,a1)
	move.l	#$1DBD7913,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l249:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b249
	dbra	d2,.l249
	cpusha	dc
	cinva	dc
	lea	($103257F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m249:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b249
	dbra	d2,.m249
	bra.s	.o249
.b249:	move.l	#249,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o249:
	lea	($1031CFD).l,a0
	lea	($1031D00).l,a1
	lea	($1031CC0).l,a2
	move.l	#$D353844F,(-64,a1)
	move.l	#$7E37C4E8,(-4,a1)
	move.l	#$393D1C6B,(0,a1)
	move.l	#$26020260,(4,a1)
	move.l	#$2EF06AC7,(8,a1)
	move.l	#$F1E79AFF,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.s	fp1,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l250:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b250
	dbra	d2,.l250
	cpusha	dc
	cinva	dc
	lea	($1031CFD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m250:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b250
	dbra	d2,.m250
	bra.s	.o250
.b250:	move.l	#250,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o250:
	lea	($103133E).l,a0
	lea	($1031340).l,a1
	lea	($1031300).l,a2
	move.l	#$A8F572E1,(-64,a1)
	move.l	#$258186D1,(-4,a1)
	move.l	#$0426F458,(0,a1)
	move.l	#$F647B95A,(4,a1)
	move.l	#$B062DFDD,(8,a1)
	move.l	#$25C490E7,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l251:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b251
	dbra	d2,.l251
	cpusha	dc
	cinva	dc
	lea	($103133E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m251:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b251
	dbra	d2,.m251
	bra.s	.o251
.b251:	move.l	#251,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o251:
	lea	($1030AFD).l,a0
	lea	($1030B00).l,a1
	lea	($1030AC0).l,a2
	move.l	#$411AB6C6,(-64,a1)
	move.l	#$0583ED3E,(-4,a1)
	move.l	#$B71CC36B,(0,a1)
	move.l	#$0B1913DE,(4,a1)
	move.l	#$369F9995,(8,a1)
	move.l	#$82576018,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l252:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b252
	dbra	d2,.l252
	cpusha	dc
	cinva	dc
	lea	($1030AFD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m252:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b252
	dbra	d2,.m252
	bra.s	.o252
.b252:	move.l	#252,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o252:
	lea	($103163F).l,a0
	lea	($1031640).l,a1
	lea	($1031600).l,a2
	move.l	#$50F07B29,(-64,a1)
	move.l	#$9EB9E117,(-4,a1)
	move.l	#$2E272192,(0,a1)
	move.l	#$E0BE3A98,(4,a1)
	move.l	#$6FE3BA95,(8,a1)
	move.l	#$F1EC44CB,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.l	(a1),d3
	move.l	(-2,a1),d4
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l253:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b253
	dbra	d2,.l253
	cpusha	dc
	cinva	dc
	lea	($103163F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m253:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b253
	dbra	d2,.m253
	bra.s	.o253
.b253:	move.l	#253,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o253:
	lea	($1031F7B).l,a0
	lea	($1031F80).l,a1
	lea	($1031F40).l,a2
	move.l	#$96508E49,(-64,a1)
	move.l	#$BFB734D2,(-4,a1)
	move.l	#$DD94DA57,(0,a1)
	move.l	#$941D30A0,(4,a1)
	move.l	#$8ECE2780,(8,a1)
	move.l	#$B5AA9034,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	move.w	d3,(20,a1)
	move.b	(-1,a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l254:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b254
	dbra	d2,.l254
	cpusha	dc
	cinva	dc
	lea	($1031F7B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m254:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b254
	dbra	d2,.m254
	bra.s	.o254
.b254:	move.l	#254,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o254:
	lea	($1031EFC).l,a0
	lea	($1031F00).l,a1
	lea	($1031EC0).l,a2
	move.l	#$4FE5874D,(-64,a1)
	move.l	#$0398C02B,(-4,a1)
	move.l	#$BC9D258A,(0,a1)
	move.l	#$9C58C6D6,(4,a1)
	move.l	#$0C6CF2CA,(8,a1)
	move.l	#$969F041C,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.w	d3,(20,a1)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l255:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b255
	dbra	d2,.l255
	cpusha	dc
	cinva	dc
	lea	($1031EFC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m255:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b255
	dbra	d2,.m255
	bra.s	.o255
.b255:	move.l	#255,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o255:
	lea	($10319BD).l,a0
	lea	($10319C0).l,a1
	lea	($1031980).l,a2
	move.l	#$106E5A26,(-64,a1)
	move.l	#$14442251,(-4,a1)
	move.l	#$52FCAEC0,(0,a1)
	move.l	#$4CECC349,(4,a1)
	move.l	#$EA5F2C65,(8,a1)
	move.l	#$BB1A6291,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l256:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b256
	dbra	d2,.l256
	cpusha	dc
	cinva	dc
	lea	($10319BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m256:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b256
	dbra	d2,.m256
	bra.s	.o256
.b256:	move.l	#256,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o256:
	lea	($1032DBD).l,a0
	lea	($1032DC0).l,a1
	lea	($1032D80).l,a2
	move.l	#$307174AD,(-64,a1)
	move.l	#$37C95C4C,(-4,a1)
	move.l	#$BAE6B501,(0,a1)
	move.l	#$BD652052,(4,a1)
	move.l	#$EC6B15FD,(8,a1)
	move.l	#$1CDAD382,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.s	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l257:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b257
	dbra	d2,.l257
	cpusha	dc
	cinva	dc
	lea	($1032DBD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m257:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b257
	dbra	d2,.m257
	bra.s	.o257
.b257:	move.l	#257,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o257:
	lea	($10306BD).l,a0
	lea	($10306C0).l,a1
	lea	($1030680).l,a2
	move.l	#$811E13F2,(-64,a1)
	move.l	#$45B7D3DD,(-4,a1)
	move.l	#$21CAE1FF,(0,a1)
	move.l	#$A9C1AEBF,(4,a1)
	move.l	#$9CBA928B,(8,a1)
	move.l	#$AD1D6CBA,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l258:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b258
	dbra	d2,.l258
	cpusha	dc
	cinva	dc
	lea	($10306BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m258:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b258
	dbra	d2,.m258
	bra.s	.o258
.b258:	move.l	#258,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o258:
	lea	($103253D).l,a0
	lea	($1032540).l,a1
	lea	($1032500).l,a2
	move.l	#$C191B74D,(-64,a1)
	move.l	#$546EC18A,(-4,a1)
	move.l	#$F9CD7599,(0,a1)
	move.l	#$7A9161E8,(4,a1)
	move.l	#$81D06F2A,(8,a1)
	move.l	#$E29B1008,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.d	fp2,(a0)
	move.l	(a1),d3
	nop
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l259:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b259
	dbra	d2,.l259
	cpusha	dc
	cinva	dc
	lea	($103253D).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m259:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b259
	dbra	d2,.m259
	bra.s	.o259
.b259:	move.l	#259,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o259:
	lea	($1032F3E).l,a0
	lea	($1032F40).l,a1
	lea	($1032F00).l,a2
	move.l	#$DC9A5B60,(-64,a1)
	move.l	#$CB0F0BC2,(-4,a1)
	move.l	#$0299BE95,(0,a1)
	move.l	#$71A0A395,(4,a1)
	move.l	#$07BC3C9B,(8,a1)
	move.l	#$23922E43,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l260:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b260
	dbra	d2,.l260
	cpusha	dc
	cinva	dc
	lea	($1032F3E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m260:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b260
	dbra	d2,.m260
	bra.s	.o260
.b260:	move.l	#260,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o260:
	lea	($103043F).l,a0
	lea	($1030440).l,a1
	lea	($1030400).l,a2
	move.l	#$B1E33461,(-64,a1)
	move.l	#$CA3EC2E6,(-4,a1)
	move.l	#$1C0E0A42,(0,a1)
	move.l	#$F00DACD0,(4,a1)
	move.l	#$55734D68,(8,a1)
	move.l	#$B01F4046,(60,a1)
	nop
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l261:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b261
	dbra	d2,.l261
	cpusha	dc
	cinva	dc
	lea	($103043F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m261:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b261
	dbra	d2,.m261
	bra.s	.o261
.b261:	move.l	#261,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o261:
	lea	($1032BFD).l,a0
	lea	($1032C00).l,a1
	lea	($1032BC0).l,a2
	move.l	#$B898CBDD,(-64,a1)
	move.l	#$C70A51CF,(-4,a1)
	move.l	#$88B46BC3,(0,a1)
	move.l	#$1B62CD70,(4,a1)
	move.l	#$D32C2B4B,(8,a1)
	move.l	#$18598C78,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l262:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b262
	dbra	d2,.l262
	cpusha	dc
	cinva	dc
	lea	($1032BFD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m262:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b262
	dbra	d2,.m262
	bra.s	.o262
.b262:	move.l	#262,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o262:
	lea	($10326BC).l,a0
	lea	($10326C0).l,a1
	lea	($1032680).l,a2
	move.l	#$9DC2D350,(-64,a1)
	move.l	#$074F4C62,(-4,a1)
	move.l	#$325FB26C,(0,a1)
	move.l	#$02E11AE0,(4,a1)
	move.l	#$8B39AA3C,(8,a1)
	move.l	#$B3285E77,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l263:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b263
	dbra	d2,.l263
	cpusha	dc
	cinva	dc
	lea	($10326BC).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m263:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b263
	dbra	d2,.m263
	bra.s	.o263
.b263:	move.l	#263,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o263:
	lea	($10301FE).l,a0
	lea	($1030200).l,a1
	lea	($10301C0).l,a2
	move.l	#$0A043310,(-64,a1)
	move.l	#$FD6879C5,(-4,a1)
	move.l	#$D54E8050,(0,a1)
	move.l	#$EDC437DD,(4,a1)
	move.l	#$9437C0F9,(8,a1)
	move.l	#$A4714DF7,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	nop
	move.b	(-1,a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l264:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b264
	dbra	d2,.l264
	cpusha	dc
	cinva	dc
	lea	($10301FE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m264:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b264
	dbra	d2,.m264
	bra.s	.o264
.b264:	move.l	#264,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o264:
	lea	($1030AB5).l,a0
	lea	($1030AC0).l,a1
	lea	($1030A80).l,a2
	move.l	#$A8616CC3,(-64,a1)
	move.l	#$9AFFE688,(-4,a1)
	move.l	#$9CA06FA6,(0,a1)
	move.l	#$BD4F7574,(4,a1)
	move.l	#$7F8363F8,(8,a1)
	move.l	#$08519A5F,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.l	(a1),d3
	move.w	d3,(20,a1)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l265:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b265
	dbra	d2,.l265
	cpusha	dc
	cinva	dc
	lea	($1030AB5).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m265:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b265
	dbra	d2,.m265
	bra.s	.o265
.b265:	move.l	#265,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o265:
	lea	($1030F3F).l,a0
	lea	($1030F40).l,a1
	lea	($1030F00).l,a2
	move.l	#$1CF4E8A5,(-64,a1)
	move.l	#$91F18557,(-4,a1)
	move.l	#$584CB49C,(0,a1)
	move.l	#$34378905,(4,a1)
	move.l	#$03DA0029,(8,a1)
	move.l	#$EDB5EE89,(60,a1)
	nop
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l266:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b266
	dbra	d2,.l266
	cpusha	dc
	cinva	dc
	lea	($1030F3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m266:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b266
	dbra	d2,.m266
	bra.s	.o266
.b266:	move.l	#266,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o266:
	lea	($1032EBD).l,a0
	lea	($1032EC0).l,a1
	lea	($1032E80).l,a2
	move.l	#$7409DA42,(-64,a1)
	move.l	#$03B50002,(-4,a1)
	move.l	#$09FF9897,(0,a1)
	move.l	#$9CAD9FBB,(4,a1)
	move.l	#$CAEF4305,(8,a1)
	move.l	#$7AFDE7D0,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	move.w	d3,(20,a1)
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l267:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b267
	dbra	d2,.l267
	cpusha	dc
	cinva	dc
	lea	($1032EBD).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m267:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b267
	dbra	d2,.m267
	bra.s	.o267
.b267:	move.l	#267,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o267:
	lea	($10321BF).l,a0
	lea	($10321C0).l,a1
	lea	($1032180).l,a2
	move.l	#$9717233A,(-64,a1)
	move.l	#$F3862A2C,(-4,a1)
	move.l	#$4AF9A805,(0,a1)
	move.l	#$168A0B5C,(4,a1)
	move.l	#$5F3CD0DE,(8,a1)
	move.l	#$94C29070,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.l	(a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l268:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b268
	dbra	d2,.l268
	cpusha	dc
	cinva	dc
	lea	($10321BF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m268:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b268
	dbra	d2,.m268
	bra.s	.o268
.b268:	move.l	#268,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o268:
	lea	($103213E).l,a0
	lea	($1032140).l,a1
	lea	($1032100).l,a2
	move.l	#$059B665A,(-64,a1)
	move.l	#$9C69B159,(-4,a1)
	move.l	#$43785F60,(0,a1)
	move.l	#$B1599EB5,(4,a1)
	move.l	#$86ED5886,(8,a1)
	move.l	#$C9F1CBB9,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp2,(a0)
	nop
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l269:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b269
	dbra	d2,.l269
	cpusha	dc
	cinva	dc
	lea	($103213E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m269:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b269
	dbra	d2,.m269
	bra.s	.o269
.b269:	move.l	#269,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o269:
	lea	($1032E7F).l,a0
	lea	($1032E80).l,a1
	lea	($1032E40).l,a2
	move.l	#$F70A831C,(-64,a1)
	move.l	#$80516D7F,(-4,a1)
	move.l	#$575A82A3,(0,a1)
	move.l	#$6DD617B0,(4,a1)
	move.l	#$D557C1FF,(8,a1)
	move.l	#$DCE26719,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l270:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b270
	dbra	d2,.l270
	cpusha	dc
	cinva	dc
	lea	($1032E7F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m270:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b270
	dbra	d2,.m270
	bra.s	.o270
.b270:	move.l	#270,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o270:
	lea	($103057D).l,a0
	lea	($1030580).l,a1
	lea	($1030540).l,a2
	move.l	#$799C4383,(-64,a1)
	move.l	#$D7DC5F06,(-4,a1)
	move.l	#$2487B11A,(0,a1)
	move.l	#$50BAD99F,(4,a1)
	move.l	#$81CC0861,(8,a1)
	move.l	#$15F3664C,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l271:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b271
	dbra	d2,.l271
	cpusha	dc
	cinva	dc
	lea	($103057D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m271:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b271
	dbra	d2,.m271
	bra.s	.o271
.b271:	move.l	#271,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o271:
	lea	($103277F).l,a0
	lea	($1032780).l,a1
	lea	($1032740).l,a2
	move.l	#$FB383366,(-64,a1)
	move.l	#$5A0922A5,(-4,a1)
	move.l	#$E3C5A9B0,(0,a1)
	move.l	#$2929D8A0,(4,a1)
	move.l	#$0DEF2A80,(8,a1)
	move.l	#$1B45CECE,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l272:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b272
	dbra	d2,.l272
	cpusha	dc
	cinva	dc
	lea	($103277F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m272:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b272
	dbra	d2,.m272
	bra.s	.o272
.b272:	move.l	#272,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o272:
	lea	($1032A3B).l,a0
	lea	($1032A40).l,a1
	lea	($1032A00).l,a2
	move.l	#$DE7A446D,(-64,a1)
	move.l	#$32FAF57B,(-4,a1)
	move.l	#$BB6866B1,(0,a1)
	move.l	#$E6DA7063,(4,a1)
	move.l	#$A0BD68EB,(8,a1)
	move.l	#$DFD279B3,(60,a1)
	nop
	fmove.d	fp2,(a0)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l273:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b273
	dbra	d2,.l273
	cpusha	dc
	cinva	dc
	lea	($1032A3B).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m273:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b273
	dbra	d2,.m273
	bra.s	.o273
.b273:	move.l	#273,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o273:
	lea	($103063F).l,a0
	lea	($1030640).l,a1
	lea	($1030600).l,a2
	move.l	#$7373E139,(-64,a1)
	move.l	#$723A9D01,(-4,a1)
	move.l	#$D88C23B3,(0,a1)
	move.l	#$3E622B78,(4,a1)
	move.l	#$62DF1534,(8,a1)
	move.l	#$045CAEA7,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l274:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b274
	dbra	d2,.l274
	cpusha	dc
	cinva	dc
	lea	($103063F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m274:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b274
	dbra	d2,.m274
	bra.s	.o274
.b274:	move.l	#274,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o274:
	lea	($103203C).l,a0
	lea	($1032040).l,a1
	lea	($1032000).l,a2
	move.l	#$3EDCDB67,(-64,a1)
	move.l	#$0EF77229,(-4,a1)
	move.l	#$C8C2A155,(0,a1)
	move.l	#$F4482C68,(4,a1)
	move.l	#$C87FF2A9,(8,a1)
	move.l	#$15196034,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l275:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b275
	dbra	d2,.l275
	cpusha	dc
	cinva	dc
	lea	($103203C).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m275:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b275
	dbra	d2,.m275
	bra.s	.o275
.b275:	move.l	#275,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o275:
	lea	($10327BF).l,a0
	lea	($10327C0).l,a1
	lea	($1032780).l,a2
	move.l	#$1E708533,(-64,a1)
	move.l	#$E395E408,(-4,a1)
	move.l	#$DD68902C,(0,a1)
	move.l	#$91EAD603,(4,a1)
	move.l	#$71873C0B,(8,a1)
	move.l	#$7208458E,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l276:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b276
	dbra	d2,.l276
	cpusha	dc
	cinva	dc
	lea	($10327BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m276:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b276
	dbra	d2,.m276
	bra.s	.o276
.b276:	move.l	#276,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o276:
	lea	($10311BB).l,a0
	lea	($10311C0).l,a1
	lea	($1031180).l,a2
	move.l	#$B7445DFB,(-64,a1)
	move.l	#$4C01F9C4,(-4,a1)
	move.l	#$1C2693A4,(0,a1)
	move.l	#$83CFAA8E,(4,a1)
	move.l	#$8F30A0D7,(8,a1)
	move.l	#$CD6C3B8E,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	move.w	d3,(20,a1)
	move.l	(-2,a1),d4
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l277:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b277
	dbra	d2,.l277
	cpusha	dc
	cinva	dc
	lea	($10311BB).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m277:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b277
	dbra	d2,.m277
	bra.s	.o277
.b277:	move.l	#277,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o277:
	lea	($1032DBF).l,a0
	lea	($1032DC0).l,a1
	lea	($1032D80).l,a2
	move.l	#$19C92686,(-64,a1)
	move.l	#$E0F6F13E,(-4,a1)
	move.l	#$C82F4859,(0,a1)
	move.l	#$B72D0542,(4,a1)
	move.l	#$CB5E96DD,(8,a1)
	move.l	#$47D5691B,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.s	fp3,(a0)
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l278:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b278
	dbra	d2,.l278
	cpusha	dc
	cinva	dc
	lea	($1032DBF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m278:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b278
	dbra	d2,.m278
	bra.s	.o278
.b278:	move.l	#278,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o278:
	lea	($103083E).l,a0
	lea	($1030840).l,a1
	lea	($1030800).l,a2
	move.l	#$5D43ED65,(-64,a1)
	move.l	#$41F3816C,(-4,a1)
	move.l	#$DB2D855C,(0,a1)
	move.l	#$A000B9F5,(4,a1)
	move.l	#$A4D8838B,(8,a1)
	move.l	#$88A4C126,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l279:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b279
	dbra	d2,.l279
	cpusha	dc
	cinva	dc
	lea	($103083E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m279:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b279
	dbra	d2,.m279
	bra.s	.o279
.b279:	move.l	#279,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o279:
	lea	($103143D).l,a0
	lea	($1031440).l,a1
	lea	($1031400).l,a2
	move.l	#$0B537FE2,(-64,a1)
	move.l	#$28CAE2BC,(-4,a1)
	move.l	#$77FA4A97,(0,a1)
	move.l	#$09AC00B7,(4,a1)
	move.l	#$A955D99A,(8,a1)
	move.l	#$F9CFA417,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l280:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b280
	dbra	d2,.l280
	cpusha	dc
	cinva	dc
	lea	($103143D).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m280:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b280
	dbra	d2,.m280
	bra.s	.o280
.b280:	move.l	#280,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o280:
	lea	($10312FE).l,a0
	lea	($1031300).l,a1
	lea	($10312C0).l,a2
	move.l	#$F5BA019D,(-64,a1)
	move.l	#$5456C066,(-4,a1)
	move.l	#$C79C7B93,(0,a1)
	move.l	#$78BAEDA0,(4,a1)
	move.l	#$DD22CE85,(8,a1)
	move.l	#$65BD0315,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.d	fp3,(a0)
	move.l	(-2,a1),d4
	nop
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l281:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b281
	dbra	d2,.l281
	cpusha	dc
	cinva	dc
	lea	($10312FE).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m281:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b281
	dbra	d2,.m281
	bra.s	.o281
.b281:	move.l	#281,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o281:
	lea	($10302BE).l,a0
	lea	($10302C0).l,a1
	lea	($1030280).l,a2
	move.l	#$46EDB539,(-64,a1)
	move.l	#$87A81A0D,(-4,a1)
	move.l	#$D7F5675A,(0,a1)
	move.l	#$B349E459,(4,a1)
	move.l	#$D79DE170,(8,a1)
	move.l	#$2EF6168B,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l282:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b282
	dbra	d2,.l282
	cpusha	dc
	cinva	dc
	lea	($10302BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m282:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b282
	dbra	d2,.m282
	bra.s	.o282
.b282:	move.l	#282,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o282:
	lea	($103307F).l,a0
	lea	($1033080).l,a1
	lea	($1033040).l,a2
	move.l	#$263D5248,(-64,a1)
	move.l	#$D6076BDA,(-4,a1)
	move.l	#$528B9824,(0,a1)
	move.l	#$96137EE0,(4,a1)
	move.l	#$657FAD5A,(8,a1)
	move.l	#$5CB43C77,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l283:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b283
	dbra	d2,.l283
	cpusha	dc
	cinva	dc
	lea	($103307F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m283:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b283
	dbra	d2,.m283
	bra.s	.o283
.b283:	move.l	#283,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o283:
	lea	($1030E3B).l,a0
	lea	($1030E40).l,a1
	lea	($1030E00).l,a2
	move.l	#$551BA858,(-64,a1)
	move.l	#$22C78674,(-4,a1)
	move.l	#$71236FBD,(0,a1)
	move.l	#$33A5D5C4,(4,a1)
	move.l	#$3421A78C,(8,a1)
	move.l	#$419A2981,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	move.l	(a1),d3
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l284:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b284
	dbra	d2,.l284
	cpusha	dc
	cinva	dc
	lea	($1030E3B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m284:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b284
	dbra	d2,.m284
	bra.s	.o284
.b284:	move.l	#284,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o284:
	lea	($103303D).l,a0
	lea	($1033040).l,a1
	lea	($1033000).l,a2
	move.l	#$386EDDC4,(-64,a1)
	move.l	#$9B9ADE50,(-4,a1)
	move.l	#$8445A3D1,(0,a1)
	move.l	#$54BAAA39,(4,a1)
	move.l	#$6751D1A1,(8,a1)
	move.l	#$ECECC8A8,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l285:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b285
	dbra	d2,.l285
	cpusha	dc
	cinva	dc
	lea	($103303D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m285:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b285
	dbra	d2,.m285
	bra.s	.o285
.b285:	move.l	#285,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o285:
	lea	($1030939).l,a0
	lea	($1030940).l,a1
	lea	($1030900).l,a2
	move.l	#$626D0437,(-64,a1)
	move.l	#$8294531F,(-4,a1)
	move.l	#$E56BB3C9,(0,a1)
	move.l	#$D659D294,(4,a1)
	move.l	#$B3DFF9AE,(8,a1)
	move.l	#$7C5C50B9,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp1,(a0)
	nop
	move.l	(-2,a1),d4
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l286:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b286
	dbra	d2,.l286
	cpusha	dc
	cinva	dc
	lea	($1030939).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m286:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b286
	dbra	d2,.m286
	bra.s	.o286
.b286:	move.l	#286,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o286:
	lea	($10325FF).l,a0
	lea	($1032600).l,a1
	lea	($10325C0).l,a2
	move.l	#$96AE9910,(-64,a1)
	move.l	#$5B2F708C,(-4,a1)
	move.l	#$8ADA540B,(0,a1)
	move.l	#$C3024002,(4,a1)
	move.l	#$392CD169,(8,a1)
	move.l	#$DD238499,(60,a1)
	nop
	fmove.w	fp2,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l287:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b287
	dbra	d2,.l287
	cpusha	dc
	cinva	dc
	lea	($10325FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m287:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b287
	dbra	d2,.m287
	bra.s	.o287
.b287:	move.l	#287,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o287:
	lea	($1033135).l,a0
	lea	($1033140).l,a1
	lea	($1033100).l,a2
	move.l	#$97B07B85,(-64,a1)
	move.l	#$EC1443A6,(-4,a1)
	move.l	#$2AFBD34A,(0,a1)
	move.l	#$5CCD0155,(4,a1)
	move.l	#$044C89B3,(8,a1)
	move.l	#$21BB21C4,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.x	fp0,(a0)
	move.l	(-2,a1),d4
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l288:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b288
	dbra	d2,.l288
	cpusha	dc
	cinva	dc
	lea	($1033135).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m288:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b288
	dbra	d2,.m288
	bra.s	.o288
.b288:	move.l	#288,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o288:
	lea	($103053F).l,a0
	lea	($1030540).l,a1
	lea	($1030500).l,a2
	move.l	#$36DB0B34,(-64,a1)
	move.l	#$BBB4AE8E,(-4,a1)
	move.l	#$F1686A2F,(0,a1)
	move.l	#$CFC960AA,(4,a1)
	move.l	#$28F987C4,(8,a1)
	move.l	#$4305488A,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l289:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b289
	dbra	d2,.l289
	cpusha	dc
	cinva	dc
	lea	($103053F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m289:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b289
	dbra	d2,.m289
	bra.s	.o289
.b289:	move.l	#289,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o289:
	lea	($103017F).l,a0
	lea	($1030180).l,a1
	lea	($1030140).l,a2
	move.l	#$1F2B7C0A,(-64,a1)
	move.l	#$CA972E26,(-4,a1)
	move.l	#$34BD9410,(0,a1)
	move.l	#$E3EB53AE,(4,a1)
	move.l	#$8532AD3D,(8,a1)
	move.l	#$E459698C,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l290:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b290
	dbra	d2,.l290
	cpusha	dc
	cinva	dc
	lea	($103017F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m290:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b290
	dbra	d2,.m290
	bra.s	.o290
.b290:	move.l	#290,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o290:
	lea	($103227C).l,a0
	lea	($1032280).l,a1
	lea	($1032240).l,a2
	move.l	#$69D1219F,(-64,a1)
	move.l	#$B5D65A6B,(-4,a1)
	move.l	#$61FB94EA,(0,a1)
	move.l	#$00AE7C38,(4,a1)
	move.l	#$04E10E89,(8,a1)
	move.l	#$E87D6BD3,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l291:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b291
	dbra	d2,.l291
	cpusha	dc
	cinva	dc
	lea	($103227C).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m291:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b291
	dbra	d2,.m291
	bra.s	.o291
.b291:	move.l	#291,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o291:
	lea	($1031ABF).l,a0
	lea	($1031AC0).l,a1
	lea	($1031A80).l,a2
	move.l	#$7BC9F2C2,(-64,a1)
	move.l	#$E0C7BAB6,(-4,a1)
	move.l	#$F8473DC8,(0,a1)
	move.l	#$A8A949F1,(4,a1)
	move.l	#$5DC7EB8D,(8,a1)
	move.l	#$AA6F029C,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	move.b	(-1,a1),d3
	move.b	(-1,a1),d3
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l292:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b292
	dbra	d2,.l292
	cpusha	dc
	cinva	dc
	lea	($1031ABF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m292:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b292
	dbra	d2,.m292
	bra.s	.o292
.b292:	move.l	#292,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o292:
	lea	($10307FC).l,a0
	lea	($1030800).l,a1
	lea	($10307C0).l,a2
	move.l	#$7D5E8A36,(-64,a1)
	move.l	#$18BAB30F,(-4,a1)
	move.l	#$8FD4A02E,(0,a1)
	move.l	#$298E259A,(4,a1)
	move.l	#$487B3FDC,(8,a1)
	move.l	#$01E4B259,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l293:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b293
	dbra	d2,.l293
	cpusha	dc
	cinva	dc
	lea	($10307FC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m293:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b293
	dbra	d2,.m293
	bra.s	.o293
.b293:	move.l	#293,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o293:
	lea	($1030C3B).l,a0
	lea	($1030C40).l,a1
	lea	($1030C00).l,a2
	move.l	#$58512351,(-64,a1)
	move.l	#$7317550D,(-4,a1)
	move.l	#$2A605B4D,(0,a1)
	move.l	#$84B300BE,(4,a1)
	move.l	#$AC320B5F,(8,a1)
	move.l	#$5EE1C6AE,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp0,(a0)
	move.l	(-2,a1),d4
	move.b	(-1,a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l294:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b294
	dbra	d2,.l294
	cpusha	dc
	cinva	dc
	lea	($1030C3B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m294:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b294
	dbra	d2,.m294
	bra.s	.o294
.b294:	move.l	#294,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o294:
	lea	($1030C7F).l,a0
	lea	($1030C80).l,a1
	lea	($1030C40).l,a2
	move.l	#$351F062C,(-64,a1)
	move.l	#$2551C061,(-4,a1)
	move.l	#$270D1F2B,(0,a1)
	move.l	#$1A94F40D,(4,a1)
	move.l	#$E37339CE,(8,a1)
	move.l	#$63C5984E,(60,a1)
	nop
	tst.l	(a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l295:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b295
	dbra	d2,.l295
	cpusha	dc
	cinva	dc
	lea	($1030C7F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m295:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b295
	dbra	d2,.m295
	bra.s	.o295
.b295:	move.l	#295,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o295:
	lea	($103183E).l,a0
	lea	($1031840).l,a1
	lea	($1031800).l,a2
	move.l	#$D2609E01,(-64,a1)
	move.l	#$1BF305CF,(-4,a1)
	move.l	#$429CCFF5,(0,a1)
	move.l	#$0C457CD2,(4,a1)
	move.l	#$D2C49069,(8,a1)
	move.l	#$4E86A004,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l296:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b296
	dbra	d2,.l296
	cpusha	dc
	cinva	dc
	lea	($103183E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m296:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b296
	dbra	d2,.m296
	bra.s	.o296
.b296:	move.l	#296,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o296:
	lea	($10311FD).l,a0
	lea	($1031200).l,a1
	lea	($10311C0).l,a2
	move.l	#$3C2FAA50,(-64,a1)
	move.l	#$7BD30DE5,(-4,a1)
	move.l	#$C8187F5A,(0,a1)
	move.l	#$3DCE7B87,(4,a1)
	move.l	#$30393042,(8,a1)
	move.l	#$33FBAD28,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l297:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b297
	dbra	d2,.l297
	cpusha	dc
	cinva	dc
	lea	($10311FD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m297:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b297
	dbra	d2,.m297
	bra.s	.o297
.b297:	move.l	#297,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o297:
	lea	($103163D).l,a0
	lea	($1031640).l,a1
	lea	($1031600).l,a2
	move.l	#$EC4D9B26,(-64,a1)
	move.l	#$2AF27B3B,(-4,a1)
	move.l	#$9A0DF735,(0,a1)
	move.l	#$FFC045BA,(4,a1)
	move.l	#$D6554FDB,(8,a1)
	move.l	#$09F36D04,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.l	fp3,(a0)
	nop
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l298:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b298
	dbra	d2,.l298
	cpusha	dc
	cinva	dc
	lea	($103163D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m298:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b298
	dbra	d2,.m298
	bra.s	.o298
.b298:	move.l	#298,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o298:
	lea	($10323F7).l,a0
	lea	($1032400).l,a1
	lea	($10323C0).l,a2
	move.l	#$B988DD31,(-64,a1)
	move.l	#$2B4F58B1,(-4,a1)
	move.l	#$8DD69626,(0,a1)
	move.l	#$1CA6F1FF,(4,a1)
	move.l	#$53351617,(8,a1)
	move.l	#$82EA1C14,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l299:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b299
	dbra	d2,.l299
	cpusha	dc
	cinva	dc
	lea	($10323F7).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m299:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b299
	dbra	d2,.m299
	bra.s	.o299
.b299:	move.l	#299,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o299:
	lea	($2031F76).l,a0
	lea	($2031F80).l,a1
	lea	($2031F40).l,a2
	move.l	#$1D7069D9,(-64,a1)
	move.l	#$2C7EDF24,(-4,a1)
	move.l	#$A829D327,(0,a1)
	move.l	#$B8356B49,(4,a1)
	move.l	#$E87AD3CC,(8,a1)
	move.l	#$10FB4AE0,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l300:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b300
	dbra	d2,.l300
	cpusha	dc
	cinva	dc
	lea	($2031F76).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m300:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b300
	dbra	d2,.m300
	bra.s	.o300
.b300:	move.l	#300,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o300:
	lea	($2031D39).l,a0
	lea	($2031D40).l,a1
	lea	($2031D00).l,a2
	move.l	#$9235AACD,(-64,a1)
	move.l	#$0310FB93,(-4,a1)
	move.l	#$2DD92050,(0,a1)
	move.l	#$8A725F88,(4,a1)
	move.l	#$610CAC73,(8,a1)
	move.l	#$31F477C1,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l301:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b301
	dbra	d2,.l301
	cpusha	dc
	cinva	dc
	lea	($2031D39).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m301:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b301
	dbra	d2,.m301
	bra.s	.o301
.b301:	move.l	#301,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o301:
	lea	($20301BF).l,a0
	lea	($20301C0).l,a1
	lea	($2030180).l,a2
	move.l	#$A97DED52,(-64,a1)
	move.l	#$ABB1EA21,(-4,a1)
	move.l	#$204B707B,(0,a1)
	move.l	#$3BABBCB2,(4,a1)
	move.l	#$1A1959CB,(8,a1)
	move.l	#$A49F1A0C,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.w	fp2,(a0)
	nop
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l302:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b302
	dbra	d2,.l302
	cpusha	dc
	cinva	dc
	lea	($20301BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m302:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b302
	dbra	d2,.m302
	bra.s	.o302
.b302:	move.l	#302,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o302:
	lea	($203137D).l,a0
	lea	($2031380).l,a1
	lea	($2031340).l,a2
	move.l	#$F03C69A5,(-64,a1)
	move.l	#$7861A253,(-4,a1)
	move.l	#$39C4A69B,(0,a1)
	move.l	#$847FFDD1,(4,a1)
	move.l	#$CFB83B51,(8,a1)
	move.l	#$1AF491E3,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	move.l	(-2,a1),d4
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l303:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b303
	dbra	d2,.l303
	cpusha	dc
	cinva	dc
	lea	($203137D).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m303:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b303
	dbra	d2,.m303
	bra.s	.o303
.b303:	move.l	#303,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o303:
	lea	($2032D3F).l,a0
	lea	($2032D40).l,a1
	lea	($2032D00).l,a2
	move.l	#$BBE92726,(-64,a1)
	move.l	#$BF55D14A,(-4,a1)
	move.l	#$7534CDD4,(0,a1)
	move.l	#$9014A9AF,(4,a1)
	move.l	#$F4FA2FFD,(8,a1)
	move.l	#$A47425B8,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp2,(a0)
	nop
	move.b	(-1,a1),d3
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l304:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b304
	dbra	d2,.l304
	cpusha	dc
	cinva	dc
	lea	($2032D3F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m304:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b304
	dbra	d2,.m304
	bra.s	.o304
.b304:	move.l	#304,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o304:
	lea	($203137A).l,a0
	lea	($2031380).l,a1
	lea	($2031340).l,a2
	move.l	#$A9069929,(-64,a1)
	move.l	#$1F19DDA5,(-4,a1)
	move.l	#$2D0FBE96,(0,a1)
	move.l	#$1D2E50EE,(4,a1)
	move.l	#$1B4473B5,(8,a1)
	move.l	#$2B655B75,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.d	fp1,(a0)
	move.l	(-2,a1),d4
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l305:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b305
	dbra	d2,.l305
	cpusha	dc
	cinva	dc
	lea	($203137A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m305:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b305
	dbra	d2,.m305
	bra.s	.o305
.b305:	move.l	#305,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o305:
	lea	($20320B7).l,a0
	lea	($20320C0).l,a1
	lea	($2032080).l,a2
	move.l	#$386DB138,(-64,a1)
	move.l	#$83987BCB,(-4,a1)
	move.l	#$40300A50,(0,a1)
	move.l	#$D84649A4,(4,a1)
	move.l	#$EE579CAC,(8,a1)
	move.l	#$1FEB507E,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l306:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b306
	dbra	d2,.l306
	cpusha	dc
	cinva	dc
	lea	($20320B7).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m306:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b306
	dbra	d2,.m306
	bra.s	.o306
.b306:	move.l	#306,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o306:
	lea	($20301FF).l,a0
	lea	($2030200).l,a1
	lea	($20301C0).l,a2
	move.l	#$23B76692,(-64,a1)
	move.l	#$EE54A2FB,(-4,a1)
	move.l	#$D8DA96DC,(0,a1)
	move.l	#$DA486B25,(4,a1)
	move.l	#$89E92693,(8,a1)
	move.l	#$55FA5B53,(60,a1)
	nop
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l307:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b307
	dbra	d2,.l307
	cpusha	dc
	cinva	dc
	lea	($20301FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m307:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b307
	dbra	d2,.m307
	bra.s	.o307
.b307:	move.l	#307,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o307:
	lea	($203057F).l,a0
	lea	($2030580).l,a1
	lea	($2030540).l,a2
	move.l	#$37BA5105,(-64,a1)
	move.l	#$FF5158C6,(-4,a1)
	move.l	#$694AFE93,(0,a1)
	move.l	#$1E4B84E1,(4,a1)
	move.l	#$6B5E91E8,(8,a1)
	move.l	#$E9F43806,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l308:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b308
	dbra	d2,.l308
	cpusha	dc
	cinva	dc
	lea	($203057F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m308:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b308
	dbra	d2,.m308
	bra.s	.o308
.b308:	move.l	#308,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o308:
	lea	($203267F).l,a0
	lea	($2032680).l,a1
	lea	($2032640).l,a2
	move.l	#$06BE29C2,(-64,a1)
	move.l	#$A54EB019,(-4,a1)
	move.l	#$151B199E,(0,a1)
	move.l	#$0AF313C5,(4,a1)
	move.l	#$A474CFA6,(8,a1)
	move.l	#$C0BB766A,(60,a1)
	nop
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l309:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b309
	dbra	d2,.l309
	cpusha	dc
	cinva	dc
	lea	($203267F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m309:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b309
	dbra	d2,.m309
	bra.s	.o309
.b309:	move.l	#309,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o309:
	lea	($203077E).l,a0
	lea	($2030780).l,a1
	lea	($2030740).l,a2
	move.l	#$6473ECDC,(-64,a1)
	move.l	#$072703A6,(-4,a1)
	move.l	#$4FBEC2CF,(0,a1)
	move.l	#$915596C1,(4,a1)
	move.l	#$926159FF,(8,a1)
	move.l	#$88A4D9A2,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.l	(-2,a1),d4
	nop
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l310:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b310
	dbra	d2,.l310
	cpusha	dc
	cinva	dc
	lea	($203077E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m310:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b310
	dbra	d2,.m310
	bra.s	.o310
.b310:	move.l	#310,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o310:
	lea	($2032CBF).l,a0
	lea	($2032CC0).l,a1
	lea	($2032C80).l,a2
	move.l	#$AAC42C5B,(-64,a1)
	move.l	#$61CA360C,(-4,a1)
	move.l	#$3206BFD5,(0,a1)
	move.l	#$1976D6E6,(4,a1)
	move.l	#$5F239598,(8,a1)
	move.l	#$8708413A,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l311:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b311
	dbra	d2,.l311
	cpusha	dc
	cinva	dc
	lea	($2032CBF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m311:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b311
	dbra	d2,.m311
	bra.s	.o311
.b311:	move.l	#311,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o311:
	lea	($203093F).l,a0
	lea	($2030940).l,a1
	lea	($2030900).l,a2
	move.l	#$E48B088F,(-64,a1)
	move.l	#$E1E97A58,(-4,a1)
	move.l	#$FBB38087,(0,a1)
	move.l	#$ADAC9C66,(4,a1)
	move.l	#$831328BE,(8,a1)
	move.l	#$44B558A7,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l312:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b312
	dbra	d2,.l312
	cpusha	dc
	cinva	dc
	lea	($203093F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m312:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b312
	dbra	d2,.m312
	bra.s	.o312
.b312:	move.l	#312,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o312:
	lea	($203283F).l,a0
	lea	($2032840).l,a1
	lea	($2032800).l,a2
	move.l	#$EB3502D1,(-64,a1)
	move.l	#$EFF7E5F4,(-4,a1)
	move.l	#$9653111B,(0,a1)
	move.l	#$6DB9112F,(4,a1)
	move.l	#$CA9D31AD,(8,a1)
	move.l	#$755EC7A2,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l313:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b313
	dbra	d2,.l313
	cpusha	dc
	cinva	dc
	lea	($203283F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m313:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b313
	dbra	d2,.m313
	bra.s	.o313
.b313:	move.l	#313,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o313:
	lea	($2031FBF).l,a0
	lea	($2031FC0).l,a1
	lea	($2031F80).l,a2
	move.l	#$73264D5A,(-64,a1)
	move.l	#$8105467C,(-4,a1)
	move.l	#$25871747,(0,a1)
	move.l	#$F81A3478,(4,a1)
	move.l	#$703B5967,(8,a1)
	move.l	#$063BEE7C,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.b	(-1,a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l314:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b314
	dbra	d2,.l314
	cpusha	dc
	cinva	dc
	lea	($2031FBF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m314:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b314
	dbra	d2,.m314
	bra.s	.o314
.b314:	move.l	#314,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o314:
	lea	($2031F75).l,a0
	lea	($2031F80).l,a1
	lea	($2031F40).l,a2
	move.l	#$1C0450E8,(-64,a1)
	move.l	#$E721A3F6,(-4,a1)
	move.l	#$05B64FD3,(0,a1)
	move.l	#$1BFF871F,(4,a1)
	move.l	#$9A631D3A,(8,a1)
	move.l	#$4AF4526C,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.l	(-2,a1),d4
	move.b	(-1,a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l315:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b315
	dbra	d2,.l315
	cpusha	dc
	cinva	dc
	lea	($2031F75).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m315:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b315
	dbra	d2,.m315
	bra.s	.o315
.b315:	move.l	#315,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o315:
	lea	($20323FF).l,a0
	lea	($2032400).l,a1
	lea	($20323C0).l,a2
	move.l	#$E306D8CA,(-64,a1)
	move.l	#$FFD09528,(-4,a1)
	move.l	#$6E9115A7,(0,a1)
	move.l	#$8D178A13,(4,a1)
	move.l	#$EE6C02F6,(8,a1)
	move.l	#$E8ABF3F6,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l316:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b316
	dbra	d2,.l316
	cpusha	dc
	cinva	dc
	lea	($20323FF).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m316:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b316
	dbra	d2,.m316
	bra.s	.o316
.b316:	move.l	#316,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o316:
	lea	($203033F).l,a0
	lea	($2030340).l,a1
	lea	($2030300).l,a2
	move.l	#$C2CF5A03,(-64,a1)
	move.l	#$2940AFE8,(-4,a1)
	move.l	#$35CB48E9,(0,a1)
	move.l	#$0AE7A6F9,(4,a1)
	move.l	#$3BC58D3C,(8,a1)
	move.l	#$6F07155D,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	move.l	(-2,a1),d4
	move.l	(a1),d3
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l317:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b317
	dbra	d2,.l317
	cpusha	dc
	cinva	dc
	lea	($203033F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m317:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b317
	dbra	d2,.m317
	bra.s	.o317
.b317:	move.l	#317,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o317:
	lea	($20312FE).l,a0
	lea	($2031300).l,a1
	lea	($20312C0).l,a2
	move.l	#$A286DF69,(-64,a1)
	move.l	#$D8962D8D,(-4,a1)
	move.l	#$7E6E5142,(0,a1)
	move.l	#$23FF9629,(4,a1)
	move.l	#$455C2864,(8,a1)
	move.l	#$BC95AD20,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	move.l	(a1),d3
	nop
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l318:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b318
	dbra	d2,.l318
	cpusha	dc
	cinva	dc
	lea	($20312FE).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m318:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b318
	dbra	d2,.m318
	bra.s	.o318
.b318:	move.l	#318,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o318:
	lea	($20303FF).l,a0
	lea	($2030400).l,a1
	lea	($20303C0).l,a2
	move.l	#$F0AF75A7,(-64,a1)
	move.l	#$B0CEC39D,(-4,a1)
	move.l	#$1FCBA885,(0,a1)
	move.l	#$4519930F,(4,a1)
	move.l	#$991FDD3F,(8,a1)
	move.l	#$7098860F,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l319:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b319
	dbra	d2,.l319
	cpusha	dc
	cinva	dc
	lea	($20303FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m319:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b319
	dbra	d2,.m319
	bra.s	.o319
.b319:	move.l	#319,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o319:
	lea	($20330BF).l,a0
	lea	($20330C0).l,a1
	lea	($2033080).l,a2
	move.l	#$154EC0E8,(-64,a1)
	move.l	#$C65912BC,(-4,a1)
	move.l	#$8F4CA2A7,(0,a1)
	move.l	#$BBEEE251,(4,a1)
	move.l	#$DFBFA8A0,(8,a1)
	move.l	#$1DA6E23D,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l320:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b320
	dbra	d2,.l320
	cpusha	dc
	cinva	dc
	lea	($20330BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m320:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b320
	dbra	d2,.m320
	bra.s	.o320
.b320:	move.l	#320,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o320:
	lea	($20322FF).l,a0
	lea	($2032300).l,a1
	lea	($20322C0).l,a2
	move.l	#$9B9B56F3,(-64,a1)
	move.l	#$13AF1BEE,(-4,a1)
	move.l	#$1D0659DE,(0,a1)
	move.l	#$D9C0BB4A,(4,a1)
	move.l	#$2FCABEFF,(8,a1)
	move.l	#$9F8DA27B,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l321:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b321
	dbra	d2,.l321
	cpusha	dc
	cinva	dc
	lea	($20322FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m321:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b321
	dbra	d2,.m321
	bra.s	.o321
.b321:	move.l	#321,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o321:
	lea	($203047E).l,a0
	lea	($2030480).l,a1
	lea	($2030440).l,a2
	move.l	#$DEFE4E57,(-64,a1)
	move.l	#$2B4E28EF,(-4,a1)
	move.l	#$512E333B,(0,a1)
	move.l	#$90C9427E,(4,a1)
	move.l	#$556D6CA3,(8,a1)
	move.l	#$5DF240D8,(60,a1)
	nop
	fmove.d	fp2,(a0)
	move.l	(-2,a1),d4
	move.l	(a1),d3
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l322:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b322
	dbra	d2,.l322
	cpusha	dc
	cinva	dc
	lea	($203047E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m322:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b322
	dbra	d2,.m322
	bra.s	.o322
.b322:	move.l	#322,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o322:
	lea	($20330F9).l,a0
	lea	($2033100).l,a1
	lea	($20330C0).l,a2
	move.l	#$62D008A4,(-64,a1)
	move.l	#$73537385,(-4,a1)
	move.l	#$A8CDF454,(0,a1)
	move.l	#$57AC8463,(4,a1)
	move.l	#$9C842AC2,(8,a1)
	move.l	#$A0BD3591,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l323:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b323
	dbra	d2,.l323
	cpusha	dc
	cinva	dc
	lea	($20330F9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m323:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b323
	dbra	d2,.m323
	bra.s	.o323
.b323:	move.l	#323,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o323:
	lea	($2032D7E).l,a0
	lea	($2032D80).l,a1
	lea	($2032D40).l,a2
	move.l	#$A43DF369,(-64,a1)
	move.l	#$815921C8,(-4,a1)
	move.l	#$FF2E12C4,(0,a1)
	move.l	#$BA074701,(4,a1)
	move.l	#$AE51233C,(8,a1)
	move.l	#$4195495E,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	move.b	(-1,a1),d3
	move.l	(-2,a1),d4
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l324:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b324
	dbra	d2,.l324
	cpusha	dc
	cinva	dc
	lea	($2032D7E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m324:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b324
	dbra	d2,.m324
	bra.s	.o324
.b324:	move.l	#324,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o324:
	lea	($2032C7C).l,a0
	lea	($2032C80).l,a1
	lea	($2032C40).l,a2
	move.l	#$C45D26FF,(-64,a1)
	move.l	#$C38FA309,(-4,a1)
	move.l	#$A68CF276,(0,a1)
	move.l	#$39C4790C,(4,a1)
	move.l	#$AF8E0018,(8,a1)
	move.l	#$F81A6C40,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.d	fp2,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l325:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b325
	dbra	d2,.l325
	cpusha	dc
	cinva	dc
	lea	($2032C7C).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m325:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b325
	dbra	d2,.m325
	bra.s	.o325
.b325:	move.l	#325,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o325:
	lea	($2030BFE).l,a0
	lea	($2030C00).l,a1
	lea	($2030BC0).l,a2
	move.l	#$EA1BA167,(-64,a1)
	move.l	#$F8BC784A,(-4,a1)
	move.l	#$3642EEC4,(0,a1)
	move.l	#$90EBF7AF,(4,a1)
	move.l	#$5B8F53D9,(8,a1)
	move.l	#$61226A09,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp2,(a0)
	move.b	(-1,a1),d3
	move.l	(a1),d3
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l326:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b326
	dbra	d2,.l326
	cpusha	dc
	cinva	dc
	lea	($2030BFE).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m326:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b326
	dbra	d2,.m326
	bra.s	.o326
.b326:	move.l	#326,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o326:
	lea	($203083F).l,a0
	lea	($2030840).l,a1
	lea	($2030800).l,a2
	move.l	#$849B9556,(-64,a1)
	move.l	#$FA781355,(-4,a1)
	move.l	#$31CBE5AC,(0,a1)
	move.l	#$708F7C83,(4,a1)
	move.l	#$F8202593,(8,a1)
	move.l	#$77BCA78C,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp0,(a0)
	nop
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l327:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b327
	dbra	d2,.l327
	cpusha	dc
	cinva	dc
	lea	($203083F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m327:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b327
	dbra	d2,.m327
	bra.s	.o327
.b327:	move.l	#327,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o327:
	lea	($20321FF).l,a0
	lea	($2032200).l,a1
	lea	($20321C0).l,a2
	move.l	#$D588C876,(-64,a1)
	move.l	#$8C639158,(-4,a1)
	move.l	#$2369AC21,(0,a1)
	move.l	#$533EC1DE,(4,a1)
	move.l	#$4E5A326E,(8,a1)
	move.l	#$7566DB0A,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l328:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b328
	dbra	d2,.l328
	cpusha	dc
	cinva	dc
	lea	($20321FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m328:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b328
	dbra	d2,.m328
	bra.s	.o328
.b328:	move.l	#328,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o328:
	lea	($203077F).l,a0
	lea	($2030780).l,a1
	lea	($2030740).l,a2
	move.l	#$511F93BA,(-64,a1)
	move.l	#$E86E82B1,(-4,a1)
	move.l	#$98F698AE,(0,a1)
	move.l	#$41B27237,(4,a1)
	move.l	#$B41E71A8,(8,a1)
	move.l	#$DF17E8A1,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l329:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b329
	dbra	d2,.l329
	cpusha	dc
	cinva	dc
	lea	($203077F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m329:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b329
	dbra	d2,.m329
	bra.s	.o329
.b329:	move.l	#329,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o329:
	lea	($20325FF).l,a0
	lea	($2032600).l,a1
	lea	($20325C0).l,a2
	move.l	#$AADDA2EE,(-64,a1)
	move.l	#$703D6A89,(-4,a1)
	move.l	#$1AF27866,(0,a1)
	move.l	#$6F35D32B,(4,a1)
	move.l	#$B061501F,(8,a1)
	move.l	#$A73A004A,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l330:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b330
	dbra	d2,.l330
	cpusha	dc
	cinva	dc
	lea	($20325FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m330:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b330
	dbra	d2,.m330
	bra.s	.o330
.b330:	move.l	#330,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o330:
	lea	($2030A3F).l,a0
	lea	($2030A40).l,a1
	lea	($2030A00).l,a2
	move.l	#$2B10972C,(-64,a1)
	move.l	#$63BC3310,(-4,a1)
	move.l	#$DDF5EC09,(0,a1)
	move.l	#$59669CC3,(4,a1)
	move.l	#$69216941,(8,a1)
	move.l	#$E25E485D,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l331:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b331
	dbra	d2,.l331
	cpusha	dc
	cinva	dc
	lea	($2030A3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m331:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b331
	dbra	d2,.m331
	bra.s	.o331
.b331:	move.l	#331,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o331:
	lea	($203297F).l,a0
	lea	($2032980).l,a1
	lea	($2032940).l,a2
	move.l	#$680D201E,(-64,a1)
	move.l	#$27DFFB3A,(-4,a1)
	move.l	#$7368720B,(0,a1)
	move.l	#$F6214AB8,(4,a1)
	move.l	#$E1051E85,(8,a1)
	move.l	#$442FA2B6,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.x	fp0,(a0)
	move.b	(-1,a1),d3
	move.b	(-1,a1),d3
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l332:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b332
	dbra	d2,.l332
	cpusha	dc
	cinva	dc
	lea	($203297F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m332:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b332
	dbra	d2,.m332
	bra.s	.o332
.b332:	move.l	#332,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o332:
	lea	($2030FBE).l,a0
	lea	($2030FC0).l,a1
	lea	($2030F80).l,a2
	move.l	#$DBE1E184,(-64,a1)
	move.l	#$9827DF63,(-4,a1)
	move.l	#$839C6BA6,(0,a1)
	move.l	#$6D681091,(4,a1)
	move.l	#$838805BB,(8,a1)
	move.l	#$B7AAFEC1,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.l	fp3,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l333:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b333
	dbra	d2,.l333
	cpusha	dc
	cinva	dc
	lea	($2030FBE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m333:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b333
	dbra	d2,.m333
	bra.s	.o333
.b333:	move.l	#333,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o333:
	lea	($2032D7F).l,a0
	lea	($2032D80).l,a1
	lea	($2032D40).l,a2
	move.l	#$72DE0AF1,(-64,a1)
	move.l	#$C51BA211,(-4,a1)
	move.l	#$D9FD2DE9,(0,a1)
	move.l	#$CC8FC575,(4,a1)
	move.l	#$80CA8A1C,(8,a1)
	move.l	#$97F7ACF8,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l334:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b334
	dbra	d2,.l334
	cpusha	dc
	cinva	dc
	lea	($2032D7F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m334:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b334
	dbra	d2,.m334
	bra.s	.o334
.b334:	move.l	#334,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o334:
	lea	($2032EB6).l,a0
	lea	($2032EC0).l,a1
	lea	($2032E80).l,a2
	move.l	#$D1BA5C75,(-64,a1)
	move.l	#$333D3F4E,(-4,a1)
	move.l	#$8A7783EC,(0,a1)
	move.l	#$E9194AB2,(4,a1)
	move.l	#$17DF8BD8,(8,a1)
	move.l	#$16AA29D6,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l335:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b335
	dbra	d2,.l335
	cpusha	dc
	cinva	dc
	lea	($2032EB6).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m335:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b335
	dbra	d2,.m335
	bra.s	.o335
.b335:	move.l	#335,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o335:
	lea	($2031C3A).l,a0
	lea	($2031C40).l,a1
	lea	($2031C00).l,a2
	move.l	#$AE0E0CEA,(-64,a1)
	move.l	#$2B7EE531,(-4,a1)
	move.l	#$9FE6E79A,(0,a1)
	move.l	#$8C41C8F1,(4,a1)
	move.l	#$9531FC75,(8,a1)
	move.l	#$15F03391,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp1,(a0)
	nop
	move.b	(-1,a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l336:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b336
	dbra	d2,.l336
	cpusha	dc
	cinva	dc
	lea	($2031C3A).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m336:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b336
	dbra	d2,.m336
	bra.s	.o336
.b336:	move.l	#336,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o336:
	lea	($203213E).l,a0
	lea	($2032140).l,a1
	lea	($2032100).l,a2
	move.l	#$B49C50F7,(-64,a1)
	move.l	#$4AFF2ED4,(-4,a1)
	move.l	#$856BEDB0,(0,a1)
	move.l	#$1768E5BC,(4,a1)
	move.l	#$03CF2AF0,(8,a1)
	move.l	#$1F7582F0,(60,a1)
	nop
	tst.l	(a1)
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l337:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b337
	dbra	d2,.l337
	cpusha	dc
	cinva	dc
	lea	($203213E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m337:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b337
	dbra	d2,.m337
	bra.s	.o337
.b337:	move.l	#337,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o337:
	lea	($2030F3E).l,a0
	lea	($2030F40).l,a1
	lea	($2030F00).l,a2
	move.l	#$52E721F4,(-64,a1)
	move.l	#$0EF3DE2D,(-4,a1)
	move.l	#$2951F764,(0,a1)
	move.l	#$EFBBF3D5,(4,a1)
	move.l	#$CA52DFC6,(8,a1)
	move.l	#$B69EA5E5,(60,a1)
	nop
	fmove.s	fp2,(a0)
	move.b	(-1,a1),d3
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l338:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b338
	dbra	d2,.l338
	cpusha	dc
	cinva	dc
	lea	($2030F3E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m338:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b338
	dbra	d2,.m338
	bra.s	.o338
.b338:	move.l	#338,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o338:
	lea	($20305BD).l,a0
	lea	($20305C0).l,a1
	lea	($2030580).l,a2
	move.l	#$6CCF89A3,(-64,a1)
	move.l	#$FD4DCCE1,(-4,a1)
	move.l	#$1C194C04,(0,a1)
	move.l	#$1216B259,(4,a1)
	move.l	#$40F48E14,(8,a1)
	move.l	#$F55298C0,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	move.l	(-2,a1),d4
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l339:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b339
	dbra	d2,.l339
	cpusha	dc
	cinva	dc
	lea	($20305BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m339:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b339
	dbra	d2,.m339
	bra.s	.o339
.b339:	move.l	#339,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o339:
	lea	($2031C3E).l,a0
	lea	($2031C40).l,a1
	lea	($2031C00).l,a2
	move.l	#$11A4E932,(-64,a1)
	move.l	#$92234420,(-4,a1)
	move.l	#$A7F73A50,(0,a1)
	move.l	#$308DB7F3,(4,a1)
	move.l	#$35EA1D62,(8,a1)
	move.l	#$8DA963C9,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l340:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b340
	dbra	d2,.l340
	cpusha	dc
	cinva	dc
	lea	($2031C3E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m340:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b340
	dbra	d2,.m340
	bra.s	.o340
.b340:	move.l	#340,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o340:
	lea	($203217F).l,a0
	lea	($2032180).l,a1
	lea	($2032140).l,a2
	move.l	#$6EC055DF,(-64,a1)
	move.l	#$9F0016A6,(-4,a1)
	move.l	#$3863581D,(0,a1)
	move.l	#$017E6DB8,(4,a1)
	move.l	#$5C4011AC,(8,a1)
	move.l	#$2B9F7C27,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l341:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b341
	dbra	d2,.l341
	cpusha	dc
	cinva	dc
	lea	($203217F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m341:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b341
	dbra	d2,.m341
	bra.s	.o341
.b341:	move.l	#341,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o341:
	lea	($203247D).l,a0
	lea	($2032480).l,a1
	lea	($2032440).l,a2
	move.l	#$22312497,(-64,a1)
	move.l	#$2048035F,(-4,a1)
	move.l	#$2E3BDDC4,(0,a1)
	move.l	#$B40DF954,(4,a1)
	move.l	#$5737153E,(8,a1)
	move.l	#$445D764D,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l342:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b342
	dbra	d2,.l342
	cpusha	dc
	cinva	dc
	lea	($203247D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m342:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b342
	dbra	d2,.m342
	bra.s	.o342
.b342:	move.l	#342,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o342:
	lea	($2032AFD).l,a0
	lea	($2032B00).l,a1
	lea	($2032AC0).l,a2
	move.l	#$DF7BABC0,(-64,a1)
	move.l	#$B6025076,(-4,a1)
	move.l	#$7FFADBEF,(0,a1)
	move.l	#$888C772D,(4,a1)
	move.l	#$E4B9DCCD,(8,a1)
	move.l	#$948581B5,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l343:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b343
	dbra	d2,.l343
	cpusha	dc
	cinva	dc
	lea	($2032AFD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m343:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b343
	dbra	d2,.m343
	bra.s	.o343
.b343:	move.l	#343,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o343:
	lea	($2032CBF).l,a0
	lea	($2032CC0).l,a1
	lea	($2032C80).l,a2
	move.l	#$4E6FC523,(-64,a1)
	move.l	#$B9C197A8,(-4,a1)
	move.l	#$4C2C0B11,(0,a1)
	move.l	#$164F4E60,(4,a1)
	move.l	#$5B513A8E,(8,a1)
	move.l	#$E668B139,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l344:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b344
	dbra	d2,.l344
	cpusha	dc
	cinva	dc
	lea	($2032CBF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m344:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b344
	dbra	d2,.m344
	bra.s	.o344
.b344:	move.l	#344,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o344:
	lea	($20320FE).l,a0
	lea	($2032100).l,a1
	lea	($20320C0).l,a2
	move.l	#$48AE4D7D,(-64,a1)
	move.l	#$B7B806D1,(-4,a1)
	move.l	#$734E05A4,(0,a1)
	move.l	#$C780425A,(4,a1)
	move.l	#$ED7BEDEA,(8,a1)
	move.l	#$A2A6B6F3,(60,a1)
	nop
	tst.l	(a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l345:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b345
	dbra	d2,.l345
	cpusha	dc
	cinva	dc
	lea	($20320FE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m345:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b345
	dbra	d2,.m345
	bra.s	.o345
.b345:	move.l	#345,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o345:
	lea	($203127E).l,a0
	lea	($2031280).l,a1
	lea	($2031240).l,a2
	move.l	#$4BD401A6,(-64,a1)
	move.l	#$8325B9F7,(-4,a1)
	move.l	#$175E74A4,(0,a1)
	move.l	#$1CAC8D3F,(4,a1)
	move.l	#$CE41DF51,(8,a1)
	move.l	#$C3A21537,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	move.l	(a1),d3
	move.w	d3,(20,a1)
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l346:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b346
	dbra	d2,.l346
	cpusha	dc
	cinva	dc
	lea	($203127E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m346:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b346
	dbra	d2,.m346
	bra.s	.o346
.b346:	move.l	#346,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o346:
	lea	($20310FF).l,a0
	lea	($2031100).l,a1
	lea	($20310C0).l,a2
	move.l	#$E615B7FC,(-64,a1)
	move.l	#$C48F4272,(-4,a1)
	move.l	#$EAC46CAA,(0,a1)
	move.l	#$EBD1E4C0,(4,a1)
	move.l	#$9E396BF5,(8,a1)
	move.l	#$ECCAB36E,(60,a1)
	nop
	tst.l	(a1)
	fmove.w	fp2,(a0)
	nop
	nop
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l347:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b347
	dbra	d2,.l347
	cpusha	dc
	cinva	dc
	lea	($20310FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m347:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b347
	dbra	d2,.m347
	bra.s	.o347
.b347:	move.l	#347,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o347:
	lea	($20327F9).l,a0
	lea	($2032800).l,a1
	lea	($20327C0).l,a2
	move.l	#$96CAAB0C,(-64,a1)
	move.l	#$A944210E,(-4,a1)
	move.l	#$96F064FD,(0,a1)
	move.l	#$ADB2B02C,(4,a1)
	move.l	#$22080C9E,(8,a1)
	move.l	#$9EEB247B,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.b	(-1,a1),d3
	nop
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l348:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b348
	dbra	d2,.l348
	cpusha	dc
	cinva	dc
	lea	($20327F9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m348:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b348
	dbra	d2,.m348
	bra.s	.o348
.b348:	move.l	#348,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o348:
	lea	($20314FA).l,a0
	lea	($2031500).l,a1
	lea	($20314C0).l,a2
	move.l	#$72F6FFEA,(-64,a1)
	move.l	#$AF282F5A,(-4,a1)
	move.l	#$7D777250,(0,a1)
	move.l	#$608B6508,(4,a1)
	move.l	#$B9A25E8C,(8,a1)
	move.l	#$35199398,(60,a1)
	nop
	fmove.d	fp2,(a0)
	move.l	(a1),d3
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l349:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b349
	dbra	d2,.l349
	cpusha	dc
	cinva	dc
	lea	($20314FA).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m349:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b349
	dbra	d2,.m349
	bra.s	.o349
.b349:	move.l	#349,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o349:
	lea	($20305BE).l,a0
	lea	($20305C0).l,a1
	lea	($2030580).l,a2
	move.l	#$06D6C891,(-64,a1)
	move.l	#$15C3F73C,(-4,a1)
	move.l	#$13440746,(0,a1)
	move.l	#$EE99DCE4,(4,a1)
	move.l	#$98F218B8,(8,a1)
	move.l	#$FC9312CA,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l350:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b350
	dbra	d2,.l350
	cpusha	dc
	cinva	dc
	lea	($20305BE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m350:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b350
	dbra	d2,.m350
	bra.s	.o350
.b350:	move.l	#350,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o350:
	lea	($20309BE).l,a0
	lea	($20309C0).l,a1
	lea	($2030980).l,a2
	move.l	#$E354F931,(-64,a1)
	move.l	#$1C6254C3,(-4,a1)
	move.l	#$96CB8D27,(0,a1)
	move.l	#$A535BE0F,(4,a1)
	move.l	#$C15CC94B,(8,a1)
	move.l	#$B2F41C7F,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp3,(a0)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l351:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b351
	dbra	d2,.l351
	cpusha	dc
	cinva	dc
	lea	($20309BE).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m351:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b351
	dbra	d2,.m351
	bra.s	.o351
.b351:	move.l	#351,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o351:
	lea	($203303E).l,a0
	lea	($2033040).l,a1
	lea	($2033000).l,a2
	move.l	#$7ABA047B,(-64,a1)
	move.l	#$72453F9C,(-4,a1)
	move.l	#$CCB1E180,(0,a1)
	move.l	#$B6483DFC,(4,a1)
	move.l	#$B568BFBC,(8,a1)
	move.l	#$6729DA97,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l352:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b352
	dbra	d2,.l352
	cpusha	dc
	cinva	dc
	lea	($203303E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m352:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b352
	dbra	d2,.m352
	bra.s	.o352
.b352:	move.l	#352,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o352:
	lea	($203247D).l,a0
	lea	($2032480).l,a1
	lea	($2032440).l,a2
	move.l	#$E1849FEC,(-64,a1)
	move.l	#$E6A29C8D,(-4,a1)
	move.l	#$45C2B5B6,(0,a1)
	move.l	#$536F60F6,(4,a1)
	move.l	#$9D2442CF,(8,a1)
	move.l	#$3CCDAFF1,(60,a1)
	nop
	tst.l	(a1)
	fmove.s	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l353:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b353
	dbra	d2,.l353
	cpusha	dc
	cinva	dc
	lea	($203247D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m353:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b353
	dbra	d2,.m353
	bra.s	.o353
.b353:	move.l	#353,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o353:
	lea	($20301FD).l,a0
	lea	($2030200).l,a1
	lea	($20301C0).l,a2
	move.l	#$4DD89FF1,(-64,a1)
	move.l	#$57DAB236,(-4,a1)
	move.l	#$069DEF4B,(0,a1)
	move.l	#$332EAEA4,(4,a1)
	move.l	#$27A3AA74,(8,a1)
	move.l	#$67E1C210,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.s	fp2,(a0)
	nop
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l354:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b354
	dbra	d2,.l354
	cpusha	dc
	cinva	dc
	lea	($20301FD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m354:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b354
	dbra	d2,.m354
	bra.s	.o354
.b354:	move.l	#354,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o354:
	lea	($2030E3B).l,a0
	lea	($2030E40).l,a1
	lea	($2030E00).l,a2
	move.l	#$CFAD0501,(-64,a1)
	move.l	#$01B48D84,(-4,a1)
	move.l	#$ED3C8366,(0,a1)
	move.l	#$7A859C84,(4,a1)
	move.l	#$CF2BA259,(8,a1)
	move.l	#$EC3650A9,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.l	(a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l355:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b355
	dbra	d2,.l355
	cpusha	dc
	cinva	dc
	lea	($2030E3B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m355:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b355
	dbra	d2,.m355
	bra.s	.o355
.b355:	move.l	#355,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o355:
	lea	($203267D).l,a0
	lea	($2032680).l,a1
	lea	($2032640).l,a2
	move.l	#$6088B0D2,(-64,a1)
	move.l	#$744860B7,(-4,a1)
	move.l	#$681EDC57,(0,a1)
	move.l	#$27B10D4F,(4,a1)
	move.l	#$DADDCE19,(8,a1)
	move.l	#$8ABC8A7D,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp3,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l356:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b356
	dbra	d2,.l356
	cpusha	dc
	cinva	dc
	lea	($203267D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m356:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b356
	dbra	d2,.m356
	bra.s	.o356
.b356:	move.l	#356,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o356:
	lea	($20306BF).l,a0
	lea	($20306C0).l,a1
	lea	($2030680).l,a2
	move.l	#$EE8F493D,(-64,a1)
	move.l	#$62683261,(-4,a1)
	move.l	#$819A0FDD,(0,a1)
	move.l	#$3755A0FA,(4,a1)
	move.l	#$2AA4C1EA,(8,a1)
	move.l	#$51EC8AEA,(60,a1)
	nop
	tst.l	(a1)
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l357:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b357
	dbra	d2,.l357
	cpusha	dc
	cinva	dc
	lea	($20306BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m357:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b357
	dbra	d2,.m357
	bra.s	.o357
.b357:	move.l	#357,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o357:
	lea	($203043D).l,a0
	lea	($2030440).l,a1
	lea	($2030400).l,a2
	move.l	#$1CCAFC4B,(-64,a1)
	move.l	#$1299AE80,(-4,a1)
	move.l	#$0F7C9F2D,(0,a1)
	move.l	#$7F48BB70,(4,a1)
	move.l	#$FBC624CD,(8,a1)
	move.l	#$7B7354F5,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l358:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b358
	dbra	d2,.l358
	cpusha	dc
	cinva	dc
	lea	($203043D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m358:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b358
	dbra	d2,.m358
	bra.s	.o358
.b358:	move.l	#358,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o358:
	lea	($2032DFE).l,a0
	lea	($2032E00).l,a1
	lea	($2032DC0).l,a2
	move.l	#$B3903C9D,(-64,a1)
	move.l	#$2524A02A,(-4,a1)
	move.l	#$D4397AC7,(0,a1)
	move.l	#$1D210260,(4,a1)
	move.l	#$CA0CEC77,(8,a1)
	move.l	#$538E6AA0,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l359:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b359
	dbra	d2,.l359
	cpusha	dc
	cinva	dc
	lea	($2032DFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m359:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b359
	dbra	d2,.m359
	bra.s	.o359
.b359:	move.l	#359,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o359:
	lea	($20329FD).l,a0
	lea	($2032A00).l,a1
	lea	($20329C0).l,a2
	move.l	#$ACCF4BE1,(-64,a1)
	move.l	#$913AD3F4,(-4,a1)
	move.l	#$23E14CDC,(0,a1)
	move.l	#$DD21FEBC,(4,a1)
	move.l	#$05836A19,(8,a1)
	move.l	#$EF820056,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	nop
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l360:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b360
	dbra	d2,.l360
	cpusha	dc
	cinva	dc
	lea	($20329FD).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m360:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b360
	dbra	d2,.m360
	bra.s	.o360
.b360:	move.l	#360,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o360:
	lea	($2032E7E).l,a0
	lea	($2032E80).l,a1
	lea	($2032E40).l,a2
	move.l	#$20AF4268,(-64,a1)
	move.l	#$2A8BDF29,(-4,a1)
	move.l	#$4874D258,(0,a1)
	move.l	#$08312DED,(4,a1)
	move.l	#$2CC6ECE9,(8,a1)
	move.l	#$0CAB16C2,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.d	fp3,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l361:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b361
	dbra	d2,.l361
	cpusha	dc
	cinva	dc
	lea	($2032E7E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m361:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b361
	dbra	d2,.m361
	bra.s	.o361
.b361:	move.l	#361,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o361:
	lea	($203223D).l,a0
	lea	($2032240).l,a1
	lea	($2032200).l,a2
	move.l	#$2C99D8D1,(-64,a1)
	move.l	#$ED3AFA21,(-4,a1)
	move.l	#$8C179DE8,(0,a1)
	move.l	#$D81BCF2D,(4,a1)
	move.l	#$74C9F3A0,(8,a1)
	move.l	#$08C5FD69,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l362:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b362
	dbra	d2,.l362
	cpusha	dc
	cinva	dc
	lea	($203223D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m362:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b362
	dbra	d2,.m362
	bra.s	.o362
.b362:	move.l	#362,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o362:
	lea	($2030AF9).l,a0
	lea	($2030B00).l,a1
	lea	($2030AC0).l,a2
	move.l	#$79B6205D,(-64,a1)
	move.l	#$D3F5F7A0,(-4,a1)
	move.l	#$AFCA2FF8,(0,a1)
	move.l	#$C8D7BD1F,(4,a1)
	move.l	#$B7AE0AFE,(8,a1)
	move.l	#$5498E1BA,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l363:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b363
	dbra	d2,.l363
	cpusha	dc
	cinva	dc
	lea	($2030AF9).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m363:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b363
	dbra	d2,.m363
	bra.s	.o363
.b363:	move.l	#363,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o363:
	lea	($203233E).l,a0
	lea	($2032340).l,a1
	lea	($2032300).l,a2
	move.l	#$F9832D4D,(-64,a1)
	move.l	#$615D501B,(-4,a1)
	move.l	#$0D4FF1AF,(0,a1)
	move.l	#$0B3F1393,(4,a1)
	move.l	#$8C0EDFE8,(8,a1)
	move.l	#$041FD02D,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l364:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b364
	dbra	d2,.l364
	cpusha	dc
	cinva	dc
	lea	($203233E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m364:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b364
	dbra	d2,.m364
	bra.s	.o364
.b364:	move.l	#364,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o364:
	lea	($2032677).l,a0
	lea	($2032680).l,a1
	lea	($2032640).l,a2
	move.l	#$5077B737,(-64,a1)
	move.l	#$332D98BC,(-4,a1)
	move.l	#$074323DB,(0,a1)
	move.l	#$0C5DEC50,(4,a1)
	move.l	#$A21F232E,(8,a1)
	move.l	#$15A04C52,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	move.l	(a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l365:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b365
	dbra	d2,.l365
	cpusha	dc
	cinva	dc
	lea	($2032677).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m365:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b365
	dbra	d2,.m365
	bra.s	.o365
.b365:	move.l	#365,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o365:
	lea	($2030D3F).l,a0
	lea	($2030D40).l,a1
	lea	($2030D00).l,a2
	move.l	#$511D80C6,(-64,a1)
	move.l	#$96967EA0,(-4,a1)
	move.l	#$41A99D0B,(0,a1)
	move.l	#$2FF78AEA,(4,a1)
	move.l	#$1E5026F0,(8,a1)
	move.l	#$D1447A02,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l366:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b366
	dbra	d2,.l366
	cpusha	dc
	cinva	dc
	lea	($2030D3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m366:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b366
	dbra	d2,.m366
	bra.s	.o366
.b366:	move.l	#366,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o366:
	lea	($203097E).l,a0
	lea	($2030980).l,a1
	lea	($2030940).l,a2
	move.l	#$8778C6CA,(-64,a1)
	move.l	#$05847CE1,(-4,a1)
	move.l	#$E9BA8CB3,(0,a1)
	move.l	#$0EDD7B2E,(4,a1)
	move.l	#$55D7B8BF,(8,a1)
	move.l	#$1D5AC6BE,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l367:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b367
	dbra	d2,.l367
	cpusha	dc
	cinva	dc
	lea	($203097E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m367:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b367
	dbra	d2,.m367
	bra.s	.o367
.b367:	move.l	#367,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o367:
	lea	($203067F).l,a0
	lea	($2030680).l,a1
	lea	($2030640).l,a2
	move.l	#$89889EAE,(-64,a1)
	move.l	#$B34B5C85,(-4,a1)
	move.l	#$89098655,(0,a1)
	move.l	#$E591CD04,(4,a1)
	move.l	#$C5E5E146,(8,a1)
	move.l	#$BF06AFCB,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l368:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b368
	dbra	d2,.l368
	cpusha	dc
	cinva	dc
	lea	($203067F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m368:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b368
	dbra	d2,.m368
	bra.s	.o368
.b368:	move.l	#368,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o368:
	lea	($203063F).l,a0
	lea	($2030640).l,a1
	lea	($2030600).l,a2
	move.l	#$D244527E,(-64,a1)
	move.l	#$8DAF3FB1,(-4,a1)
	move.l	#$0CC79A68,(0,a1)
	move.l	#$991BAFE0,(4,a1)
	move.l	#$8CF471B4,(8,a1)
	move.l	#$19F1BC0D,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.w	d3,(20,a1)
	move.w	d3,(20,a1)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l369:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b369
	dbra	d2,.l369
	cpusha	dc
	cinva	dc
	lea	($203063F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m369:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b369
	dbra	d2,.m369
	bra.s	.o369
.b369:	move.l	#369,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o369:
	lea	($2030E78).l,a0
	lea	($2030E80).l,a1
	lea	($2030E40).l,a2
	move.l	#$0FF65684,(-64,a1)
	move.l	#$3C85BB5D,(-4,a1)
	move.l	#$BD6816D1,(0,a1)
	move.l	#$2391950C,(4,a1)
	move.l	#$70DE5ECD,(8,a1)
	move.l	#$AA8D99DE,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l370:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b370
	dbra	d2,.l370
	cpusha	dc
	cinva	dc
	lea	($2030E78).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m370:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b370
	dbra	d2,.m370
	bra.s	.o370
.b370:	move.l	#370,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o370:
	lea	($20319FF).l,a0
	lea	($2031A00).l,a1
	lea	($20319C0).l,a2
	move.l	#$A326E969,(-64,a1)
	move.l	#$2D72F1B5,(-4,a1)
	move.l	#$D55E39F6,(0,a1)
	move.l	#$576B49F6,(4,a1)
	move.l	#$342C3500,(8,a1)
	move.l	#$279E41CC,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	nop
	move.b	(-1,a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l371:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b371
	dbra	d2,.l371
	cpusha	dc
	cinva	dc
	lea	($20319FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m371:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b371
	dbra	d2,.m371
	bra.s	.o371
.b371:	move.l	#371,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o371:
	lea	($2032F3F).l,a0
	lea	($2032F40).l,a1
	lea	($2032F00).l,a2
	move.l	#$75D9E6F0,(-64,a1)
	move.l	#$C615DE36,(-4,a1)
	move.l	#$75F93A8D,(0,a1)
	move.l	#$C4A28304,(4,a1)
	move.l	#$54D709B2,(8,a1)
	move.l	#$F8607C30,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l372:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b372
	dbra	d2,.l372
	cpusha	dc
	cinva	dc
	lea	($2032F3F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m372:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b372
	dbra	d2,.m372
	bra.s	.o372
.b372:	move.l	#372,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o372:
	lea	($203127E).l,a0
	lea	($2031280).l,a1
	lea	($2031240).l,a2
	move.l	#$C27B1A96,(-64,a1)
	move.l	#$FB1B78F8,(-4,a1)
	move.l	#$77B378E1,(0,a1)
	move.l	#$DB7E09C9,(4,a1)
	move.l	#$78DC0EB3,(8,a1)
	move.l	#$11F19347,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.s	fp2,(a0)
	move.l	(a1),d3
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l373:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b373
	dbra	d2,.l373
	cpusha	dc
	cinva	dc
	lea	($203127E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m373:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b373
	dbra	d2,.m373
	bra.s	.o373
.b373:	move.l	#373,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o373:
	lea	($2032BFF).l,a0
	lea	($2032C00).l,a1
	lea	($2032BC0).l,a2
	move.l	#$D64F3994,(-64,a1)
	move.l	#$8EDFBD4A,(-4,a1)
	move.l	#$9543C7C8,(0,a1)
	move.l	#$33B48C17,(4,a1)
	move.l	#$A2A074A7,(8,a1)
	move.l	#$B9E1D9B8,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l374:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b374
	dbra	d2,.l374
	cpusha	dc
	cinva	dc
	lea	($2032BFF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m374:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b374
	dbra	d2,.m374
	bra.s	.o374
.b374:	move.l	#374,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o374:
	lea	($2030DFF).l,a0
	lea	($2030E00).l,a1
	lea	($2030DC0).l,a2
	move.l	#$48CEEB43,(-64,a1)
	move.l	#$3A070D5D,(-4,a1)
	move.l	#$4E90775A,(0,a1)
	move.l	#$FDCD0E59,(4,a1)
	move.l	#$E1870849,(8,a1)
	move.l	#$7CCD8E92,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l375:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b375
	dbra	d2,.l375
	cpusha	dc
	cinva	dc
	lea	($2030DFF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m375:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b375
	dbra	d2,.m375
	bra.s	.o375
.b375:	move.l	#375,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o375:
	lea	($20316BC).l,a0
	lea	($20316C0).l,a1
	lea	($2031680).l,a2
	move.l	#$ED178C45,(-64,a1)
	move.l	#$5ACD090F,(-4,a1)
	move.l	#$B0900C25,(0,a1)
	move.l	#$1C4998BC,(4,a1)
	move.l	#$E46BCAA1,(8,a1)
	move.l	#$929BB8E6,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	nop
	move.b	(-1,a1),d3
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l376:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b376
	dbra	d2,.l376
	cpusha	dc
	cinva	dc
	lea	($20316BC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m376:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b376
	dbra	d2,.m376
	bra.s	.o376
.b376:	move.l	#376,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o376:
	lea	($20301FD).l,a0
	lea	($2030200).l,a1
	lea	($20301C0).l,a2
	move.l	#$64573FB4,(-64,a1)
	move.l	#$A3AC8207,(-4,a1)
	move.l	#$AE2646E7,(0,a1)
	move.l	#$1A7D0D6D,(4,a1)
	move.l	#$70D22D5F,(8,a1)
	move.l	#$819E8E22,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp0,(a0)
	nop
	move.b	(-1,a1),d3
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l377:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b377
	dbra	d2,.l377
	cpusha	dc
	cinva	dc
	lea	($20301FD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m377:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b377
	dbra	d2,.m377
	bra.s	.o377
.b377:	move.l	#377,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o377:
	lea	($20313BF).l,a0
	lea	($20313C0).l,a1
	lea	($2031380).l,a2
	move.l	#$7EAFAF31,(-64,a1)
	move.l	#$39912D42,(-4,a1)
	move.l	#$C1738CA9,(0,a1)
	move.l	#$98BDCDCC,(4,a1)
	move.l	#$AB3AC75C,(8,a1)
	move.l	#$C8BF4A74,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l378:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b378
	dbra	d2,.l378
	cpusha	dc
	cinva	dc
	lea	($20313BF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m378:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b378
	dbra	d2,.m378
	bra.s	.o378
.b378:	move.l	#378,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o378:
	lea	($203123A).l,a0
	lea	($2031240).l,a1
	lea	($2031200).l,a2
	move.l	#$5D45D8BF,(-64,a1)
	move.l	#$AD0C6830,(-4,a1)
	move.l	#$BE8544F7,(0,a1)
	move.l	#$E486CB24,(4,a1)
	move.l	#$A747936E,(8,a1)
	move.l	#$98D546F4,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp3,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l379:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b379
	dbra	d2,.l379
	cpusha	dc
	cinva	dc
	lea	($203123A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m379:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b379
	dbra	d2,.m379
	bra.s	.o379
.b379:	move.l	#379,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o379:
	lea	($20301FA).l,a0
	lea	($2030200).l,a1
	lea	($20301C0).l,a2
	move.l	#$7506CB9C,(-64,a1)
	move.l	#$7046BAEB,(-4,a1)
	move.l	#$5A1FC197,(0,a1)
	move.l	#$C1A9CE61,(4,a1)
	move.l	#$53E8C556,(8,a1)
	move.l	#$77E9288D,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l380:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b380
	dbra	d2,.l380
	cpusha	dc
	cinva	dc
	lea	($20301FA).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m380:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b380
	dbra	d2,.m380
	bra.s	.o380
.b380:	move.l	#380,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o380:
	lea	($2031CBB).l,a0
	lea	($2031CC0).l,a1
	lea	($2031C80).l,a2
	move.l	#$3D420347,(-64,a1)
	move.l	#$F598A3E6,(-4,a1)
	move.l	#$B85CB7AD,(0,a1)
	move.l	#$2F274B91,(4,a1)
	move.l	#$A71BDC73,(8,a1)
	move.l	#$CDC99F50,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp3,(a0)
	move.w	d3,(20,a1)
	fmove.d	fp3,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l381:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b381
	dbra	d2,.l381
	cpusha	dc
	cinva	dc
	lea	($2031CBB).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m381:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b381
	dbra	d2,.m381
	bra.s	.o381
.b381:	move.l	#381,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o381:
	lea	($203287A).l,a0
	lea	($2032880).l,a1
	lea	($2032840).l,a2
	move.l	#$1F2812B0,(-64,a1)
	move.l	#$7480BD29,(-4,a1)
	move.l	#$4E4ABB3F,(0,a1)
	move.l	#$C5074421,(4,a1)
	move.l	#$8AFB4022,(8,a1)
	move.l	#$6432BC64,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	nop
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l382:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b382
	dbra	d2,.l382
	cpusha	dc
	cinva	dc
	lea	($203287A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m382:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b382
	dbra	d2,.m382
	bra.s	.o382
.b382:	move.l	#382,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o382:
	lea	($203237E).l,a0
	lea	($2032380).l,a1
	lea	($2032340).l,a2
	move.l	#$FF712F3F,(-64,a1)
	move.l	#$60F224C7,(-4,a1)
	move.l	#$670F5310,(0,a1)
	move.l	#$6A8651FF,(4,a1)
	move.l	#$F69287B7,(8,a1)
	move.l	#$8282ED1B,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l383:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b383
	dbra	d2,.l383
	cpusha	dc
	cinva	dc
	lea	($203237E).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m383:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b383
	dbra	d2,.m383
	bra.s	.o383
.b383:	move.l	#383,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o383:
	lea	($20319BF).l,a0
	lea	($20319C0).l,a1
	lea	($2031980).l,a2
	move.l	#$C60147C2,(-64,a1)
	move.l	#$53B197A9,(-4,a1)
	move.l	#$0050D464,(0,a1)
	move.l	#$93692C95,(4,a1)
	move.l	#$3188EC9C,(8,a1)
	move.l	#$22D3D516,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.s	fp2,(a0)
	move.w	d3,(20,a1)
	move.b	(-1,a1),d3
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l384:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b384
	dbra	d2,.l384
	cpusha	dc
	cinva	dc
	lea	($20319BF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m384:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b384
	dbra	d2,.m384
	bra.s	.o384
.b384:	move.l	#384,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o384:
	lea	($20328FD).l,a0
	lea	($2032900).l,a1
	lea	($20328C0).l,a2
	move.l	#$AF3B0D7E,(-64,a1)
	move.l	#$CA30CF47,(-4,a1)
	move.l	#$75072044,(0,a1)
	move.l	#$EAB891E3,(4,a1)
	move.l	#$7A78F0B9,(8,a1)
	move.l	#$A099D1FE,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	move.l	(a1),d3
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l385:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b385
	dbra	d2,.l385
	cpusha	dc
	cinva	dc
	lea	($20328FD).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m385:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b385
	dbra	d2,.m385
	bra.s	.o385
.b385:	move.l	#385,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o385:
	lea	($2031879).l,a0
	lea	($2031880).l,a1
	lea	($2031840).l,a2
	move.l	#$5FED1B09,(-64,a1)
	move.l	#$EE6D459F,(-4,a1)
	move.l	#$1D1A8049,(0,a1)
	move.l	#$FB1A70DF,(4,a1)
	move.l	#$FC9B5800,(8,a1)
	move.l	#$E5C37DAC,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l386:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b386
	dbra	d2,.l386
	cpusha	dc
	cinva	dc
	lea	($2031879).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m386:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b386
	dbra	d2,.m386
	bra.s	.o386
.b386:	move.l	#386,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o386:
	lea	($203273F).l,a0
	lea	($2032740).l,a1
	lea	($2032700).l,a2
	move.l	#$40CC6AAC,(-64,a1)
	move.l	#$ACC38709,(-4,a1)
	move.l	#$43C02BE1,(0,a1)
	move.l	#$11EFDA44,(4,a1)
	move.l	#$5233944E,(8,a1)
	move.l	#$38A03051,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	nop
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l387:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b387
	dbra	d2,.l387
	cpusha	dc
	cinva	dc
	lea	($203273F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m387:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b387
	dbra	d2,.m387
	bra.s	.o387
.b387:	move.l	#387,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o387:
	lea	($2030B7F).l,a0
	lea	($2030B80).l,a1
	lea	($2030B40).l,a2
	move.l	#$B56A9D1C,(-64,a1)
	move.l	#$3AE9AE3B,(-4,a1)
	move.l	#$3250B3B1,(0,a1)
	move.l	#$00B89649,(4,a1)
	move.l	#$CF46DDED,(8,a1)
	move.l	#$38A53DAC,(60,a1)
	nop
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	move.l	(a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l388:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b388
	dbra	d2,.l388
	cpusha	dc
	cinva	dc
	lea	($2030B7F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m388:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b388
	dbra	d2,.m388
	bra.s	.o388
.b388:	move.l	#388,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o388:
	lea	($203183D).l,a0
	lea	($2031840).l,a1
	lea	($2031800).l,a2
	move.l	#$B997CA0F,(-64,a1)
	move.l	#$88058CE8,(-4,a1)
	move.l	#$72646E4C,(0,a1)
	move.l	#$0C8C6539,(4,a1)
	move.l	#$B54F7338,(8,a1)
	move.l	#$0F8FDCC5,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l389:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b389
	dbra	d2,.l389
	cpusha	dc
	cinva	dc
	lea	($203183D).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m389:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b389
	dbra	d2,.m389
	bra.s	.o389
.b389:	move.l	#389,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o389:
	lea	($2030A7E).l,a0
	lea	($2030A80).l,a1
	lea	($2030A40).l,a2
	move.l	#$58472301,(-64,a1)
	move.l	#$9633BB22,(-4,a1)
	move.l	#$98124A17,(0,a1)
	move.l	#$E7720089,(4,a1)
	move.l	#$FAFB7969,(8,a1)
	move.l	#$C10106B1,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l390:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b390
	dbra	d2,.l390
	cpusha	dc
	cinva	dc
	lea	($2030A7E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m390:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b390
	dbra	d2,.m390
	bra.s	.o390
.b390:	move.l	#390,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o390:
	lea	($2030DBE).l,a0
	lea	($2030DC0).l,a1
	lea	($2030D80).l,a2
	move.l	#$5B7B7759,(-64,a1)
	move.l	#$9F3CCB59,(-4,a1)
	move.l	#$5DE3D9B9,(0,a1)
	move.l	#$81AF2B0B,(4,a1)
	move.l	#$94811A6A,(8,a1)
	move.l	#$64A9A1AA,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.s	fp2,(a0)
	nop
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l391:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b391
	dbra	d2,.l391
	cpusha	dc
	cinva	dc
	lea	($2030DBE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m391:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b391
	dbra	d2,.m391
	bra.s	.o391
.b391:	move.l	#391,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o391:
	lea	($2031B7F).l,a0
	lea	($2031B80).l,a1
	lea	($2031B40).l,a2
	move.l	#$CCCBA2B0,(-64,a1)
	move.l	#$7C9D9C6C,(-4,a1)
	move.l	#$3C328293,(0,a1)
	move.l	#$F8C09D8A,(4,a1)
	move.l	#$86F65BAC,(8,a1)
	move.l	#$CCC56115,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.l	(a1),d3
	move.l	(a1),d3
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l392:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b392
	dbra	d2,.l392
	cpusha	dc
	cinva	dc
	lea	($2031B7F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m392:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b392
	dbra	d2,.m392
	bra.s	.o392
.b392:	move.l	#392,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o392:
	lea	($20310F7).l,a0
	lea	($2031100).l,a1
	lea	($20310C0).l,a2
	move.l	#$3931F51E,(-64,a1)
	move.l	#$7512A173,(-4,a1)
	move.l	#$7500025B,(0,a1)
	move.l	#$A31C9046,(4,a1)
	move.l	#$976C9687,(8,a1)
	move.l	#$31142795,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	nop
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l393:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b393
	dbra	d2,.l393
	cpusha	dc
	cinva	dc
	lea	($20310F7).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m393:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b393
	dbra	d2,.m393
	bra.s	.o393
.b393:	move.l	#393,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o393:
	lea	($203043C).l,a0
	lea	($2030440).l,a1
	lea	($2030400).l,a2
	move.l	#$2DFB2D20,(-64,a1)
	move.l	#$18E564DA,(-4,a1)
	move.l	#$93928E49,(0,a1)
	move.l	#$A252ADC4,(4,a1)
	move.l	#$118B9B90,(8,a1)
	move.l	#$9A1838CF,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmove.d	fp2,(a0)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l394:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b394
	dbra	d2,.l394
	cpusha	dc
	cinva	dc
	lea	($203043C).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m394:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b394
	dbra	d2,.m394
	bra.s	.o394
.b394:	move.l	#394,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o394:
	lea	($2030DFD).l,a0
	lea	($2030E00).l,a1
	lea	($2030DC0).l,a2
	move.l	#$3D15EA7A,(-64,a1)
	move.l	#$613D4A77,(-4,a1)
	move.l	#$472DAE3B,(0,a1)
	move.l	#$429B54BD,(4,a1)
	move.l	#$0CE23F53,(8,a1)
	move.l	#$C39E24A8,(60,a1)
	nop
	tst.l	(a1)
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l395:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b395
	dbra	d2,.l395
	cpusha	dc
	cinva	dc
	lea	($2030DFD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m395:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b395
	dbra	d2,.m395
	bra.s	.o395
.b395:	move.l	#395,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o395:
	lea	($203307E).l,a0
	lea	($2033080).l,a1
	lea	($2033040).l,a2
	move.l	#$CD5AEDBA,(-64,a1)
	move.l	#$E8F7D31F,(-4,a1)
	move.l	#$F798ED59,(0,a1)
	move.l	#$F4D6E094,(4,a1)
	move.l	#$95BE1287,(8,a1)
	move.l	#$12329520,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(a1),d3
	move.w	d3,(20,a1)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l396:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b396
	dbra	d2,.l396
	cpusha	dc
	cinva	dc
	lea	($203307E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m396:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b396
	dbra	d2,.m396
	bra.s	.o396
.b396:	move.l	#396,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o396:
	lea	($2032DB9).l,a0
	lea	($2032DC0).l,a1
	lea	($2032D80).l,a2
	move.l	#$C3CBCB6E,(-64,a1)
	move.l	#$02819083,(-4,a1)
	move.l	#$E9AFD7F2,(0,a1)
	move.l	#$5396F876,(4,a1)
	move.l	#$FEE6DB04,(8,a1)
	move.l	#$B24CD304,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp1,(a0)
	move.l	(a1),d3
	move.l	(-2,a1),d4
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l397:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b397
	dbra	d2,.l397
	cpusha	dc
	cinva	dc
	lea	($2032DB9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m397:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b397
	dbra	d2,.m397
	bra.s	.o397
.b397:	move.l	#397,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o397:
	lea	($2031BBF).l,a0
	lea	($2031BC0).l,a1
	lea	($2031B80).l,a2
	move.l	#$4D9D9B7A,(-64,a1)
	move.l	#$90611824,(-4,a1)
	move.l	#$7499EB48,(0,a1)
	move.l	#$4D7A7B08,(4,a1)
	move.l	#$EE1CD660,(8,a1)
	move.l	#$B3BE69A4,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.s	fp2,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.s	fp2,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l398:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b398
	dbra	d2,.l398
	cpusha	dc
	cinva	dc
	lea	($2031BBF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m398:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b398
	dbra	d2,.m398
	bra.s	.o398
.b398:	move.l	#398,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o398:
	lea	($2032BF9).l,a0
	lea	($2032C00).l,a1
	lea	($2032BC0).l,a2
	move.l	#$491AED6C,(-64,a1)
	move.l	#$FF34C253,(-4,a1)
	move.l	#$63BAF297,(0,a1)
	move.l	#$165227C9,(4,a1)
	move.l	#$0E332104,(8,a1)
	move.l	#$C4C69992,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l399:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b399
	dbra	d2,.l399
	cpusha	dc
	cinva	dc
	lea	($2032BF9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m399:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b399
	dbra	d2,.m399
	bra.s	.o399
.b399:	move.l	#399,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o399:
	lea	($2031FFF).l,a0
	lea	($2032000).l,a1
	lea	($2031FC0).l,a2
	move.l	#$C544E382,(-64,a1)
	move.l	#$AB59B2B8,(-4,a1)
	move.l	#$8C7A74FB,(0,a1)
	move.l	#$B4CEA9C7,(4,a1)
	move.l	#$B709CFBD,(8,a1)
	move.l	#$0C7D7263,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l400:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b400
	dbra	d2,.l400
	cpusha	dc
	cinva	dc
	lea	($2031FFF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m400:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b400
	dbra	d2,.m400
	bra.s	.o400
.b400:	move.l	#400,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o400:
	lea	($203033E).l,a0
	lea	($2030340).l,a1
	lea	($2030300).l,a2
	move.l	#$EB897D1E,(-64,a1)
	move.l	#$A7DEF9D6,(-4,a1)
	move.l	#$E28D6959,(0,a1)
	move.l	#$4D265FFD,(4,a1)
	move.l	#$0B0314BB,(8,a1)
	move.l	#$3BCC5728,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l401:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b401
	dbra	d2,.l401
	cpusha	dc
	cinva	dc
	lea	($203033E).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m401:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b401
	dbra	d2,.m401
	bra.s	.o401
.b401:	move.l	#401,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o401:
	lea	($203303D).l,a0
	lea	($2033040).l,a1
	lea	($2033000).l,a2
	move.l	#$3D4DA866,(-64,a1)
	move.l	#$826DEC4C,(-4,a1)
	move.l	#$08118944,(0,a1)
	move.l	#$99961F50,(4,a1)
	move.l	#$E504BC3E,(8,a1)
	move.l	#$2C962682,(60,a1)
	nop
	fmove.d	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l402:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b402
	dbra	d2,.l402
	cpusha	dc
	cinva	dc
	lea	($203303D).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m402:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b402
	dbra	d2,.m402
	bra.s	.o402
.b402:	move.l	#402,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o402:
	lea	($2031EB5).l,a0
	lea	($2031EC0).l,a1
	lea	($2031E80).l,a2
	move.l	#$DFE9FD53,(-64,a1)
	move.l	#$64ABDFFE,(-4,a1)
	move.l	#$BC2FBDBB,(0,a1)
	move.l	#$35A7C4AD,(4,a1)
	move.l	#$2693A572,(8,a1)
	move.l	#$3B63484C,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l403:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b403
	dbra	d2,.l403
	cpusha	dc
	cinva	dc
	lea	($2031EB5).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m403:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b403
	dbra	d2,.m403
	bra.s	.o403
.b403:	move.l	#403,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o403:
	lea	($203087D).l,a0
	lea	($2030880).l,a1
	lea	($2030840).l,a2
	move.l	#$FD18D451,(-64,a1)
	move.l	#$016D9040,(-4,a1)
	move.l	#$2C9010C6,(0,a1)
	move.l	#$4227108C,(4,a1)
	move.l	#$5C55D1FA,(8,a1)
	move.l	#$88EAFBBE,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmove.s	fp3,(a0)
	nop
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l404:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b404
	dbra	d2,.l404
	cpusha	dc
	cinva	dc
	lea	($203087D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m404:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b404
	dbra	d2,.m404
	bra.s	.o404
.b404:	move.l	#404,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o404:
	lea	($2031239).l,a0
	lea	($2031240).l,a1
	lea	($2031200).l,a2
	move.l	#$F525CBDF,(-64,a1)
	move.l	#$B6651A90,(-4,a1)
	move.l	#$81A1D603,(0,a1)
	move.l	#$9AD11E88,(4,a1)
	move.l	#$4A245409,(8,a1)
	move.l	#$8A325AE6,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l405:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b405
	dbra	d2,.l405
	cpusha	dc
	cinva	dc
	lea	($2031239).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m405:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b405
	dbra	d2,.m405
	bra.s	.o405
.b405:	move.l	#405,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o405:
	lea	($203117A).l,a0
	lea	($2031180).l,a1
	lea	($2031140).l,a2
	move.l	#$DF76F1A6,(-64,a1)
	move.l	#$58D83652,(-4,a1)
	move.l	#$398488CE,(0,a1)
	move.l	#$076568B3,(4,a1)
	move.l	#$5BF7AEA6,(8,a1)
	move.l	#$8B02861D,(60,a1)
	nop
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp1,(a0)
	move.b	(-1,a1),d3
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l406:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b406
	dbra	d2,.l406
	cpusha	dc
	cinva	dc
	lea	($203117A).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m406:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b406
	dbra	d2,.m406
	bra.s	.o406
.b406:	move.l	#406,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o406:
	lea	($20305FF).l,a0
	lea	($2030600).l,a1
	lea	($20305C0).l,a2
	move.l	#$26320FCB,(-64,a1)
	move.l	#$6929B454,(-4,a1)
	move.l	#$650276F5,(0,a1)
	move.l	#$70C65E9B,(4,a1)
	move.l	#$4D246B84,(8,a1)
	move.l	#$2BCF7288,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp3,(a0)
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l407:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b407
	dbra	d2,.l407
	cpusha	dc
	cinva	dc
	lea	($20305FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m407:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b407
	dbra	d2,.m407
	bra.s	.o407
.b407:	move.l	#407,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o407:
	lea	($2030DFE).l,a0
	lea	($2030E00).l,a1
	lea	($2030DC0).l,a2
	move.l	#$B2D788BD,(-64,a1)
	move.l	#$67A5BE6D,(-4,a1)
	move.l	#$9B760225,(0,a1)
	move.l	#$551A362D,(4,a1)
	move.l	#$06477D00,(8,a1)
	move.l	#$5F9C4F16,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	move.w	d3,(20,a1)
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l408:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b408
	dbra	d2,.l408
	cpusha	dc
	cinva	dc
	lea	($2030DFE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m408:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b408
	dbra	d2,.m408
	bra.s	.o408
.b408:	move.l	#408,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o408:
	lea	($2032B3F).l,a0
	lea	($2032B40).l,a1
	lea	($2032B00).l,a2
	move.l	#$04E429B4,(-64,a1)
	move.l	#$594411E6,(-4,a1)
	move.l	#$0E029670,(0,a1)
	move.l	#$5CE5B364,(4,a1)
	move.l	#$BAE1DE8C,(8,a1)
	move.l	#$1C110312,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.s	fp0,(a0)
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l409:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b409
	dbra	d2,.l409
	cpusha	dc
	cinva	dc
	lea	($2032B3F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m409:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b409
	dbra	d2,.m409
	bra.s	.o409
.b409:	move.l	#409,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o409:
	lea	($2030DB5).l,a0
	lea	($2030DC0).l,a1
	lea	($2030D80).l,a2
	move.l	#$B4BB8EEB,(-64,a1)
	move.l	#$3BA667D3,(-4,a1)
	move.l	#$3ADB8C36,(0,a1)
	move.l	#$A8EA4AC0,(4,a1)
	move.l	#$5636F21B,(8,a1)
	move.l	#$53265CD1,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp1,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l410:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b410
	dbra	d2,.l410
	cpusha	dc
	cinva	dc
	lea	($2030DB5).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m410:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b410
	dbra	d2,.m410
	bra.s	.o410
.b410:	move.l	#410,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o410:
	lea	($20317FD).l,a0
	lea	($2031800).l,a1
	lea	($20317C0).l,a2
	move.l	#$E72A2274,(-64,a1)
	move.l	#$E73B8F28,(-4,a1)
	move.l	#$0DCAAD7B,(0,a1)
	move.l	#$D8CDBC0B,(4,a1)
	move.l	#$1BD1EC71,(8,a1)
	move.l	#$11F2D641,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	fmove.l	fp3,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l411:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b411
	dbra	d2,.l411
	cpusha	dc
	cinva	dc
	lea	($20317FD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m411:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b411
	dbra	d2,.m411
	bra.s	.o411
.b411:	move.l	#411,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o411:
	lea	($20309FE).l,a0
	lea	($2030A00).l,a1
	lea	($20309C0).l,a2
	move.l	#$5302B3E3,(-64,a1)
	move.l	#$58C41F0B,(-4,a1)
	move.l	#$4B23301A,(0,a1)
	move.l	#$ECEB40FE,(4,a1)
	move.l	#$F3D4DD5F,(8,a1)
	move.l	#$BF51DDA0,(60,a1)
	nop
	tst.l	(a1)
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l412:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b412
	dbra	d2,.l412
	cpusha	dc
	cinva	dc
	lea	($20309FE).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m412:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b412
	dbra	d2,.m412
	bra.s	.o412
.b412:	move.l	#412,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o412:
	lea	($2030DBF).l,a0
	lea	($2030DC0).l,a1
	lea	($2030D80).l,a2
	move.l	#$5F327ED9,(-64,a1)
	move.l	#$4B29A363,(-4,a1)
	move.l	#$8C681E03,(0,a1)
	move.l	#$D46FA782,(4,a1)
	move.l	#$AF0FDB67,(8,a1)
	move.l	#$33A08AA2,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l413:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b413
	dbra	d2,.l413
	cpusha	dc
	cinva	dc
	lea	($2030DBF).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m413:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b413
	dbra	d2,.m413
	bra.s	.o413
.b413:	move.l	#413,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o413:
	lea	($203173F).l,a0
	lea	($2031740).l,a1
	lea	($2031700).l,a2
	move.l	#$530CC4C5,(-64,a1)
	move.l	#$ACC04588,(-4,a1)
	move.l	#$4838D7BF,(0,a1)
	move.l	#$F02A8989,(4,a1)
	move.l	#$379D3C96,(8,a1)
	move.l	#$1B0727C8,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.l	fp3,(a0)
	move.b	(-1,a1),d3
	nop
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l414:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b414
	dbra	d2,.l414
	cpusha	dc
	cinva	dc
	lea	($203173F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m414:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b414
	dbra	d2,.m414
	bra.s	.o414
.b414:	move.l	#414,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o414:
	lea	($20305BF).l,a0
	lea	($20305C0).l,a1
	lea	($2030580).l,a2
	move.l	#$CE3B69E8,(-64,a1)
	move.l	#$F8637BE0,(-4,a1)
	move.l	#$1174B813,(0,a1)
	move.l	#$D3770646,(4,a1)
	move.l	#$F17BB766,(8,a1)
	move.l	#$07045483,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l415:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b415
	dbra	d2,.l415
	cpusha	dc
	cinva	dc
	lea	($20305BF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m415:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b415
	dbra	d2,.m415
	bra.s	.o415
.b415:	move.l	#415,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o415:
	lea	($2031EFE).l,a0
	lea	($2031F00).l,a1
	lea	($2031EC0).l,a2
	move.l	#$0C2AEF6E,(-64,a1)
	move.l	#$78226A12,(-4,a1)
	move.l	#$504606D2,(0,a1)
	move.l	#$D56D28D4,(4,a1)
	move.l	#$BCE984D6,(8,a1)
	move.l	#$C20A9D11,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	nop
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l416:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b416
	dbra	d2,.l416
	cpusha	dc
	cinva	dc
	lea	($2031EFE).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m416:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b416
	dbra	d2,.m416
	bra.s	.o416
.b416:	move.l	#416,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o416:
	lea	($2030D7A).l,a0
	lea	($2030D80).l,a1
	lea	($2030D40).l,a2
	move.l	#$896FADD0,(-64,a1)
	move.l	#$71023059,(-4,a1)
	move.l	#$68557956,(0,a1)
	move.l	#$11FB5882,(4,a1)
	move.l	#$5B97DA43,(8,a1)
	move.l	#$EA5E66DA,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l417:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b417
	dbra	d2,.l417
	cpusha	dc
	cinva	dc
	lea	($2030D7A).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m417:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b417
	dbra	d2,.m417
	bra.s	.o417
.b417:	move.l	#417,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o417:
	lea	($203187F).l,a0
	lea	($2031880).l,a1
	lea	($2031840).l,a2
	move.l	#$F2F6C861,(-64,a1)
	move.l	#$0ACEEEBC,(-4,a1)
	move.l	#$9896EEA2,(0,a1)
	move.l	#$389F7680,(4,a1)
	move.l	#$F294D9ED,(8,a1)
	move.l	#$554CBE8E,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l418:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b418
	dbra	d2,.l418
	cpusha	dc
	cinva	dc
	lea	($203187F).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m418:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b418
	dbra	d2,.m418
	bra.s	.o418
.b418:	move.l	#418,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o418:
	lea	($20308BC).l,a0
	lea	($20308C0).l,a1
	lea	($2030880).l,a2
	move.l	#$4EE76B9A,(-64,a1)
	move.l	#$21737351,(-4,a1)
	move.l	#$E4979D56,(0,a1)
	move.l	#$4F2B8102,(4,a1)
	move.l	#$28C2F35E,(8,a1)
	move.l	#$8369535A,(60,a1)
	nop
	fmove.x	fp3,(a0)
	move.l	(a1),d3
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l419:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b419
	dbra	d2,.l419
	cpusha	dc
	cinva	dc
	lea	($20308BC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m419:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b419
	dbra	d2,.m419
	bra.s	.o419
.b419:	move.l	#419,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o419:
	lea	($203033F).l,a0
	lea	($2030340).l,a1
	lea	($2030300).l,a2
	move.l	#$1851C517,(-64,a1)
	move.l	#$4722E27D,(-4,a1)
	move.l	#$86139AC1,(0,a1)
	move.l	#$DFAC1050,(4,a1)
	move.l	#$E64FE935,(8,a1)
	move.l	#$DF1B3E42,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l420:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b420
	dbra	d2,.l420
	cpusha	dc
	cinva	dc
	lea	($203033F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m420:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b420
	dbra	d2,.m420
	bra.s	.o420
.b420:	move.l	#420,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o420:
	lea	($2031DB9).l,a0
	lea	($2031DC0).l,a1
	lea	($2031D80).l,a2
	move.l	#$3F6D9411,(-64,a1)
	move.l	#$FDCEBF9D,(-4,a1)
	move.l	#$0D078219,(0,a1)
	move.l	#$18A79059,(4,a1)
	move.l	#$DF12A3A6,(8,a1)
	move.l	#$9F5E7142,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp2,(a0)
	nop
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l421:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b421
	dbra	d2,.l421
	cpusha	dc
	cinva	dc
	lea	($2031DB9).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m421:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b421
	dbra	d2,.m421
	bra.s	.o421
.b421:	move.l	#421,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o421:
	lea	($2031FF8).l,a0
	lea	($2032000).l,a1
	lea	($2031FC0).l,a2
	move.l	#$353CC820,(-64,a1)
	move.l	#$9A16E81A,(-4,a1)
	move.l	#$AD0FEB4B,(0,a1)
	move.l	#$BF6734A8,(4,a1)
	move.l	#$19247853,(8,a1)
	move.l	#$E2F541CB,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmove.x	fp0,(a0)
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l422:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b422
	dbra	d2,.l422
	cpusha	dc
	cinva	dc
	lea	($2031FF8).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m422:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b422
	dbra	d2,.m422
	bra.s	.o422
.b422:	move.l	#422,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o422:
	lea	($2031037).l,a0
	lea	($2031040).l,a1
	lea	($2031000).l,a2
	move.l	#$A3C0555D,(-64,a1)
	move.l	#$B88BFFBC,(-4,a1)
	move.l	#$9D719977,(0,a1)
	move.l	#$A5DA7417,(4,a1)
	move.l	#$B6E07B4F,(8,a1)
	move.l	#$F127EE3C,(60,a1)
	nop
	tst.l	(a1)
	fmove.x	fp1,(a0)
	move.l	(a1),d3
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l423:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b423
	dbra	d2,.l423
	cpusha	dc
	cinva	dc
	lea	($2031037).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m423:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b423
	dbra	d2,.m423
	bra.s	.o423
.b423:	move.l	#423,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o423:
	lea	($203243F).l,a0
	lea	($2032440).l,a1
	lea	($2032400).l,a2
	move.l	#$ECBE8F4A,(-64,a1)
	move.l	#$677C77E7,(-4,a1)
	move.l	#$46BE1011,(0,a1)
	move.l	#$1A789E0D,(4,a1)
	move.l	#$62E564B9,(8,a1)
	move.l	#$5F84B398,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp3,(a0)
	move.b	(-1,a1),d3
	move.b	(-1,a1),d3
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l424:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b424
	dbra	d2,.l424
	cpusha	dc
	cinva	dc
	lea	($203243F).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m424:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b424
	dbra	d2,.m424
	bra.s	.o424
.b424:	move.l	#424,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o424:
	lea	($2031D7F).l,a0
	lea	($2031D80).l,a1
	lea	($2031D40).l,a2
	move.l	#$DCF8CCC9,(-64,a1)
	move.l	#$86B99249,(-4,a1)
	move.l	#$0705C2C8,(0,a1)
	move.l	#$820BC8C1,(4,a1)
	move.l	#$C17B9B69,(8,a1)
	move.l	#$CBEEEA7E,(60,a1)
	nop
	tst.l	(a1)
	fmove.d	fp1,(a0)
	nop
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l425:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b425
	dbra	d2,.l425
	cpusha	dc
	cinva	dc
	lea	($2031D7F).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m425:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b425
	dbra	d2,.m425
	bra.s	.o425
.b425:	move.l	#425,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o425:
	lea	($203053F).l,a0
	lea	($2030540).l,a1
	lea	($2030500).l,a2
	move.l	#$5AC58EDF,(-64,a1)
	move.l	#$48EDC2CE,(-4,a1)
	move.l	#$9CEC23D7,(0,a1)
	move.l	#$A184F6EA,(4,a1)
	move.l	#$4540DB6D,(8,a1)
	move.l	#$1E62EA34,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp0,(a0)
	nop
	fmove.x	fp0,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l426:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b426
	dbra	d2,.l426
	cpusha	dc
	cinva	dc
	lea	($203053F).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m426:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b426
	dbra	d2,.m426
	bra.s	.o426
.b426:	move.l	#426,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o426:
	lea	($2032F3E).l,a0
	lea	($2032F40).l,a1
	lea	($2032F00).l,a2
	move.l	#$E5A20F07,(-64,a1)
	move.l	#$B009A58F,(-4,a1)
	move.l	#$22D327BD,(0,a1)
	move.l	#$51949C94,(4,a1)
	move.l	#$76F38A25,(8,a1)
	move.l	#$2388AF27,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.d	fp2,(a0)
	move.l	(a1),d3
	move.l	(a1),d3
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l427:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b427
	dbra	d2,.l427
	cpusha	dc
	cinva	dc
	lea	($2032F3E).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m427:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b427
	dbra	d2,.m427
	bra.s	.o427
.b427:	move.l	#427,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o427:
	lea	($2030ABF).l,a0
	lea	($2030AC0).l,a1
	lea	($2030A80).l,a2
	move.l	#$A83BC061,(-64,a1)
	move.l	#$EA30ADFB,(-4,a1)
	move.l	#$095392B6,(0,a1)
	move.l	#$9A5C9534,(4,a1)
	move.l	#$BB77EB7D,(8,a1)
	move.l	#$35D13DA4,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l428:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b428
	dbra	d2,.l428
	cpusha	dc
	cinva	dc
	lea	($2030ABF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m428:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b428
	dbra	d2,.m428
	bra.s	.o428
.b428:	move.l	#428,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o428:
	lea	($203233F).l,a0
	lea	($2032340).l,a1
	lea	($2032300).l,a2
	move.l	#$EBFFA0CB,(-64,a1)
	move.l	#$82CD065C,(-4,a1)
	move.l	#$67FE4FAF,(0,a1)
	move.l	#$E81AC7EA,(4,a1)
	move.l	#$0C5CE521,(8,a1)
	move.l	#$E85ADB95,(60,a1)
	nop
	tst.l	(a1)
	fmove.w	fp2,(a0)
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l429:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b429
	dbra	d2,.l429
	cpusha	dc
	cinva	dc
	lea	($203233F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m429:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b429
	dbra	d2,.m429
	bra.s	.o429
.b429:	move.l	#429,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o429:
	lea	($20326FC).l,a0
	lea	($2032700).l,a1
	lea	($20326C0).l,a2
	move.l	#$8DD55821,(-64,a1)
	move.l	#$EB5DCE1E,(-4,a1)
	move.l	#$E05F0180,(0,a1)
	move.l	#$17E90DD6,(4,a1)
	move.l	#$B1554F10,(8,a1)
	move.l	#$2C070DB1,(60,a1)
	nop
	tst.l	(-4,a1)
	fmove.x	fp3,(a0)
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l430:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b430
	dbra	d2,.l430
	cpusha	dc
	cinva	dc
	lea	($20326FC).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m430:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b430
	dbra	d2,.m430
	bra.s	.o430
.b430:	move.l	#430,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o430:
	lea	($20310FF).l,a0
	lea	($2031100).l,a1
	lea	($20310C0).l,a2
	move.l	#$D6477DE6,(-64,a1)
	move.l	#$34E20C37,(-4,a1)
	move.l	#$4D4EA8CD,(0,a1)
	move.l	#$0633C08D,(4,a1)
	move.l	#$9C3D7EBB,(8,a1)
	move.l	#$AAC2D440,(60,a1)
	nop
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp1,(a0)
	nop
	fmove.s	fp1,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l431:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b431
	dbra	d2,.l431
	cpusha	dc
	cinva	dc
	lea	($20310FF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m431:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b431
	dbra	d2,.m431
	bra.s	.o431
.b431:	move.l	#431,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o431:
	lea	($20317FB).l,a0
	lea	($2031800).l,a1
	lea	($20317C0).l,a2
	move.l	#$7C688A4F,(-64,a1)
	move.l	#$BEC595AB,(-4,a1)
	move.l	#$D8ECA898,(0,a1)
	move.l	#$56AFF48E,(4,a1)
	move.l	#$590BCB1B,(8,a1)
	move.l	#$5344CFFD,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp0,(a0)
	move.w	d3,(20,a1)
	move.b	(-1,a1),d3
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l432:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b432
	dbra	d2,.l432
	cpusha	dc
	cinva	dc
	lea	($20317FB).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m432:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b432
	dbra	d2,.m432
	bra.s	.o432
.b432:	move.l	#432,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o432:
	lea	($2032E7D).l,a0
	lea	($2032E80).l,a1
	lea	($2032E40).l,a2
	move.l	#$3943642B,(-64,a1)
	move.l	#$892F0B66,(-4,a1)
	move.l	#$B0C81447,(0,a1)
	move.l	#$D08C3D3A,(4,a1)
	move.l	#$F4B5D3AF,(8,a1)
	move.l	#$4E13FC82,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.s	fp3,(a0)
	move.l	(a1),d3
	move.b	(-1,a1),d3
	fmove.s	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l433:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b433
	dbra	d2,.l433
	cpusha	dc
	cinva	dc
	lea	($2032E7D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m433:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b433
	dbra	d2,.m433
	bra.s	.o433
.b433:	move.l	#433,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o433:
	lea	($203093F).l,a0
	lea	($2030940).l,a1
	lea	($2030900).l,a2
	move.l	#$C42300CD,(-64,a1)
	move.l	#$0444DCD4,(-4,a1)
	move.l	#$50FBC63A,(0,a1)
	move.l	#$C205A0B4,(4,a1)
	move.l	#$D91EAF9A,(8,a1)
	move.l	#$06575EB7,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	move.b	(-1,a1),d3
	move.l	(-2,a1),d4
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l434:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b434
	dbra	d2,.l434
	cpusha	dc
	cinva	dc
	lea	($203093F).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m434:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b434
	dbra	d2,.m434
	bra.s	.o434
.b434:	move.l	#434,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o434:
	lea	($2032F3F).l,a0
	lea	($2032F40).l,a1
	lea	($2032F00).l,a2
	move.l	#$0D8ADC21,(-64,a1)
	move.l	#$90476FD9,(-4,a1)
	move.l	#$6CCB9534,(0,a1)
	move.l	#$D9E0D314,(4,a1)
	move.l	#$F67B367C,(8,a1)
	move.l	#$CFC5896E,(60,a1)
	nop
	cpushl	dc,(a1)
	fmove.d	fp1,(a0)
	nop
	move.l	(-2,a1),d4
	fmove.d	fp1,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l435:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b435
	dbra	d2,.l435
	cpusha	dc
	cinva	dc
	lea	($2032F3F).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m435:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b435
	dbra	d2,.m435
	bra.s	.o435
.b435:	move.l	#435,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o435:
	lea	($2032AFF).l,a0
	lea	($2032B00).l,a1
	lea	($2032AC0).l,a2
	move.l	#$1CE3958B,(-64,a1)
	move.l	#$D5020960,(-4,a1)
	move.l	#$03E6DFCC,(0,a1)
	move.l	#$3C77B13C,(4,a1)
	move.l	#$2A72D0DB,(8,a1)
	move.l	#$1EB289E4,(60,a1)
	nop
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l436:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b436
	dbra	d2,.l436
	cpusha	dc
	cinva	dc
	lea	($2032AFF).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m436:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b436
	dbra	d2,.m436
	bra.s	.o436
.b436:	move.l	#436,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o436:
	lea	($20321BD).l,a0
	lea	($20321C0).l,a1
	lea	($2032180).l,a2
	move.l	#$A6CA134A,(-64,a1)
	move.l	#$129B8FE9,(-4,a1)
	move.l	#$9D25EACD,(0,a1)
	move.l	#$90566C6E,(4,a1)
	move.l	#$7C30F11A,(8,a1)
	move.l	#$B6C5D236,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l437:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b437
	dbra	d2,.l437
	cpusha	dc
	cinva	dc
	lea	($20321BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m437:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b437
	dbra	d2,.m437
	bra.s	.o437
.b437:	move.l	#437,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o437:
	lea	($2031F3D).l,a0
	lea	($2031F40).l,a1
	lea	($2031F00).l,a2
	move.l	#$A8585B95,(-64,a1)
	move.l	#$EC3399B4,(-4,a1)
	move.l	#$9E9A5A37,(0,a1)
	move.l	#$C2EB8160,(4,a1)
	move.l	#$ABF6B2D2,(8,a1)
	move.l	#$C1C1289A,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.s	fp0,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.s	fp0,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l438:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b438
	dbra	d2,.l438
	cpusha	dc
	cinva	dc
	lea	($2031F3D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m438:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b438
	dbra	d2,.m438
	bra.s	.o438
.b438:	move.l	#438,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o438:
	lea	($20320BF).l,a0
	lea	($20320C0).l,a1
	lea	($2032080).l,a2
	move.l	#$BE17A5ED,(-64,a1)
	move.l	#$81101EA5,(-4,a1)
	move.l	#$10144474,(0,a1)
	move.l	#$548E5B80,(4,a1)
	move.l	#$0CBFF8CA,(8,a1)
	move.l	#$03348399,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp1,(a0)
	fmove.x	fp1,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l439:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b439
	dbra	d2,.l439
	cpusha	dc
	cinva	dc
	lea	($20320BF).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m439:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b439
	dbra	d2,.m439
	bra.s	.o439
.b439:	move.l	#439,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o439:
	lea	($2031E3B).l,a0
	lea	($2031E40).l,a1
	lea	($2031E00).l,a2
	move.l	#$73B3A566,(-64,a1)
	move.l	#$E175BDFC,(-4,a1)
	move.l	#$626A8C48,(0,a1)
	move.l	#$50B54223,(4,a1)
	move.l	#$2FB40A61,(8,a1)
	move.l	#$A211934D,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l440:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b440
	dbra	d2,.l440
	cpusha	dc
	cinva	dc
	lea	($2031E3B).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m440:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b440
	dbra	d2,.m440
	bra.s	.o440
.b440:	move.l	#440,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o440:
	lea	($2032AF9).l,a0
	lea	($2032B00).l,a1
	lea	($2032AC0).l,a2
	move.l	#$FFF68E58,(-64,a1)
	move.l	#$65571882,(-4,a1)
	move.l	#$A363189C,(0,a1)
	move.l	#$6BA5FBD1,(4,a1)
	move.l	#$1DC093F0,(8,a1)
	move.l	#$301612BB,(60,a1)
	nop
	cpushl	dc,(a2)
	fmove.x	fp2,(a0)
	move.w	d3,(20,a1)
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l441:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b441
	dbra	d2,.l441
	cpusha	dc
	cinva	dc
	lea	($2032AF9).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m441:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b441
	dbra	d2,.m441
	bra.s	.o441
.b441:	move.l	#441,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o441:
	lea	($203163D).l,a0
	lea	($2031640).l,a1
	lea	($2031600).l,a2
	move.l	#$D19EBC49,(-64,a1)
	move.l	#$4E07C067,(-4,a1)
	move.l	#$4F41B1A0,(0,a1)
	move.l	#$286BBA5D,(4,a1)
	move.l	#$A14AD226,(8,a1)
	move.l	#$77E6F61C,(60,a1)
	nop
	fmove.l	fp3,(a0)
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l442:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b442
	dbra	d2,.l442
	cpusha	dc
	cinva	dc
	lea	($203163D).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m442:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b442
	dbra	d2,.m442
	bra.s	.o442
.b442:	move.l	#442,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o442:
	lea	($20308FF).l,a0
	lea	($2030900).l,a1
	lea	($20308C0).l,a2
	move.l	#$DEDFB791,(-64,a1)
	move.l	#$9A0F41E6,(-4,a1)
	move.l	#$387D4D34,(0,a1)
	move.l	#$A28B0A1D,(4,a1)
	move.l	#$0734A17C,(8,a1)
	move.l	#$C81A7052,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.w	fp2,(a0)
	fmove.w	fp2,(ref).l
	moveq	#1,d2
	lea	(ref).l,a6
.l443:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b443
	dbra	d2,.l443
	cpusha	dc
	cinva	dc
	lea	($20308FF).l,a0
	moveq	#1,d2
	lea	(ref).l,a6
.m443:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b443
	dbra	d2,.m443
	bra.s	.o443
.b443:	move.l	#443,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o443:
	lea	($20328FC).l,a0
	lea	($2032900).l,a1
	lea	($20328C0).l,a2
	move.l	#$3033DEE4,(-64,a1)
	move.l	#$8E461FE5,(-4,a1)
	move.l	#$53A791CA,(0,a1)
	move.l	#$DFF39CE5,(4,a1)
	move.l	#$A6B924A9,(8,a1)
	move.l	#$3E1550EC,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.d	fp2,(a0)
	move.b	(-1,a1),d3
	nop
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l444:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b444
	dbra	d2,.l444
	cpusha	dc
	cinva	dc
	lea	($20328FC).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m444:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b444
	dbra	d2,.m444
	bra.s	.o444
.b444:	move.l	#444,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o444:
	lea	($2032138).l,a0
	lea	($2032140).l,a1
	lea	($2032100).l,a2
	move.l	#$0AC6B290,(-64,a1)
	move.l	#$8D8A7A5C,(-4,a1)
	move.l	#$69D718B4,(0,a1)
	move.l	#$9AC6F8B3,(4,a1)
	move.l	#$CAF52467,(8,a1)
	move.l	#$3B7A2EAF,(60,a1)
	nop
	cpushl	dc,(a2)
	tst.l	(a1)
	tst.l	(-4,a1)
	fmove.x	fp2,(a0)
	nop
	nop
	fmove.x	fp2,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l445:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b445
	dbra	d2,.l445
	cpusha	dc
	cinva	dc
	lea	($2032138).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m445:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b445
	dbra	d2,.m445
	bra.s	.o445
.b445:	move.l	#445,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o445:
	lea	($2031EBD).l,a0
	lea	($2031EC0).l,a1
	lea	($2031E80).l,a2
	move.l	#$367A1375,(-64,a1)
	move.l	#$5034C597,(-4,a1)
	move.l	#$95776623,(0,a1)
	move.l	#$C515E546,(4,a1)
	move.l	#$5160C775,(8,a1)
	move.l	#$A4AFE4F6,(60,a1)
	nop
	cpushl	dc,(a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp0,(a0)
	fmove.d	fp0,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l446:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b446
	dbra	d2,.l446
	cpusha	dc
	cinva	dc
	lea	($2031EBD).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m446:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b446
	dbra	d2,.m446
	bra.s	.o446
.b446:	move.l	#446,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o446:
	lea	($20311FC).l,a0
	lea	($2031200).l,a1
	lea	($20311C0).l,a2
	move.l	#$E4691749,(-64,a1)
	move.l	#$6AD3D246,(-4,a1)
	move.l	#$F3C67DD8,(0,a1)
	move.l	#$0D9D464E,(4,a1)
	move.l	#$9D98C491,(8,a1)
	move.l	#$31DC57FA,(60,a1)
	nop
	cpushl	dc,(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.d	fp2,(a0)
	fmove.d	fp2,(ref).l
	moveq	#7,d2
	lea	(ref).l,a6
.l447:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b447
	dbra	d2,.l447
	cpusha	dc
	cinva	dc
	lea	($20311FC).l,a0
	moveq	#7,d2
	lea	(ref).l,a6
.m447:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b447
	dbra	d2,.m447
	bra.s	.o447
.b447:	move.l	#447,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o447:
	lea	($2031138).l,a0
	lea	($2031140).l,a1
	lea	($2031100).l,a2
	move.l	#$4B04ED73,(-64,a1)
	move.l	#$F3F3D7FE,(-4,a1)
	move.l	#$9CE226CB,(0,a1)
	move.l	#$F45922C0,(4,a1)
	move.l	#$BB308AF1,(8,a1)
	move.l	#$706E885A,(60,a1)
	nop
	tst.l	(a1)
	tst.l	(-4,a1)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.x	fp3,(a0)
	move.w	d3,(20,a1)
	nop
	fmove.x	fp3,(ref).l
	moveq	#11,d2
	lea	(ref).l,a6
.l448:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b448
	dbra	d2,.l448
	cpusha	dc
	cinva	dc
	lea	($2031138).l,a0
	moveq	#11,d2
	lea	(ref).l,a6
.m448:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b448
	dbra	d2,.m448
	bra.s	.o448
.b448:	move.l	#448,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o448:
	lea	($20325BD).l,a0
	lea	($20325C0).l,a1
	lea	($2032580).l,a2
	move.l	#$9D112B10,(-64,a1)
	move.l	#$ADB26040,(-4,a1)
	move.l	#$E2123F0D,(0,a1)
	move.l	#$5F1ABB6B,(4,a1)
	move.l	#$1DC3C5CE,(8,a1)
	move.l	#$BCE05BDF,(60,a1)
	nop
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	fmul.x	fp1,fp1
	fmove.d	#3.14159265,fp1
	fmove.l	fp3,(a0)
	move.l	(-2,a1),d4
	fmove.l	fp3,(ref).l
	moveq	#3,d2
	lea	(ref).l,a6
.l449:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b449
	dbra	d2,.l449
	cpusha	dc
	cinva	dc
	lea	($20325BD).l,a0
	moveq	#3,d2
	lea	(ref).l,a6
.m449:	move.b	(a6)+,d0
	cmp.b	(a0)+,d0
	bne	.b449
	dbra	d2,.m449
	bra.s	.o449
.b449:	move.l	#449,(LOGREG).l
	move.l	a0,(LOGREG).l
	jmp	fail
.o449:
	jmp	pass
	cnop	0,4
big:	dc.l	$C1230000,$89ABCDEF,$01234567
ref:	ds.l	4
