"""Big house (4 rooms, inner stair) and the lean-to at the tower (2 rooms + attic). Units: mock px, 3.5 art px each, floors 69 px apart like the tower."""
import random,json,os,math
import numpy as np
from PIL import Image,ImageDraw
import prep_lib as pl
K,Q=3.5,2;s=K*Q;INK=(7,12,14);D1=(16,36,41);D2=(27,60,65);D3=(42,88,92);D4=(66,124,124);RIM=(140,240,220);B=[(58,38,27),(88,60,42),(122,86,58),(166,122,80)]
src=Image.open('wing_land/src.png').convert('RGBA');CELL=src.crop((100,330,602,592));BACK=src.crop((196,345,470,500))
class D:
  def __init__(z,w,h): z.im=Image.new('RGBA',(int(w*s),int(h*s)));z.d=ImageDraw.Draw(z.im);z.r=random.Random(7)
  def T(z,p): return [(x*s,y*s) for x,y in p]
  def P(z,p,f,w=0):
    z.d.polygon(z.T(p),fill=f)
    if w:z.d.line(z.T(p+[p[0],p[1]]),fill=INK,width=int(w*s),joint='curve')
  def L(z,p,f=INK,w=.7): z.d.line(z.T(p),fill=f,width=max(1,int(w*s)),joint='curve')
  def pic(z,im,x0,y0,x1,y1,flip=False):
    im=im.transpose(Image.FLIP_LEFT_RIGHT) if flip else im;im=im.resize((round((x1-x0)*s),round((y1-y0)*s)),Image.LANCZOS);z.im.paste(im,(round(x0*s),round(y0*s)),im);z.d=ImageDraw.Draw(z.im)
  def beam(z,x0,y0,x1,y1,c=1):
    z.P([(x0,y0),(x1,y0),(x1,y1),(x0,y1)],B[c],1.1);hor=x1-x0>y1-y0
    if hor: z.L([(x0+1,y0+1.1),(x1-1,y0+1.1)],B[min(3,c+1)],.9)
    else: z.L([(x0+1.1,y0+1),(x0+1.1,y1-1)],B[min(3,c+2)],.9)
    for _ in range(int(max(x1-x0,y1-y0)/9)):
      if hor: a=z.r.uniform(x0+2,x1-14);b=z.r.uniform(y0+1.6,y1-1);z.L([(a,b),(a+z.r.uniform(5,12),b)],B[0],.45)
      else: a=z.r.uniform(x0+1.6,x1-1);b=z.r.uniform(y0+2,y1-12);z.L([(a,b),(a,b+z.r.uniform(4,10))],B[0],.45)
  def side(z,x0,y0,x1,y1,lit): # outer teal clapboard wall seen in section
    z.P([(x0,y0),(x1,y0),(x1,y1),(x0,y1)],D2 if lit else D1,1.3)
    y=y0+6
    while y<y1: z.L([(x0,y),(x1,y)],INK,.5);y+=6
    if lit: z.L([(x0+.9,y0+1),(x0+.9,y1-1)],RIM,1.3)
  def slope(z,a,b,th,lit): # shingled roof edge from a (low or high) to b, thickness th upwards
    (x0,y0),(x1,y1)=a,b;L=math.hypot(x1-x0,y1-y0);ux,uy=(x1-x0)/L,(y1-y0)/L;nx,ny=(uy,-ux) if ux>0 else (-uy,ux)
    q=lambda t,n:(x0+ux*t+nx*n,y0+uy*t+ny*n);z.P([q(0,0),q(L,0),q(L,th),q(0,th)],D2 if lit else D1,1.6)
    for r in range(2):
      t=-4+r*4
      while t<L:
        e=min(L,t+z.r.uniform(8,11));lo,hi=th*r/2,th*(r+1)/2;c=[D2,D3,D4][z.r.choice([0,1,1,2])] if lit else [D1,D2][z.r.choice([0,1,1])]
        z.P([q(max(0,t),lo),q(e,lo),q(e,hi+.6),q(max(0,t),hi+.6)],c,.8);t=e
    if lit:z.L([q(0,th),q(L,th)],RIM,1.3)
    z.L([q(0,-2.4),q(L,-2.4)],INK,5.4);z.L([q(0,-2.4),q(L,-2.4)],B[1] if lit else B[0],3.6)
  def footing(z,x0,x1,y):
    x=x0
    while x<x1-3:
      e=min(x1,x+z.r.uniform(15,26));z.P([(x+1,y),(e-1,y),(e,y+3),(e-.6,y+8),(x+.8,y+8),(x,y+4)],D3,1);z.L([(x+3,y+2),(e-5,y+2)],D4,1.1);x=e
  def planks(z,poly,x0,x1,step,c0,c1):
    im=Image.new('RGBA',z.im.size);d=ImageDraw.Draw(im);x=x0
    while x<x1:
      j=z.r.uniform(.85,1.1);c=tuple(int(v*j) for v in(c0 if z.r.random()<.5 else c1));d.rectangle([x*s,0,(x+step)*s,z.im.height],fill=c+(255,));d.line([(x*s,0),(x*s,z.im.height)],fill=INK,width=int(.7*s))
      x+=step
    m=Image.new('L',z.im.size);ImageDraw.Draw(m).polygon(z.T(poly),fill=255);z.im.paste(im,(0,0),m);z.d=ImageDraw.Draw(z.im);z.L(poly+[poly[0]],INK,1.2)
  def out(z,k): pl.save(z.im.resize((z.im.width//Q,z.im.height//Q),Image.LANCZOS),k)
def big():
  z=D(342,250);gy=236  # floor line of the ground floor; screen y 574
  X0,X1=16,326;r1,st,r2=(26,150),(156,186),(192,316);up=gy-69;ev=up-64
  z.P([(X0+4,ev+2),(171,ev-88),(X1-4,ev+2)],INK)
  z.planks([(X0+14,ev),(171,ev-80),(X1-14,ev)],20,322,9,(74,50,36),(92,62,43))
  # attic window
  z.P([(159,ev-24),(159,ev-44),(171,ev-54),(183,ev-44),(183,ev-24)],B[2],1.4);z.P([(162,ev-27),(162,ev-43),(171,ev-50),(180,ev-43),(180,ev-27)],(150,184,178),1);z.L([(171,ev-50),(171,ev-27)],INK,1.3);z.L([(162,ev-37),(180,ev-37)],INK,1.3)
  # chimney
  for i in range(9):
    y=ev-100+i*7
    for j in range(4):
      o=(i%2)*3.5;a=250+j*7-o;z.P([(max(250,a),y),(min(270,a+7),y),(min(270,a+7),y+7),(max(250,a),y+7)],[(116,58,44),(138,72,52),(96,48,38)][z.r.randrange(3)],.6) if min(270,a+7)-max(250,a)>1 else None
  z.P([(247,ev-105),(273,ev-105),(273,ev-99),(247,ev-99)],D3,1.2);z.L([(250,ev-99),(250,ev-40)],(210,130,90),1)
  for y1 in(up,gy):
    y0=y1-61
    z.pic(CELL,r1[0],y0,r1[1],y1);z.pic(CELL,r2[0],y0,r2[1],y1,True);z.pic(BACK,st[0]-6,y0,st[1]+6,y1)
  # stair well: a flight up to the first floor, and up to the attic hatch
  for y1 in(gy,up):
    n=8;w=(st[1]-st[0]+6)/n
    for i in range(n):
      x=st[0]-3+i*w;y=y1-3-(i+1)*(54/n);z.P([(x,y),(x+w,y),(x+w,y+9),(x,y+15)],(44,32,26))
      z.P([(x-.8,y),(x+w+.4,y),(x+w+.4,y+2.2),(x-.8,y+2.2)],B[3],.7);z.L([(x+w/2,y),(x+w/2,y-11)],INK,.8)
    z.L([(st[0]-3+w/2,y1-3-54/n-11),(st[1]+3-w/2,y1-3-54-11+2)],INK,2.6);z.L([(st[0]-3+w/2,y1-3-54/n-11),(st[1]+3-w/2,y1-3-54-11+2)],B[2],1.4)
  for y in(ev-4,up,): z.beam(X0+2,y,X1-2,y+8,2)
  z.beam(X0+2,gy,X1-2,gy+6,2)
  for x in(r1[1],r2[0]-6): z.beam(x,ev+4,x+6,up,1);z.beam(x,up+8,x+6,gy,1)
  z.side(X0,ev,X0+10,gy+5,True);z.side(X1-10,ev,X1,gy+5,False)
  z.footing(X0-4,X1+4,gy+5)
  z.slope((X0-13,ev+9),(171.5,ev-87),11,True);z.slope((X1+13,ev+9),(170.5,ev-87),11,False);z.P([(161,ev-98),(171,ev-105),(181,ev-98),(181,ev-89),(171,ev-94),(161,ev-89)],D4,1.3)
  z.out('house_big')
def lean():
  z=D(178,262);gy=250;x0,x1=10,136;up=gy-69;at=up-69   # x0 = tower side; screen x = 508+x
  hi,lo=at-84,at-26
  z.planks([(x0-8,at),(x0-8,hi+4),(x1+6,lo),(x1+6,at)],0,150,9,(104,72,50),(124,86,60))
  z.P([(x0-8,at-7),(x1+4,at-7),(x1+4,at),(x0-8,at)],B[2],1)
  # small attic window near the low end
  z.P([(104,at-26),(122,at-26),(122,at-10),(104,at-10)],B[3],1.2);z.P([(107,at-23),(119,at-23),(119,at-13),(107,at-13)],(150,184,178),.9);z.L([(113,at-23),(113,at-13)],INK,1.1)
  for y1 in(up,gy): z.pic(CELL,x0,y1-61,x1,y1,True)
  for y in(at,up): z.beam(x0-8,y,x1+8,y+8,2)
  z.beam(x0-8,gy,x1+8,gy+6,2);z.beam(x0-8,hi+2,x0-1,at,1);z.beam(x0-8,at+8,x0-1,up,1);z.beam(x0-8,up+8,x0-1,gy,1)
  z.side(x1,lo+2,x1+10,gy+5,False);z.footing(x0-8,x1+14,gy+5)
  z.slope((x1+26,lo+8),(x0-9,hi-2),11,False);z.L([(x0-9,hi-13),(x1+22,lo-4)],D4,1.6)
  z.out('house_lean')
big();lean()
