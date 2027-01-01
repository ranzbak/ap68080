; Written by tools/v128.py: do not edit
; The 128-bit AMMX for vasm, which does not know it.  Operands in Apollo's order; every one is a number:
;   v0-v31 or 0 to 31   a register (of SPLAT, STOREMASK, DATASTM, DATALDM, TEX, the counts: D0-D31; of ADDRSTM, ADDRLDM: A0-A15)
;   <ea>                a register as above, or ind+n (An), inc+n (An)+, dec+n -(An), dis+n d16(An), idx+n d8(An,Xn), absw, absl, pcd d16(PC),
;                       pcx d8(PC,Xn), vimm.  What follows it in the code comes behind all operands:
;                       ahi+inc+n: the base is A8+n (ADDRSTM, ADDRLDM only, else line F)
;                       dis: d16; absw: the address; absl: the address; pcd: the label; idx, pcx: the extension word; vimm: four words
;   vadd.b -> vaddb     a point in a name is left out
;	vaddw	inc+0,v3,v4		; vadd.w (a0)+,v3,v4
;	vand	dis+1,v3,v4,16		; vand 16(a1),v3,v4
;	vloadm	inc+0,v2,4		; vloadm (a0)+,v2-v5: first register, number of registers
;	vstorem	v0,32,dec+7		; vstorem v0-v31,-(a7)
;	mergeb	v2,v3,v4		; mergeb v2,v3,v4:v5
;	tex	2,3,4,0,1		; tex (a2,a3,a4*d0),d1		rex 1,2,3,4,0: rex d1,(a2,a3,a4*d0)
;	vmove16	inc+0,v20		; the source's extension is the third operand;  vmove16c 0,ind+0,ind+1: the count in d0
v0	equ	0
v1	equ	1
v2	equ	2
v3	equ	3
v4	equ	4
v5	equ	5
v6	equ	6
v7	equ	7
v8	equ	8
v9	equ	9
v10	equ	10
v11	equ	11
v12	equ	12
v13	equ	13
v14	equ	14
v15	equ	15
v16	equ	16
v17	equ	17
v18	equ	18
v19	equ	19
v20	equ	20
v21	equ	21
v22	equ	22
v23	equ	23
v24	equ	24
v25	equ	25
v26	equ	26
v27	equ	27
v28	equ	28
v29	equ	29
v30	equ	30
v31	equ	31
ind	equ	$210
inc	equ	$218
dec	equ	$220
dis	equ	$228
idx	equ	$230
ahi	equ	$100
absw	equ	$238
absl	equ	$239
pcd	equ	$23A
pcx	equ	$23B
vimm	equ	$23C
; \1 <ea>, \2 b, \3 d, \4 the code, \5 ... what follows the <ea>
v128w	macro
	iflt	(\1)-32
	dc.w	$FE00|(((\1)&16)<<4)|(((\2)&16)<<3)|(((\3)&16)<<2)|((\1)&15),(((\2)&15)<<12)|(((\3)&15)<<8)|(\4)
	else
	dc.w	$FE00|(((\2)&16)<<3)|(((\3)&16)<<2)|((\1)&$13F),(((\2)&15)<<12)|(((\3)&15)<<8)|(\4)
	endc
	v128x	\1,\5,\6,\7,\8
	endm
v128x	macro
	ifnb	\2
	ifeq	(\1)-absl
	dc.l	\2
	else
	ifeq	(\1)-pcd
	dc.w	(\2)-*
	else
	dc.w	\2
	endc
	endc
	endc
	ifnb	\3
	dc.w	\3,\4,\5
	endc
	endm
; \1 source, \2 destination, \3 the first word without <ea>, \4 bits 15-10 of the second, \5 the source's extension
vmovew	macro
	iflt	(\1)-32
	dc.w	(\3)|((\1)&7),(\4)|(((\1)&24)<<5)|vmoved
	else
	dc.w	(\3)|((\1)&63),(\4)|vmoved
	endc
	v128x	\1,\5
	endm
vmoveb	macro
	iflt	(\1)-32
vmoved	set	(((\1)&24)<<3)|((\1)&7)
	else
vmoved	set	(\1)&63
	endc
	endm
datastm	macro
	v128w	\3,\1,(\2)-1,$40,\4
	endm
dataldm	macro
	v128w	\1,\2,(\3)-1,$42,\4
	endm
addrstm	macro
	v128w	\3,\1,(\2)-1,$80,\4
	endm
addrldm	macro
	v128w	\1,\2,(\3)-1,$82,\4
	endm
splatb	macro
	v128w	\1,4,\2,$41,\3,\4,\5,\6
	endm
splatw	macro
	v128w	\1,12,\2,$41,\3,\4,\5,\6
	endm
