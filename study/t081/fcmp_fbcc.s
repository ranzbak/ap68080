	org	0
	dc.l	$3400
	dc.l	start
	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	fmove.l	#3,fp1
	fmove.l	#4,fp2
	fmove.l	#0,fp3
	moveq	#0,d3
	move.l	#200,d0
	move.w	#1,($F108).l
	cnop	0,16
.a:	fcmp.x	fp1,fp2
	fblt.w	.x
	fcmp.x	fp1,fp2
	fblt.w	.x
	fcmp.x	fp1,fp2
	fblt.w	.x
	fcmp.x	fp1,fp2
	fblt.w	.x
	subq.l	#1,d0
	bne.s	.a
	move.l	#200,d0
	move.w	#2,($F108).l
	cnop	0,16
.b:	ftst.x	fp1
	fbeq.w	.x
	addq.l	#1,d3
	addq.l	#1,d4
	ftst.x	fp2
	fbeq.w	.x
	addq.l	#1,d3
	addq.l	#1,d4
	subq.l	#1,d0
	bne.s	.b
	move.l	#200,d0
	move.w	#3,($F108).l
	cnop	0,16
.c:	fadd.x	fp1,fp3
	fcmp.x	fp1,fp3
	fbgt.w	.d
.d:	subq.l	#1,d0
	bne.s	.c
	move.w	#4,($F108).l
	move.w	#$600D,($F102).l
	bra.s	*
.x:	move.w	#$BAD,($F102).l
	bra.s	*
