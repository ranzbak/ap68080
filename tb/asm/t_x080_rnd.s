; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080, 68080 integer additions, random: written by tb/tools/gen_x080_rnd.py, whose header is the description.
; Only of use in lock step (tb/run_lock.sh).  Without the 68080 part: passes at once.
	org	0
	dc.l	$B800,start
	dc.l	bad,bad,trap,bad,bad,bad,trap,trace,bad,trap
	rept	13
	dc.l	bad
	endr
	dc.l	irq1,irq2,irq3,irq4,irq5,irq6,irq7
	rept	224
	dc.l	bad
	endr
start:	move.l	($F2E8).l,d0
	btst	#3,d0
	beq	pass0
	move.l	#$0100C040,d0		; the bench's registers, not cached
	movec	d0,dtt1
	move.l	#$0000C020,d0		; all else: copyback
	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	($3E00).w,a0
	move.w	#$4000,d0
	moveq	#15,d1
.p:	clr.w	(a0)+
	move.w	d0,(a0)+
	add.w	#38,d0
	dbra	d1,.p
	lea	($3F00).w,a0
	move.l	#$12345678,d0
	move.w	#$1BF,d1
.m:	move.l	d0,(a0)+
	rol.l	#5,d0
	add.l	#$9E3779B9,d0
	dbra	d1,.m
	lea	($B000).l,a0
	move.l	a0,usp
	lea	($4100).w,a0
	dc.w	$FE18,$0001		; LOAD (a0)+,0
	dc.w	$FE18,$0101		; LOAD (a0)+,1
	dc.w	$FE18,$0201		; LOAD (a0)+,2
	dc.w	$FE18,$0301		; LOAD (a0)+,3
	dc.w	$FE18,$0401		; LOAD (a0)+,4
	dc.w	$FE18,$0501		; LOAD (a0)+,5
	dc.w	$FE18,$0601		; LOAD (a0)+,6
	dc.w	$FE18,$0701		; LOAD (a0)+,7
	dc.w	$FE18,$0801		; LOAD (a0)+,8
	dc.w	$FE18,$0901		; LOAD (a0)+,9
	dc.w	$FE18,$0A01		; LOAD (a0)+,10
	dc.w	$FE18,$0B01		; LOAD (a0)+,11
	dc.w	$FE18,$0C01		; LOAD (a0)+,12
	dc.w	$FE18,$0D01		; LOAD (a0)+,13
	dc.w	$FE18,$0E01		; LOAD (a0)+,14
	dc.w	$FE18,$0F01		; LOAD (a0)+,15
	dc.w	$FE58,$0001		; LOAD (a0)+,16
	dc.w	$FE58,$0101		; LOAD (a0)+,17
	dc.w	$FE58,$0201		; LOAD (a0)+,18
	dc.w	$FE58,$0301		; LOAD (a0)+,19
	dc.w	$FE58,$0401		; LOAD (a0)+,20
	dc.w	$FE58,$0501		; LOAD (a0)+,21
	dc.w	$FE58,$0601		; LOAD (a0)+,22
	dc.w	$FE58,$0701		; LOAD (a0)+,23
	dc.w	$FE58,$0801		; LOAD (a0)+,24
	dc.w	$FE58,$0901		; LOAD (a0)+,25
	dc.w	$FE58,$0A01		; LOAD (a0)+,26
	dc.w	$FE58,$0B01		; LOAD (a0)+,27
	dc.w	$FE58,$0C01		; LOAD (a0)+,28
	dc.w	$FE58,$0D01		; LOAD (a0)+,29
	dc.w	$FE58,$0E01		; LOAD (a0)+,30
	dc.w	$FE58,$0F01		; LOAD (a0)+,31
	dc.w	$1058			; MOVEA.L (a0)+,B0
	dc.w	$1258			; MOVEA.L (a0)+,B1
	dc.w	$1458			; MOVEA.L (a0)+,B2
	dc.w	$1658			; MOVEA.L (a0)+,B3
	dc.w	$1858			; MOVEA.L (a0)+,B4
	dc.w	$1A58			; MOVEA.L (a0)+,B5
	dc.w	$1C58			; MOVEA.L (a0)+,B6
	dc.w	$1E58			; MOVEA.L (a0)+,B7
	move.l	a0,a5
	move.l	a0,a6
	move.w	#8,($0100F172).l	; +irq=rand
	move.w	#$2000,sr
	jmp	code

irq1:	move.w	#1,($0100F172).l
	bra.s	irq
irq2:	move.w	#2,($0100F172).l
	bra.s	irq
irq3:	move.w	#3,($0100F172).l
	bra.s	irq
irq4:	move.w	#4,($0100F172).l
	bra.s	irq
irq5:	move.w	#5,($0100F172).l
	bra.s	irq
irq6:	move.w	#6,($0100F172).l
	bra.s	irq
irq7:	move.w	#7,($0100F172).l
irq:	dc.w	$7105,$4681		; NOT.L E1, twice: the temporaries the interrupted program uses as well
	dc.w	$7105,$4681
	rte
trap:	move.l	resume,2(sp)
trace:	rte
dump:	lea	($7000).w,a0
	dc.w	$FE18,$0004		; STORE D0,(a0)+
	dc.w	$FE18,$1004		; STORE D1,(a0)+
	dc.w	$FE18,$2004		; STORE D2,(a0)+
	dc.w	$FE18,$3004		; STORE D3,(a0)+
	dc.w	$FE18,$4004		; STORE D4,(a0)+
	dc.w	$FE18,$5004		; STORE D5,(a0)+
	dc.w	$FE18,$6004		; STORE D6,(a0)+
	dc.w	$FE18,$7004		; STORE D7,(a0)+
	dc.w	$FE18,$8004		; STORE E0,(a0)+
	dc.w	$FE18,$9004		; STORE E1,(a0)+
	dc.w	$FE18,$A004		; STORE E2,(a0)+
	dc.w	$FE18,$B004		; STORE E3,(a0)+
	dc.w	$FE18,$C004		; STORE E4,(a0)+
	dc.w	$FE18,$D004		; STORE E5,(a0)+
	dc.w	$FE18,$E004		; STORE E6,(a0)+
	dc.w	$FE18,$F004		; STORE E7,(a0)+
	dc.w	$FE98,$0004		; STORE E8,(a0)+
	dc.w	$FE98,$1004		; STORE E9,(a0)+
	dc.w	$FE98,$2004		; STORE E10,(a0)+
	dc.w	$FE98,$3004		; STORE E11,(a0)+
	dc.w	$FE98,$4004		; STORE E12,(a0)+
	dc.w	$FE98,$5004		; STORE E13,(a0)+
	dc.w	$FE98,$6004		; STORE E14,(a0)+
	dc.w	$FE98,$7004		; STORE E15,(a0)+
	dc.w	$FE98,$8004		; STORE E16,(a0)+
	dc.w	$FE98,$9004		; STORE E17,(a0)+
	dc.w	$FE98,$A004		; STORE E18,(a0)+
	dc.w	$FE98,$B004		; STORE E19,(a0)+
	dc.w	$FE98,$C004		; STORE E20,(a0)+
	dc.w	$FE98,$D004		; STORE E21,(a0)+
	dc.w	$FE98,$E004		; STORE E22,(a0)+
	dc.w	$FE98,$F004		; STORE E23,(a0)+
	dc.w	$10C8			; MOVE.L B0,(a0)+
	dc.w	$10C9			; MOVE.L B1,(a0)+
	dc.w	$10CA			; MOVE.L B2,(a0)+
	dc.w	$10CB			; MOVE.L B3,(a0)+
	dc.w	$10CC			; MOVE.L B4,(a0)+
	dc.w	$10CD			; MOVE.L B5,(a0)+
	dc.w	$10CE			; MOVE.L B6,(a0)+
	dc.w	$10CF			; MOVE.L B7,(a0)+
	lea	($4080).w,a0
	lea	($4120).w,a1
	lea	($41C1).w,a2
	lea	($4202).w,a3
	moveq	#20,d7
	rts