splatl	macro
	v128w	\1,8,\2,$41,\3,\4,\5,\6
	endm
vloadm	macro
	v128w	\1,\2,(\3)-1,$43,\4
	endm
storemask	macro
	v128w	\3,\1,\2,$44,\4
	endm
vstorem	macro
	v128w	\3,\1,(\2)-1,$45,\4
	endm
packuswb	macro
	v128w	\3,\1,\2,$46,\4
	endm
packpix	macro
	v128w	\3,\1,\2,$47,\4
	endm
vand	macro
	v128w	\1,\2,\3,$48,\4,\5,\6,\7
	endm
vor	macro
	v128w	\1,\2,\3,$49,\4,\5,\6,\7
	endm
veor	macro
	v128w	\1,\2,\3,$4A,\4,\5,\6,\7
	endm
vandn	macro
	v128w	\1,\2,\3,$4B,\4,\5,\6,\7
	endm
vnor	macro
	v128w	\1,\2,\3,$4C,\4,\5,\6,\7
	endm
bsel	macro
	v128w	\1,\2,\3,$4D,\4,\5,\6,\7
	endm
c2p	macro
	v128w	\1,0,\2,$4E,\3,\4,\5,\6
	endm
p2c	macro
	v128w	\1,0,\2,$4F,\3,\4,\5,\6
	endm
vaddb	macro
	v128w	\1,\2,\3,$50,\4,\5,\6,\7
	endm
vaddw	macro
	v128w	\1,\2,\3,$51,\4,\5,\6,\7
	endm
vsubb	macro
	v128w	\1,\2,\3,$52,\4,\5,\6,\7
	endm
vsubw	macro
	v128w	\1,\2,\3,$53,\4,\5,\6,\7
	endm
vaddusb	macro
	v128w	\1,\2,\3,$54,\4,\5,\6,\7
	endm
vaddusw	macro
	v128w	\1,\2,\3,$55,\4,\5,\6,\7
	endm
vsubusb	macro
	v128w	\1,\2,\3,$56,\4,\5,\6,\7
	endm
vsubusw	macro
	v128w	\1,\2,\3,$57,\4,\5,\6,\7
	endm
vmul88	macro
	v128w	\1,\2,\3,$58,\4,\5,\6,\7
	endm
vmula	macro
	v128w	\1,\2,\3,$59,\4,\5,\6,\7
	endm
vmulhw	macro
	v128w	\1,\2,\3,$5A,\4,\5,\6,\7
	endm
vmullw	macro
	v128w	\1,\2,\3,$5B,\4,\5,\6,\7
	endm
unpackpix	macro
	v128w	\1,0,\2,$60,\3,\4,\5,\6
	endm
unpackbusw	macro
	v128w	\1,0,\2,$61,\3,\4,\5,\6
	endm
mergeb	macro
	v128w	\1,\2,\3,$62,\4,\5,\6,\7
	endm
mergew	macro
	v128w	\1,\2,\3,$63,\4,\5,\6,\7
	endm
mergel	macro
	v128w	\1,\2,\3,$64,\4,\5,\6,\7
	endm
vavgb	macro
	v128w	\1,\2,\3,$68,\4,\5,\6,\7
	endm
vlsr1	macro
	v128w	\1,1,\2,$70,\3,\4,\5,\6
	endm
vlsl1	macro
	v128w	\1,1,\2,$71,\3,\4,\5,\6
	endm
tex	macro
	v128w	dis+\1,\4,\5,$3E,$8008|((\3)<<12)|(\2)
	endm
rex	macro
	v128w	dis+\2,\5,\1,$3F,$8008|((\4)<<12)|(\3)
	endm
vmove8	macro
	vmoveb	\2
	vmovew	\1,\2,$0EC0,$4400,\3
	endm
vmove16	macro
	vmoveb	\2
	vmovew	\1,\2,$0EC0,$5400,\3
	endm
vmove16bm	macro
	vmoveb	\2
	vmovew	\1,\2,$0EC0,$C400,\3
	endm
vmove16wm	macro
	vmoveb	\2
	vmovew	\1,\2,$0EC0,$D400,\3
	endm
vmove16c	macro
	vmoveb	\3
	vmovew	\2,\3,$04C0,$0400|(((\1)&15)<<12)|(((\1)&16)<<7),\4
	endm
vmove16cbm	macro
	vmoveb	\3
	vmovew	\2,\3,$0AC0,$0400|(((\1)&15)<<12)|(((\1)&16)<<7),\4
	endm
vmove16cwm	macro
	vmoveb	\3
	vmovew	\2,\3,$0CC0,$0400|(((\1)&15)<<12)|(((\1)&16)<<7),\4
	endm
