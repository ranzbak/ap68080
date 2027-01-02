# SPDX-License-Identifier: GPL-2.0-or-later
# gen_mask.py <file.s>: D2 written by an integer instruction, a gap, D2 written by AMMX, a gap, D2 used (tb/run_mask.sh; from the critic of T087 B)
# The number of each combination that fails is logged; <file.s>.names says which it is.
mk = {'load_small':'$FE14,$0201','bflyb':'$FE00,$321C','paddb':'$FE00,$3210','pmull':'$FE00,$321B','transhi':'$FE04,$0202','unpack1632':'$FE00,$021E','load':'$FE10,$0201','vperm':'$FE3F,$3200,$0123,$4567','minterm':'$FE04,$022A','packreg':'$FE02,$3006','storereg':'$FE02,$3004','bfly_d3':'$FE00,$321C'}
pre = {'none':'nop','addq':'addq.w #5,d2','move':'move.l d1,d2','mulu':'mulu.w d1,d2','lsr':'lsr.l #1,d2','ld':'move.l (a0),d2','paddb':'dc.w $FE00,$4210'}
fil = {'nop':'nop','bsel':'dc.w $FE0A,$AA4D','paddb':'dc.w $FE0C,$CC10','bsel64':'dc.w $FE0C,$CC29','addq7':'addq.l #1,d7'}
use = {'vmove16c':('dc.w $04C2,$2511',16,'c'),'storemask':('dc.w $FE19,$A244',16,'w'),'storem':('dc.w $FE19,$9205',8,'b'),'move':('move.l d2,(a1)+',4,None),'splat':('dc.w $FE02,$8441\n\tdc.w $FE19,$4045',4,None)}
o=['''	org 0
	dc.l $0100E000,start
	org $1000
	dcb.l 256,unexp
	org $10000
start:	move.l #.be,($8).w
	tst.w ($F140).l
	nop
.be:	lea ($0100E000).l,sp
	lea ($1000).w,a0
	movec a0,vbr
	move.l #$0200C020,d0
	movec d0,dtt0
	move.l #$80008000,d0
	movec d0,cacr
	cinva bc
	lea (tab).l,a0
''']
n=0; names=[]
for u,(uw,ul,ut) in use.items():
 for m,c in mk.items():
  for p,pc in pre.items():
   for f,fc in fil.items():
    for g1 in (0,1,2,3):
     for g2 in (0,1):
      if (g1==0 and g2==0 and f!='nop') or (g1+g2>3): continue
      n+=1; names.append((u,m,p,f,g1,g2))
      r = 'd3' if m=='bfly_d3' else 'd2'
      U = uw
      if m=='bfly_d3': U = {'storemask':'dc.w $FE19,$A344','vmove16c':'dc.w $04C2,$3511','storem':'dc.w $FE19,$9305','move':'move.l d3,(a1)+','splat':'dc.w $FE03,$8441\n\tdc.w $FE19,$4045'}[u]
      P = pc.replace('d2','d3').replace('$4210','$4310') if m=='bfly_d3' else pc
      o.append(f'''	move.w #{n},d5
	bsr.l setup
	{P}''' + ('\n\t'+fc)*g1 + f'\n\tdc.w {c}' + ('\n\t'+fc)*g2 + f'''
	{U}
	nop
	move.l {r},d6
	bsr.l c_{ 'cnt' if ut=='c' else 'mask16' if ul==16 else 'mask8' if ut else 'long'}''')
o.append('''	move.w #$600D,($F102).l
	stop #$2700
setup:	move.w d5,($F100).l
	lea ($02020000).l,a1
	move.l a1,a2
	moveq #7,d7
.c:	move.l #$11111111,(a2)+
	dbra d7,.c
	lea (vv).l,a3
	dc.w $FE13,$A043	; vloadm (a3),v10
	dc.w $FE53,$0101	; load (a3),e9 (number 17)?
	lea (small).l,a4
	lea (tab).l,a0
	dc.w $FE10,$0001,$FE28,$0101,16,$FE28,$0201,24,$FE28,$0301,8,$FE28,$0401,16
	dc.w $FE13,$0801,$FE13,$0901
	nop
	rts
c_cnt:	lea ($02020000).l,a1
	lea (vv).l,a3
	moveq #0,d7
.h:	move.b (a3)+,d4
	cmp.l d6,d7
	bcs.s .s
	moveq #$11,d4
.s:	cmp.b (a1)+,d4
	bne.l err
	addq.l #1,d7
	cmp.w #16,d7
	bne.s .h
	rts
c_mask16: moveq #15,d7
	bra.s c_m
c_mask8: moveq #7,d7
c_m:	lea ($02020000).l,a1
	lea (vv).l,a3
.h:	move.b (a3)+,d4
	btst d7,d6
	bne.s .s
	moveq #$11,d4
.s:	cmp.b (a1)+,d4
	bne.s err
	dbra d7,.h
	rts
c_long:	cmp.l ($02020000).l,d6
	bne.s err
	rts
err:	addq.l #1,(cnt).l
	move.l (cnt).l,d4
	cmp.l #6000,d4
	bhi.s .e
	moveq #0,d4
	move.w d5,d4
	move.l d4,($F104).l
.e:	rts
unexp:	move.w #$BAD0,($F102).l
	stop #$2700
cnt	equ	$01008000
	cnop 0,16
tab:	dc.l $01234567,$89AB5A3C,$11224433,$55667788,$99AABBCC,$DDEEA5F0,$0F1E2D3C,$4B5A6978
small:	dc.l 0,5,0,0
vv:	dc.l $A0A1A2A3,$A4A5A6A7,$A8A9AAAB,$ACADAEAF''')
s='\n'.join(o).replace('\tlea (tab).l,a0\n','\tlea (tab).l,a0\n\tclr.l (cnt).l\n',1)
import sys; open(sys.argv[1],'w').write(s)
open(sys.argv[1]+'.names','w').write('\n'.join('%d %s'%(i+1,' '.join(map(str,x))) for i,x in enumerate(names)))
print(n)