resume:	dc.l	0
pass:	move.w	#0,($0100F172).l
	move.w	#$600D,($0100F102).l
s:	bra.s	s
pass0:	move.w	#$600D,($F102).l
	bra.s	s
bad:	move.w	#1,($0100F100).l
	move.w	#$BAD0,($0100F102).l
	bra.s	s
	org	$10000
code:
	bsr.l	dump
	dc.w	$CC86
	dc.w	$4C39,$343C,$0000,$413C
	dc.w	$1678,$40C6
	dc.w	$B283
	dc.w	$FE99,$C004
	move.l	#t1,resume
	dc.w	$4E7B,$281D
t1:
	dc.w	$FEA3,$5004
	dc.w	$FEB2,$9004,$7830
	dc.w	$4C30,$2C61,$01E2,$3E30,$000A
	dc.w	$F632,$EA13
	dc.w	$8884
	dc.w	$7107,$0683,$F848,$B6AD
	dc.w	$0E40,$3013
	dc.w	$710C,$0046,$5E85
	dc.w	$1389,$7E0A
	dc.w	$4C33,$00BD,$7A2A
	dc.w	$1288
	dc.w	$4CC5,$4CA3
	dc.w	$0E52,$081E
	dc.w	$7102,$E505
	dc.w	$7107,$E04E
	dc.w	$2A3A,$000A
	dc.w	$0E78,$0466,$4104
	dc.w	$0E79,$081E,$0000,$40CA
	dc.w	$7105,$4446
	bsr.l	dump
	dc.w	$7101,$2C38,$40D2
	dc.w	$7108,$2184,$7C1C
	move.l	#t2,resume
	dc.w	$4E7B,$781D
t2:
	dc.w	$7100,$3811
	dc.w	$4CC1,$534A
	dc.w	$0E50,$5CD0
	dc.w	$0E31,$04B4,$7C38
	dc.w	$4E7A,$281C
	dc.w	$7108,$0883,$009D
	dc.w	$0EBB,$1090,$78F8
	dc.w	$0E83,$D110
	dc.w	$F631,$5AF0
	dc.w	$7108,$1185,$7A10
	dc.w	$128E
	dc.w	$4E7A,$D81D
	move.l	#t3,resume
	dc.w	$4C01,$2420
t3:
	dc.w	$0E92,$00D0
	dc.w	$550E
	dc.w	$7107,$EAC1,$03D4
	dc.w	$5AC1
	dc.w	$4C05,$5000
	dc.w	$7102,$4DC4
	dc.w	$4E7A,$E81D
	dc.w	$7103,$E881
	dc.w	$EC9D
	dc.w	$FF00,$2508
	bsr.l	dump
	dc.w	$FE39,$5004,$0000,$412E
	dc.w	$0E33,$4CC1,$7CDE
	dc.w	$0E1B,$081E
	dc.w	$138C,$7C04
	dc.w	$FECA,$0C10
	dc.w	$0E4D,$1090
	dc.w	$710A,$0804,$00E2
	dc.w	$0E42,$21D3
	dc.w	$59C4
	dc.w	$4C2A,$5434,$0023
	dc.w	$8A82
	dc.w	$4C03,$6000
	dc.w	$FE39,$4004,$0000,$40E6
	dc.w	$4CC4,$38AA
	dc.w	$710C,$11C0,$4126
	dc.w	$154B,$FFD0
	dc.w	$55CB,$0004,$5282
	dc.w	$7102,$5BCD,$0004,$5285
	dc.w	$4E7A,$D81D
	dc.w	$0E21,$081E
	dc.w	$0EA2,$0850
	dc.w	$4C02,$3000
	dc.w	$1189,$7EFA
	dc.w	$323D,$6EE0
	dc.w	$4C33,$4465,$01E2,$3E14,$0006
	bsr.l	dump
	dc.w	$0E42,$6B90
	dc.w	$7104,$4CC0,$0A39
	dc.w	$55C1
	dc.w	$7103,$E10D
	dc.w	$DC82
	dc.w	$7104,$E206
	dc.w	$4C05,$1000
	dc.w	$E99B
	dc.w	$11C8,$411A
	dc.w	$710C,$4202
	dc.w	$7107,$2C00
	dc.w	$0EBA,$D010,$0032
	dc.w	$4BC9
	dc.w	$710C,$3A02
	dc.w	$57C0
	dc.w	$4E7A,$D81D
	dc.w	$323D,$9528
	dc.w	$710B,$E30A
	dc.w	$4B7A,$0004
	dc.w	$333D,$A6B1
	dc.w	$4C03,$0000
	dc.w	$F630,$1CB9
	dc.w	$710E,$BD81
	dc.w	$0EA2,$4050
	dc.w	$FE86,$A310
	bsr.l	dump
	dc.w	$7108,$1784,$7CC5
	dc.w	$2C2B,$002C
	dc.w	$4E7A,$D81C
	dc.w	$0E79,$40D0,$0000,$411A
	move.l	#t4,resume
	dc.w	$7100,$7101
