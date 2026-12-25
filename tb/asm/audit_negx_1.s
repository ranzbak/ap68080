        org 0
        dc.l $3400,start,h_aerr
        rept 253
        dc.l unexpected
        endr
        org $400
start:
        move.w #$2700,sr
        moveq #0,d0
        movec d0,cacr
        movec d0,tc
        clr.w ($3600).l
        lea ($4400).l,a0
        moveq #63,d1
 tables:
        move.l d0,d2
        lsl.l #8,d2
        lsl.l #4,d2
        addq.l #3,d2
        move.l d2,(a0)+
        addq.l #1,d0
        dbra d1,tables
        move.l #$4203,($4000).l
        move.l #$4403,($4200).l
        move.l #$4000,d0
        movec d0,srp
        movec d0,urp
        move.l #$8000,d0
        movec d0,tc
        move.l #1,($8000).l
        move.w #1,($F17C).l
        move.w #0,ccr
        negx.l ($8000).l
        move.l ($8000).l,($F194).l
        cmpi.l #$FFFFFFFF,($8000).l
        bne fail
        move.w #$600D,($F102).l
        stop #$2700
h_aerr:
        addq.w #1,($3600).l
        cmpi.w #2,($3600).l
        bhi unexpected
        move.l (sp),($F180).l
        move.l $14(sp),($F184).l
        move.w $c(sp),($F188).l
        move.l ($7000).l,($F18C).l
        move.l ($7FFC).l,($F190).l
        move.l #$8003,($4420).l
        pflusha
	; the store that failed is done only when the handler has done it (MC68040UM 8.4.6): WB1, its data as on the bus
	tst.b	19(sp)
	bpl.s	.nowb
	movem.l	d0-d1/a0,-(sp)
	move.l	52(sp),a0
	move.l	a0,d1
	and.w	#3,d1
	lsl.w	#3,d1
	move.l	56(sp),d0
	rol.l	d1,d0			; the first byte is on top
	move.w	30(sp),d1
	and.w	#$60,d1			; SIZE: 0 long, $20 byte, $40 word
	beq.s	.wbl
	swap	d0
	cmp.w	#$40,d1
	beq.s	.wbw
	lsr.w	#8,d0
	move.b	d0,(a0)
	bra.s	.wbe
.wbw:	move.w	d0,(a0)
	bra.s	.wbe
.wbl:	move.l	d0,(a0)
.wbe:	movem.l	(sp)+,d0-d1/a0
.nowb:
        rte
unexpected:
        move.w #99,($F100).l
        move.w #$BAD0,($F102).l
        stop #$2700
fail:
        move.w #1,($F100).l
        move.w #$BAD0,($F102).l
        stop #$2700