t4:
	dc.w	$1072,$7E28
	dc.w	$6602,$5282
	dc.w	$4C05,$47E5
	dc.w	$7100,$4482
	dc.w	$FE6A,$0801,$002A
	dc.w	$710A,$EDA1
	dc.w	$EE9B
	dc.w	$0E50,$081E
	dc.w	$FE28,$0601,$FFEE
	dc.w	$0E10,$4C74
	dc.w	$710C,$ECB9
	dc.w	$53C3
	dc.w	$4FEF,$0004
	dc.w	$3F3D,$83E5
	dc.w	$FECD,$2F10
	dc.w	$7102,$ECC2,$018E
	dc.w	$13CC,$0000,$4100
	move.l	#t5,resume
	dc.w	$4E7B,$881C
t5:
	dc.w	$4979,$0000,$40F6
	dc.w	$E499
	dc.w	$2484
	dc.w	$4C21,$2C6C
	bsr.l	dump
	dc.w	$710B,$4840
	dc.w	$500D
	dc.w	$0E38,$0496,$40D7
	dc.w	$1878,$40E2
	dc.w	$FE12,$F004
	dc.w	$C186
	dc.w	$0E69,$1480,$0006
	dc.w	$13CC,$0000,$40D0
	move.l	#t6,resume
	dc.w	$4E7B,$981D
t6:
	dc.w	$B281
	dc.w	$6F02,$5281
	dc.w	$0E79,$68D0,$0000,$4104
	dc.w	$7101,$E8C5,$06DB
	dc.w	$0E50,$0406
	dc.w	$4C08,$1CB4
	dc.w	$5BC3
	dc.w	$FECF,$5C18
	dc.w	$7102,$4CC0,$5AE9
	dc.w	$2039,$0000,$40FA
	dc.w	$0EB9,$64F2,$0000,$40DE
	dc.w	$7103,$1600
	dc.w	$4C06,$4000
	dc.w	$7102,$0C83,$C815,$02B9
	dc.w	$11CE,$40E8
	dc.w	$2039,$0000,$40F0
	bsr.l	dump
	dc.w	$0E3A,$40D1,$FFFC
	dc.w	$F631,$4432
	dc.w	$7103,$5DCA,$0004,$5286
	dc.w	$263A,$FFE6
	dc.w	$1472,$01E2,$3E20,$0010
	dc.w	$0E71,$0053,$7AD2
	dc.w	$0E31,$081E,$7E35
	dc.w	$7101,$2C05
	dc.w	$0E31,$081E,$7AD2
	dc.w	$7109,$BB85
	dc.w	$11CC,$40D6
	dc.w	$4C00,$3000
	dc.w	$EF9C
	dc.w	$7102,$1206
	dc.w	$530B
	dc.w	$0E39,$081E,$0000,$40C0
	dc.w	$FE91,$8004
	dc.w	$0EBB,$D010,$7ECA
	dc.w	$0E58,$081E
	dc.w	$7105,$BD04
	dc.w	$0E20,$081E
	dc.w	$7106,$E660
	dc.w	$1A7B,$7C2C
	dc.w	$FE39,$0901,$0000,$4124
	dc.w	$53C8,$0004,$5280
	bsr.l	dump
	dc.w	$0EA2,$E402
	dc.w	$ED9B
	dc.w	$1A44
	dc.w	$7101,$140B
	dc.w	$710B,$0085,$A183,$ADE8
	dc.w	$4CCC,$0131
	dc.w	$0E99,$4411
	dc.w	$0E62,$1391
	dc.w	$7101,$0A43,$BE25
	dc.w	$0E19,$081E
	dc.w	$0E79,$0CCD,$0000,$40D2
	dc.w	$4C06,$4EFC
	dc.w	$7103,$EAC2,$0795
	dc.w	$0E39,$5891,$0000,$410E
	dc.w	$0E78,$D013,$40E0
	dc.w	$2401
	dc.w	$FEAB,$7004,$FFF2
	dc.w	$2029,$0020
	dc.w	$710A,$EEC5,$0289
	dc.w	$0EB9,$6CC4,$0000,$40C2
	dc.w	$7104,$14C2
	dc.w	$7103,$1A12
	dc.w	$7107,$4202
	dc.w	$0E79,$0890,$0000,$40EF
	dc.w	$7104,$3686
	bsr.l	dump
	dc.w	$0E49,$E013
	dc.w	$57C4
	dc.w	$FEA3,$0004
	dc.w	$12CF
	dc.w	$4DCD
	dc.w	$0E71,$3421,$7EEA
	dc.w	$7104,$0C44,$A163
	dc.w	$1E79,$0000,$4132
	dc.w	$2140,$FFF1
	dc.w	$F632,$AE24
	dc.w	$710C,$2C44
	dc.w	$FF02,$3E18
	move.l	#t7,resume
	dc.w	$7100,$7101
t7:
	dc.w	$7104,$1484
	dc.w	$4C38,$1061,$40D2
	dc.w	$F632,$2A38
	dc.w	$C183
	dc.w	$9481
	dc.w	$4C38,$0CBC,$40E2
	dc.w	$710E,$4086
	dc.w	$7106,$4442
	dc.w	$7109,$3A02
	dc.w	$710A,$4DC5
	dc.w	$0E86,$EB10
	dc.w	$7104,$4CC0,$5F7F
	bsr.l	dump
	dc.w	$4CC6,$406C
	dc.w	$4E7A,$E81D
	dc.w	$FE78,$0601,$4130
	dc.w	$7107,$08C0,$00FB
	dc.w	$7104,$0645,$3F26
	dc.w	$4BCA
	dc.w	$FEAA,$3004,$000E
	dc.w	$C285
	dc.w	$0EB9,$4CF6,$0000,$40D5
	dc.w	$0E83,$1AD0
	dc.w	$FE70,$0101,$7EFA
	dc.w	$F633,$1A8A
	dc.w	$4BCE
	dc.w	$0E69,$4461,$0034
	dc.w	$0EB9,$2890,$0000,$413C
	dc.w	$FE98,$3004
	dc.w	$353D,$FD10
	dc.w	$EF9D
	dc.w	$7101,$55CE,$0004,$5283
	dc.w	$7104,$0D02
	dc.w	$0EB8,$1CB2,$4123
	dc.w	$4DCB
	dc.w	$8C82
	move.l	#t8,resume
	dc.w	$4C01,$2022
t8:
	dc.w	$710D,$0884,$00DF
	dc.w	$4E7A,$181C
	bsr.l	dump
	ori.w	#$8000,sr
	dc.w	$4E7A,$181D
	dc.w	$4CC9,$3A27
	dc.w	$7102,$0681,$FA39,$118B
	dc.w	$710D,$4402
	dc.w	$4FEF,$0004
	dc.w	$3F3D,$698A
	move.l	#t9,resume
	dc.w	$0E10,$A403
t9:
	dc.w	$7101,$100E
	dc.w	$6C02,$5284
	dc.w	$710E,$ED5A
	dc.w	$7105,$E3B8
	dc.w	$7100,$2A46
	dc.w	$0EB8,$E425,$40DE
	dc.w	$0E7A,$00D0,$FFD6
	dc.w	$2780,$7EFC
	dc.w	$FE5A,$0C01
	dc.w	$7100,$0404,$F9A2
	dc.w	$710E,$3605
	dc.w	$4DCC
	move.l	#t10,resume
	dc.w	$4E7B,$481C
t10:
	dc.w	$F631,$A457
	dc.w	$5CC6
	dc.w	$FE5B,$0301
	dc.w	$4E7A,$181C
	dc.w	$710F,$BB04
	move.l	#t11,resume
	dc.w	$0EB0,$0010,$01E2,$3E00,$0000
t11:
	dc.w	$7108,$1C43
	dc.w	$710B,$0804,$0056
	bsr.l	dump
	dc.w	$D086
	dc.w	$F631,$52E4
	dc.w	$7105,$EB94
	dc.w	$BC81
	dc.w	$7103,$EF12
	dc.w	$FE21,$2004
	dc.w	$0EB1,$6050,$7EDA
	dc.w	$710E,$0C06,$C2D7
	dc.w	$FE5B,$0D01
	dc.w	$F631,$FABD
	dc.w	$7107,$E535
	dc.w	$0E6A,$30D0,$002C
	dc.w	$FE49,$6418
	dc.w	$5BC8,$0004,$5285
	dc.w	$16C9
	dc.w	$FE70,$0901,$7ECE
	dc.w	$7100,$3618
	dc.w	$710E,$BD82
	dc.w	$0E38,$1C62,$40C1
	dc.w	$7105,$0202,$25E5
	dc.w	$0E18,$081E
	dc.w	$7109,$ECC5,$0144
	dc.w	$C981
	dc.w	$31FD,$382B,$4030
	move.l	#t12,resume
	dc.w	$0E88,$1110
t12:
	dc.w	$4779,$0000,$4119
	bsr.l	dump
	dc.w	$7100,$1A38,$410D
	dc.w	$2C11
	dc.w	$4E7A,$D81C
	dc.w	$7105,$08C0,$0085
	dc.w	$0E79,$2893,$0000,$40D6
	dc.w	$263B,$7A10
	dc.w	$0E23,$34C6
	dc.w	$7102,$1A0B
	dc.w	$4C28,$4CE4,$003A
	dc.w	$710F,$E8C6,$064E
	dc.w	$710B,$E664
	dc.w	$0E93,$3425
	dc.w	$F632,$12FB
	dc.w	$E49E
	dc.w	$6D02,$5285
	dc.w	$4C00,$3565
	dc.w	$710E,$4CC5,$3349
	dc.w	$4C10,$047C
	dc.w	$E19D
	dc.w	$1653
	dc.w	$1262
	dc.w	$0EB9,$1810,$0000,$4104
	dc.w	$6F02,$5280
	dc.w	$710D,$4684
	dc.w	$CB85
	bsr.l	dump
	dc.w	$4E7A,$281D
	dc.w	$4E7A,$281C
	dc.w	$4C01,$3000
	dc.w	$160F
	dc.w	$7100,$160C
	dc.w	$4C38,$5CE4,$4116
	dc.w	$4E7A,$D81D
	dc.w	$1478,$40D0
	dc.w	$7104,$0A41,$52B5
	dc.w	$13CA,$0000,$4118
	dc.w	$7102,$E3A1
	dc.w	$6702,$5282
	dc.w	$23C0,$0000,$40D6
	dc.w	$7106,$E3A5
	dc.w	$0E45,$3053
	dc.w	$0E38,$081E,$4111
	dc.w	$0E78,$081E,$40D8
	dc.w	$E59E
	dc.w	$710B,$4CC5,$6965
	dc.w	$8485
	dc.w	$E599
	dc.w	$2185,$7E02
	dc.w	$FE4A,$2210
	dc.w	$1258
	bsr.l	dump
	eori.w	#$C000,sr
	dc.w	$1058
	dc.w	$0EA9,$D810,$FFEA
	dc.w	$0E93,$2C0D
	dc.w	$4E7A,$E81D
	dc.w	$0E78,$2053,$412E
	dc.w	$710A,$08C6,$0072
	dc.w	$7107,$E57D
	dc.w	$417A,$FFF4
	dc.w	$0E7B,$E433,$78F8
	dc.w	$7103,$7C6E
	dc.w	$0E62,$081E
	dc.w	$4C38,$40FC,$40F2
	dc.w	$7103,$E5A4
	dc.w	$FE9B,$1004
	dc.w	$2380,$7E0A
	dc.w	$54C0
	dc.w	$710F,$76FC
	dc.w	$C484
	dc.w	$710A,$0701
	dc.w	$710A,$7694
	dc.w	$0EA3,$58D0
	dc.w	$7108,$0806,$00B0
	dc.w	$57C4
	dc.w	$7100,$1045
	dc.w	$8280
	bsr.l	dump
	move.l	#t13,resume
	dc.w	$4E7B,$681D
t13:
	dc.w	$7106,$0A84,$2D88,$AC53
	dc.w	$223B,$7E2A
	dc.w	$1070,$7E00
	dc.w	$127A,$FFF4
	dc.w	$B684
	dc.w	$5A08
	dc.w	$12CA
	dc.w	$B085
	dc.w	$FF09,$B313
	dc.w	$7104,$4283
	dc.w	$4D79,$0000,$4104
	dc.w	$FE8C,$1E08
	dc.w	$7109,$7A10
	dc.w	$4D78,$4120
	dc.w	$710F,$EB9E
	dc.w	$11CC,$40CE
	dc.w	$7101,$160E
	dc.w	$4C39,$64B0,$0000,$413C
	dc.w	$FF47,$A513
	dc.w	$710C,$1604
	dc.w	$7105,$0900
	dc.w	$2284
	move.l	#t14,resume
	dc.w	$4E7B,$081D
t14:
	dc.w	$7100,$1785,$7A04
	bsr.l	dump
	dc.w	$7107,$4CC6,$158A
	dc.w	$710D,$0A00,$4B6F
	dc.w	$4BC9
	dc.w	$F633,$DCF9
	dc.w	$2A20
	dc.w	$4C38,$40FC,$40CC
	dc.w	$4CC9,$46A8
	dc.w	$2202
	dc.w	$56C6
	dc.w	$4C28,$00E5,$000C
	dc.w	$7103,$4CC6,$1F87
	dc.w	$4E7A,$E81D
	dc.w	$1043
	dc.w	$4CCB,$12F8
	dc.w	$7103,$0A03,$D196
	dc.w	$4CC1,$1AD5
	dc.w	$4C06,$423D
	dc.w	$710C,$1C44
	dc.w	$710E,$B142
	move.l	#t15,resume
	dc.w	$7110,$2001
t15:
	dc.w	$4C22,$2031
	dc.w	$7102,$52CA,$0004,$5280
	move.l	#t16,resume
	dc.w	$7105,$5281
t16:
	dc.w	$FE93,$A004
	dc.w	$4D50
	dc.w	$0E79,$4053,$0000,$40F0
	dc.w	$23C0,$0000,$4104
	bsr.l	dump
	move.l	#t17,resume
	dc.w	$7105,$5281
t17:
	dc.w	$8C80
	dc.w	$2742,$0032
	dc.w	$4CC3,$21B3
	dc.w	$7100,$0C03,$C8BB
	dc.w	$0E5A,$1053
	dc.w	$C583
	dc.w	$0E70,$1C16,$7A2E
	dc.w	$ED9A
	dc.w	$0EB8,$DC32,$4114
	dc.w	$0E1A,$081E
	dc.w	$1070,$7A32
	dc.w	$0E79,$6890,$0000,$40E0
	dc.w	$4FEF,$0004
	dc.w	$3F3D,$1FBF
	dc.w	$7102,$EC01
	dc.w	$4C20,$04AD
	dc.w	$710B,$2404
	dc.w	$FFC3,$4313
	dc.w	$0E68,$D391,$FFFE
	dc.w	$0E85,$68D0
	dc.w	$4F7B,$7E24
	dc.w	$1672,$7C3E
	dc.w	$9A85
	dc.w	$0EB9,$D810,$0000,$40D0
	dc.w	$7103,$59C9,$0005,$5286
	dc.w	$7103,$E725
	bsr.l	dump
	andi.w	#$3FFF,sr
	dc.w	$6F02,$5284
	dc.w	$4C03,$4000
	dc.w	$373D,$742D
	dc.w	$0E53,$2850
	dc.w	$7107,$0A45,$C851
	dc.w	$7109,$4DC5
	move.l	#t18,resume
	dc.w	$4E7B,$A81C
t18:
	dc.w	$FE52,$0F01
	dc.w	$333D,$8C35
	dc.w	$1A70,$01E2,$3E28,$0014
	dc.w	$7108,$3C02
	dc.w	$53C6
	dc.w	$52C0
	dc.w	$7108,$0803,$0041
	dc.w	$F630,$D416
	dc.w	$4E7A,$681C
	dc.w	$7108,$2A43
	dc.w	$0E46,$6310
	dc.w	$0E99,$6C50
	dc.w	$710F,$E77C
	dc.w	$51C1
	dc.w	$6502,$5281
	dc.w	$0EB3,$EC15,$78E6
	dc.w	$0E10,$081E
	dc.w	$7108,$03C6
	bsr.l	dump
	dc.w	$7107,$E34A
	move.l	#t19,resume
	dc.w	$7104,$4E71
t19:
	dc.w	$710D,$E8C0,$0512
	dc.w	$7100,$100A
	dc.w	$4373,$01E2,$3E10,$0012
	dc.w	$23C1,$0000,$4134
	move.l	#t20,resume
	dc.w	$7100,$7101
t20:
	dc.w	$2105
	dc.w	$118A,$7AD8
	dc.w	$0E13,$081E
	dc.w	$E49B
	dc.w	$4E7A,$E81C
	dc.w	$0E38,$081E,$413D
	dc.w	$1270,$01E2,$3E34,$001C
	dc.w	$4C0D,$4035
	dc.w	$7105,$0446,$BFB3
	dc.w	$7104,$31C1,$4134
	dc.w	$9480
	dc.w	$710D,$BB03
	dc.w	$4E7A,$E81D
	dc.w	$EA9D
	dc.w	$0E93,$E810
	dc.w	$4E7A,$E81C
	dc.w	$12CB
	dc.w	$FE38,$0501,$4134
	dc.w	$7109,$EEC3,$0098
	dc.w	$4C05,$6000
	bsr.l	dump
	andi.w	#$DFFF,sr
	dc.w	$31FD,$0DA5,$4042
	dc.w	$7102,$242A,$FFE8
	dc.w	$4CCE,$0204
	dc.w	$0E39,$081E,$0000,$4127
	dc.w	$4C20,$0C71
	dc.w	$710A,$BB42
	dc.w	$0E62,$2CD6
	dc.w	$F633,$4A39
	dc.w	$7106,$7CD7
	dc.w	$1843
	dc.w	$4FEF,$0004
	dc.w	$3F3D,$A4DE
	dc.w	$710C,$3006
	dc.w	$710D,$EDA0
	dc.w	$1068,$0026
	dc.w	$C586
	dc.w	$2A02
	dc.w	$7109,$4044
	dc.w	$710F,$B504
	dc.w	$7103,$EAC2,$0214
	dc.w	$710D,$0082,$E8B1,$8D3E
	dc.w	$4C39,$20FD,$0000,$4118
	dc.w	$7102,$07C3
	dc.w	$4C05,$24ED
	dc.w	$7100,$180D
	dc.w	$4E7A,$E81D
	bsr.l	dump
	dc.w	$0E63,$081E
	dc.w	$C683
	dc.w	$4C01,$6000
	dc.w	$7104,$1002
	dc.w	$7103,$53CB,$0005,$5280
	dc.w	$7105,$ED24
	dc.w	$7105,$0201,$FAB7
	dc.w	$F633,$0040
	dc.w	$4D52
	dc.w	$C982
	dc.w	$6702,$5283
	dc.w	$6802,$5283
	dc.w	$7103,$1C0A
	dc.w	$2623
	dc.w	$2412
	dc.w	$710B,$729C
	dc.w	$4573,$7825
	dc.w	$B481
	dc.w	$710D,$0583
	move.l	#t21,resume
	dc.w	$7105,$5281
t21:
	dc.w	$7101,$1A08
	dc.w	$7103,$0881,$00B7
	dc.w	$57CC,$0004,$5281
	dc.w	$4C38,$1430,$40E6
	bsr.l	dump
	move.l	#t22,resume
	dc.w	$4C01,$2022
t22:
	dc.w	$4CC2,$015A
	dc.w	$7109,$4CC5,$0FFA
	dc.w	$2101
	dc.w	$4C09,$3CAC
	dc.w	$E79C
	dc.w	$7107,$0603,$253A
	dc.w	$7106,$E42C
	dc.w	$4C0D,$3C3D
	dc.w	$7105,$1403
	dc.w	$4C2A,$4465,$FFE6
	dc.w	$7103,$3239,$0000,$4118
	dc.w	$7101,$4CC1,$6C1E
	dc.w	$4153
	dc.w	$53C0
	dc.w	$0EB8,$D010,$411A
	dc.w	$0E69,$4010,$FFEE
	dc.w	$0E79,$6893,$0000,$4120
	dc.w	$4CC1,$2ED1
	dc.w	$0E78,$EC15,$412C
	dc.w	$0EB2,$D406,$7EEE
	dc.w	$2545,$0028
	dc.w	$1E5A
	dc.w	$2C2A,$002A
	dc.w	$C984
	dc.w	$0E41,$3B13
	bsr.l	dump
	dc.w	$7100,$1340,$003E
	dc.w	$4168,$001D
	dc.w	$4E7A,$681D
	dc.w	$710B,$ECC6,$050D
	dc.w	$363D,$35EC
	dc.w	$FE10,$E004
	dc.w	$4C04,$6074
	dc.w	$4CC7,$18B9
	dc.w	$4C38,$60A4,$40C4
	dc.w	$FE4F,$E50A
	dc.w	$7101,$0182
	dc.w	$FE1B,$0001
	dc.w	$0EAB,$6850,$FFCA
	dc.w	$7104,$E512
	dc.w	$4CC6,$3E51
	dc.w	$FE98,$2004
	dc.w	$FEB9,$B004,$0000,$40F2
	dc.w	$E09E
	dc.w	$4E7A,$381C
	dc.w	$0E7B,$044E,$7C38
	dc.w	$0E72,$081E,$7EEC
	dc.w	$14CB
	dc.w	$710E,$0403,$76F7
	dc.w	$710A,$E96C
	dc.w	$4BCF
	bsr.l	dump
	dc.w	$FE21,$0601
	move.l	#t23,resume
	dc.w	$1249
t23:
	dc.w	$0EAB,$D810,$0036
	dc.w	$710C,$EEC6,$014A
	move.l	#t24,resume
	dc.w	$4C01,$2022
t24:
	dc.w	$710D,$0283,$1F66,$AE2F
	dc.w	$F633,$D4A4
	dc.w	$7100,$1C39,$0000,$40E5
	dc.w	$7109,$EAC6,$0303
	dc.w	$EC9A
	dc.w	$7107,$7214
	dc.w	$F631,$447B
	dc.w	$0E1A,$081E
	dc.w	$6D02,$5280
	dc.w	$7103,$E6B1
	dc.w	$4DCF
	dc.w	$7102,$B341
	dc.w	$DA85
	move.l	#t25,resume
	dc.w	$4349
t25:
	dc.w	$4C2B,$6470,$FFDA
	dc.w	$710E,$4DC6
	dc.w	$7108,$3702
	dc.w	$7100,$1442
	dc.w	$FE71,$0D01,$7EE8
	dc.w	$0EBC,$E010,$0FE3,$F563
	dc.w	$2812
	dc.w	$0E79,$4C13,$0000,$40FE
	dc.w	$C580
	bsr.l	dump
	dc.w	$2C01
	dc.w	$4C0C,$10EC
	dc.w	$FE10,$0B01
	dc.w	$7104,$0603,$39A3
	dc.w	$0EB8,$6CCE,$40FC
	dc.w	$0EAA,$0CB1,$FFCF
	dc.w	$2305
	dc.w	$FE38,$0004,$40E0
	dc.w	$7108,$1300
	dc.w	$0E18,$2443
	dc.w	$4CCB,$0897
	dc.w	$4E7A,$E81C
	dc.w	$0E99,$6010
	dc.w	$223A,$0022
	dc.w	$6C02,$5284
	dc.w	$FE33,$0F01,$7810
	dc.w	$4C04,$6000
	move.l	#t26,resume
	dc.w	$4E7B,$581C
t26:
	dc.w	$4C3C,$1C25,$B8DA,$F45D
	dc.w	$0E39,$2411,$0000,$40F9
	dc.w	$0EB0,$4424,$7E12
	dc.w	$C587
	dc.w	$4C0C,$1C74
	dc.w	$242B,$0026
	dc.w	$7109,$E818
	bsr.l	dump
	dc.w	$0E61,$E424
	dc.w	$373D,$5F0D
	dc.w	$FEA3,$C004
	dc.w	$5FCE,$0004,$5280
	dc.w	$8881
	dc.w	$4C1A,$4031
	dc.w	$F632,$C4C7
	dc.w	$0E79,$08D3,$0000,$4122
	dc.w	$0E43,$0BD0
	dc.w	$4FEF,$0004
	dc.w	$3F3D,$2582
	dc.w	$0E79,$18D0,$0000,$40C4
	dc.w	$FE8B,$A80A
	dc.w	$0E7A,$E010,$FFCA
	dc.w	$4DC8
	dc.w	$31FD,$871F,$4072
	dc.w	$0EB8,$E010,$40E2
	dc.w	$7106,$3403
	dc.w	$FF0A,$9613
	move.l	#t27,resume
	dc.w	$4E7B,$981D
t27:
	dc.w	$0E9A,$1CC0
	dc.w	$4C01,$5000
	dc.w	$E69C
	dc.w	$FE21,$A004
	dc.w	$4C11,$6474
	dc.w	$FE38,$0501,$411A
	bsr.l	dump
	dc.w	$0E52,$081E
	move.l	#t28,resume
	dc.w	$7105,$D081
t28:
	dc.w	$9283
	dc.w	$7107,$4603
	dc.w	$2680
	dc.w	$7101,$2004
	dc.w	$23C2,$0000,$4120
	dc.w	$8282
	dc.w	$FE01,$CA10
	dc.w	$1309
	dc.w	$4CC0,$3593
	dc.w	$710D,$7253
	dc.w	$4E7A,$D81C
	dc.w	$5AC8,$0004,$5281
	dc.w	$4E7A,$581D
	dc.w	$4E7A,$481C
	dc.w	$0E29,$1CF0,$0032
	dc.w	$FE53,$0001
	dc.w	$6A02,$5281
	dc.w	$31FD,$1C41,$400E
	dc.w	$0E51,$38D3
	dc.w	$FF01,$FA10
	dc.w	$ED98
	dc.w	$4CC9,$0EF2
	dc.w	$7103,$0C83,$FBFF,$B71A
	dc.w	$0EB2,$DC33,$7EE8
	bsr.l	dump
	dc.w	$7101,$1239,$0000,$40E8
	dc.w	$7109,$0A42,$140E
	dc.w	$7106,$0684,$38B7,$A70A
	dc.w	$2482
	dc.w	$0E3A,$24B4,$0022
	dc.w	$2504
	dc.w	$0E38,$081E,$40DA
	dc.w	$1678,$4100
	dc.w	$E298
	dc.w	$7104,$E184
	dc.w	$1678,$40C8
	dc.w	$0E85,$3AD0
	dc.w	$54C0
	dc.w	$710F,$72D2
	dc.w	$FE02,$0C18
	dc.w	$710C,$E70E
	dc.w	$0E78,$D813,$410E
	dc.w	$23C1,$0000,$40C0
	dc.w	$1E79,$0000,$4136
	dc.w	$4C01,$3000
	dc.w	$7100,$B780
	dc.w	$710E,$EAC4,$04DD
	dc.w	$7108,$3C04
	dc.w	$710E,$4CC4,$4FFA
	dc.w	$4C01,$24E5
	bsr.l	dump
	dc.w	$7108,$26C0
	dc.w	$0E39,$081E,$0000,$412A
	move.l	#t29,resume
	dc.w	$0E88,$1110
t29:
	dc.w	$7108,$E081
	dc.w	$BC84
	dc.w	$FEB9,$B004,$0000,$4106
	dc.w	$FF82,$2118
	dc.w	$4DC8
	dc.w	$4C03,$4000
	dc.w	$710A,$4CC1,$2875
	dc.w	$C786
	dc.w	$57C3
	dc.w	$FE59,$0901
	dc.w	$0E21,$081E
	dc.w	$6602,$5283
	dc.w	$CA80
	dc.w	$EC99
	dc.w	$4E7A,$E81C
	dc.w	$7101,$203A,$FFC8
	dc.w	$7108,$0784
	dc.w	$4C02,$2000
	dc.w	$0E78,$E010,$411A
	dc.w	$7103,$0A46,$9237
	dc.w	$4C20,$24BC
	dc.w	$4C02,$5000
	dc.w	$363D,$3F5F
	bsr.l	dump
	dc.w	$D881
	dc.w	$0E79,$1C8D,$0000,$411A
	dc.w	$710F,$E294
	dc.w	$CB80
	dc.w	$2C29,$FFE0
	dc.w	$0E20,$081E
	dc.w	$7101,$1621
	dc.w	$147A,$FFDC
	dc.w	$7105,$B584
	move.l	#t30,resume
	dc.w	$F631,$1120,$0000
t30:
	dc.w	$7109,$4DC5
	move.l	#t31,resume
	dc.w	$4349
t31:
	dc.w	$4E7A,$E81D
	dc.w	$0E6A,$64CD,$FFC8
	dc.w	$1C45
	dc.w	$7109,$7459
	dc.w	$2611
	dc.w	$FE39,$1004,$0000,$4126
	dc.w	$FE59,$0C01
	dc.w	$6702,$5283
	dc.w	$8283
	dc.w	$0E72,$4013,$7AC6
	dc.w	$0E53,$3C0D
	dc.w	$5B0A
	dc.w	$7108,$0083,$0F3E,$65A6
	dc.w	$0E2B,$4CF3,$0008
	dc.w	$4E7A,$481D
	bsr.l	dump
	dc.w	$0E38,$081E,$40D5
	dc.w	$0E41,$1B13
	dc.w	$4BCB
	dc.w	$174C,$0005
	dc.w	$7103,$EE83
	dc.w	$7102,$0C00,$5295
	dc.w	$7103,$BB40
	dc.w	$710A,$3805
	dc.w	$7100,$0A45,$D2C4
	dc.w	$710B,$0A06,$0176
	dc.w	$0EBC,$40D0,$5233,$E499
	dc.w	$53C6
	dc.w	$7103,$103B,$7EFC
	dc.w	$F631,$7C0B
	dc.w	$4C01,$1000
	dc.w	$7105,$4400
	dc.w	$7103,$2030,$7A2A
	dc.w	$710A,$7C91
	dc.w	$4C3C,$2CE4,$2096,$9FAE
	dc.w	$4E7A,$D81C
	dc.w	$4D70,$78DC
	dc.w	$710E,$E438
	dc.w	$710C,$1340,$003C
	dc.w	$7100,$57C5
	dc.w	$7101,$BD40
	bsr.l	dump
	dc.w	$7105,$767A
	dc.w	$710A,$57C5
	dc.w	$7108,$E279
	dc.w	$0E44,$5250
	dc.w	$FF8D,$E313
	dc.w	$7100,$1C08
	dc.w	$7101,$0281,$BE25,$6E04
	dc.w	$CA86
	dc.w	$4E7A,$E81D
	dc.w	$4E7A,$081D
	dc.w	$54C2
	dc.w	$7102,$3C3B,$7CE2
	dc.w	$C780
	dc.w	$8286
	dc.w	$0E7C,$E010,$C522
	dc.w	$9485
	dc.w	$FF8C,$BD08
	dc.w	$4E7A,$581C
	dc.w	$7103,$2803
	dc.w	$7100,$78AC
	dc.w	$FE38,$A004,$40EC
	dc.w	$7104,$1045
	dc.w	$7108,$3600
	dc.w	$4C0B,$0434
	dc.w	$9A80
	bsr.l	dump
	dc.w	$0E4B,$5090
	dc.w	$7101,$5DC8,$0005,$5283
	dc.w	$FEC1,$B918
	dc.w	$7107,$4246
	dc.w	$0E1B,$081E
	dc.w	$4C00,$4000
	dc.w	$FE22,$A004
	dc.w	$2100
	dc.w	$0EA2,$048E
	dc.w	$0E33,$5C63,$7AF9
	dc.w	$2343,$FFD8
	move.l	#t32,resume
	dc.w	$4E7B,$981D
t32:
	dc.w	$FE23,$1004
	dc.w	$56C6
	dc.w	$4CC3,$033D
	dc.w	$FEA1,$1004
	dc.w	$4DC9
	dc.w	$0EB8,$EC22,$40E0
	dc.w	$590B
	dc.w	$710C,$0401,$685B
	dc.w	$5A0C
	dc.w	$4CC5,$6EC2
	dc.w	$0E28,$2CB1,$0037
	dc.w	$0EB0,$58D0,$78FA
	bsr.l	dump
	dc.w	$2231,$7824
	dc.w	$C883
	dc.w	$4E7A,$D81C
	move.l	#t33,resume
	dc.w	$4E7B,$381D
t33:
	dc.w	$0E6B,$4C94,$FFFC
	dc.w	$710C,$B105
	dc.w	$2011
	dc.w	$7100,$1811
	dc.w	$7100,$103A,$FFD2
	dc.w	$4FEF,$0004
	dc.w	$3F3D,$5CC9
	dc.w	$7108,$32C4
	dc.w	$C685
	dc.w	$F630,$0A53
	dc.w	$4C01,$0621
	dc.w	$100A
	dc.w	$6202,$5282
	dc.w	$0EA2,$D412
	dc.w	$7107,$7207
	dc.w	$710C,$72D5
	dc.w	$31FD,$49AA,$405C
	dc.w	$E69B
	dc.w	$4CC2,$4832
	dc.w	$7107,$E971
	dc.w	$7100,$0441,$C986
	dc.w	$4FEF,$0004
	dc.w	$3F3D,$DAE1
	bsr.l	dump
	dc.w	$0E51,$30D3
	dc.w	$550F
	dc.w	$EB9A
	dc.w	$0EA2,$D810
	dc.w	$0E43,$4990
	dc.w	$1C7B,$78DC
	move.l	#t34,resume
	dc.w	$0EB0,$0010,$01E2,$3E00,$0000
t34:
	dc.w	$FE02,$EF13
	dc.w	$7104,$4005
	dc.w	$4C30,$6CBD,$01E2,$3E1C,$000A
	dc.w	$7109,$E374
	dc.w	$710D,$0206,$934A
	dc.w	$2C1A
	dc.w	$9080
	dc.w	$0E7C,$3050,$43A8
	dc.w	$7100,$2A44
	dc.w	$4C21,$6CED
	dc.w	$7109,$763B
	dc.w	$7102,$5BC0
	dc.w	$150B
	dc.w	$7105,$0085,$ED3E,$CB01
	dc.w	$0E68,$081E,$FFD2
	dc.w	$0E93,$1C86
	dc.w	$4E7A,$D81C
	dc.w	$2A22
	dc.w	$0E59,$00D0
	bsr.l	dump
	dc.w	$4CC0,$661C
	dc.w	$EA9D
	dc.w	$7101,$B986
	dc.w	$0EBA,$5050,$FFC2
	dc.w	$0E93,$2C62
	dc.w	$4C12,$0C74
	dc.w	$23C4,$0000,$40FE
	dc.w	$0EA3,$E424
	dc.w	$FF0B,$6D10
	dc.w	$4C05,$3574
	dc.w	$0E59,$081E
	dc.w	$7107,$0806,$00DB
	dc.w	$0EA3,$2850
	dc.w	$4E7A,$681D
	dc.w	$4C13,$1474
	dc.w	$0E1A,$44F5
	dc.w	$4CC1,$569F
	dc.w	$FE22,$0004
	dc.w	$4C00,$1000
	dc.w	$0EBB,$14E5,$7EE2
	dc.w	$7100,$2606
	dc.w	$FEB8,$D004,$413C
	dc.w	$7108,$2A02
	dc.w	$7107,$0806,$006C
	dc.w	$0E93,$38D0
	bsr.l	dump
	dc.w	$710B,$B381
	dc.w	$7104,$E8C5,$0506
	dc.w	$F630,$AA58
	dc.w	$4B78,$40C9
	dc.w	$FEB8,$1004,$40D8
	dc.w	$F632,$66B1
	dc.w	$FE33,$0A01,$7C38
	dc.w	$0E62,$3494
	move.l	#t35,resume
	dc.w	$4E7B,$681C
t35:
	dc.w	$0E60,$D431
	dc.w	$6302,$5280
	dc.w	$FF07,$0C13
	dc.w	$7100,$49C5
	dc.w	$7109,$0200,$3DE1
	dc.w	$7108,$16C1
	move.l	#t36,resume
	dc.w	$7101,$FE00,$0108
t36:
	dc.w	$4C23,$0CF5
	dc.w	$4C38,$0C75,$4114
	dc.w	$7104,$4CC4,$4989
	dc.w	$570C
	dc.w	$4B79,$0000,$4121
	dc.w	$6402,$5280
	dc.w	$4E7A,$E81C
	dc.w	$4C19,$2C61
	move.l	#t37,resume
	dc.w	$4E7B,$981D
t37:
	dc.w	$4C12,$2CE0
	bsr.l	dump
	dc.w	$7103,$2239,$0000,$4118
	dc.w	$4C3C,$34F4,$2081,$E9C4
	dc.w	$1461
	dc.w	$0E5B,$2853
	dc.w	$710C,$B144
	dc.w	$7105,$72EC
	dc.w	$4CC0,$33F6
	dc.w	$7106,$E306
	dc.w	$243B,$7CE2
	dc.w	$710B,$0A06,$96AD
	dc.w	$F631,$3E37
	dc.w	$2382,$7AF2
	dc.w	$7105,$E895
	dc.w	$21C5,$4122
	dc.w	$7101,$55C9,$0005,$5284
	dc.w	$4FEF,$0004
	dc.w	$3F3D,$E45B
	dc.w	$4C39,$34E5,$0000,$40EA
	dc.w	$710C,$33C0,$0000,$4104
	dc.w	$7107,$0442,$C77F
	dc.w	$710C,$48C5
	dc.w	$710C,$7404
	dc.w	$0E33,$1C65,$78E2
	dc.w	$26C2
	dc.w	$710C,$23C0,$0000,$40F0
	dc.w	$710B,$49C5
	bsr.l	dump
	dc.w	$7108,$3083
	dc.w	$0E28,$081E,$003C
	dc.w	$0E9B,$5890
	dc.w	$7108,$0A81,$641D,$12DD
	dc.w	$127B,$7A32
	dc.w	$2C29,$0033
	dc.w	$147B,$7CC8
	move.l	#t38,resume
	dc.w	$0E88,$1110
t38:
	dc.w	$4C33,$3CED,$01E2,$3E24,$0006
	dc.w	$FE79,$0101,$0000,$4122
	dc.w	$7104,$724C
	dc.w	$223C,$18D4,$5A01
	dc.w	$7104,$74EA
	dc.w	$0E78,$0010,$4104
	dc.w	$7105,$4CC6,$20B9
	dc.w	$FECC,$EC13
	dc.w	$7104,$4CC6,$2021
	dc.w	$0E32,$081E,$7AFF
	dc.w	$2838,$4130
	dc.w	$0E62,$148E
	dc.w	$710A,$0885,$009E
	move.l	#t39,resume
	dc.w	$7105,$D081
t39:
	dc.w	$4C39,$3021,$0000,$40E4
	dc.w	$7106,$EEC3,$0016
	dc.w	$C883
	dc.w	$6602,$5282
	dc.w	$0E6A,$30D3,$0026
	bsr.l	dump
	bra.l	pass
