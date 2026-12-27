"""Fixed day background as three separate layers (sky, sea, cliff), 2 px per screen px, play area 0-930 x 44-690."""
import math,random
import numpy as np
from PIL import Image,ImageDraw
from scipy.spatial import cKDTree
W,H,TOP=930,646,44;Q=4;OUT='../layers/';INK=(9,18,21)
def new(): im=Image.new('RGBA',(W*Q,H*Q));return im,ImageDraw.Draw(im)
T=lambda p:[(x*Q,(y-TOP)*Q) for x,y in p]
def save(im,n): im.convert('RGBa').resize((W*2,H*2),Image.LANCZOS).convert('RGBA').save(OUT+n+'.png')
def cloud(d,x0,x1,base,h,seed,tones,flat=.16):
  """a bank with a flat bottom: big billows, each lower tone is the same bank pushed down and right"""
  r=random.Random(seed);n=max(4,int((x1-x0)/(h*.55)));B=[]
  for i in range(n):
    t=(i+.5)/n;e=math.sin(math.pi*t)**.7;R=h*(.34+.30*e)*r.uniform(.8,1.15);B.append((x0+(x1-x0)*t+r.uniform(-4,4),base-R*.55-h*.42*e*r.uniform(.5,1),R))
  for k,c in enumerate(tones):
    o=k*h*.13;lay=Image.new('L',(W*Q,H*Q));q=ImageDraw.Draw(lay)
    for x,y,R in B:
      s=R*(1-k*.13);q.ellipse(T([(x-s+o*.7,y-s+o),(x+s+o*.7,y+s+o)]),fill=255)
    q.rectangle(T([(0,base),(W,TOP+H)]),fill=0);q.rounded_rectangle(T([(x0-h*.25+o,base-h*flat*(1-k*.25)),(x1+h*.25-o*.6,base)]),radius=int(h*flat*Q*.5),fill=255)
    yield lay,c
def sky():
  im,d=new()
  bands=[(122,146,146),(134,157,155),(147,168,164),(160,180,173),(174,191,181),(188,202,189)];ys=[44,150,262,372,470,556,690]
  for i,c in enumerate(bands):
    pts=[(x,ys[i]+(0 if i==0 else 5*math.sin(x/97+i*1.7)+3*math.sin(x/41+i))) for x in range(0,W+11,10)];d.polygon(T(pts+[(W,690),(0,690)]),fill=c)
  for a in [(560,980,250,74,3,[(150,171,167),(136,158,156),(124,146,146)]),(-60,300,214,70,8,[(148,169,165),(134,156,154),(122,144,144)]),
            (-90,190,330,44,12,[(170,188,179),(156,175,169)]),(640,960,396,52,21,[(183,199,187),(169,187,177),(157,176,169)]),(180,400,128,34,31,[(140,162,159),(129,152,150)]),
            (540,760,520,26,40,[(197,210,196),(183,198,186)])]:
    for lay,c in cloud(d,*a): im.paste(c+(255,),(0,0),lay)
  d=ImageDraw.Draw(im)
  for x,y,s in((612,196,7),(640,184,5),(664,205,6),(268,268,6),(292,258,4.5)):
    d.line(T([(x-s,y-s*.35),(x-s*.45,y-s*.6),(x,y),(x+s*.45,y-s*.6),(x+s,y-s*.35)]),fill=(48,68,72),width=int(1.5*Q),joint='curve')
  save(im,'sky')
def sea():
  im,d=new();L=652;r=random.Random(5)
  for y,c in((L,(62,112,120)),(L+7,(42,90,102)),(L+18,(30,72,86)),(L+30,(22,56,70))): d.polygon(T([(x,y+(0 if y==L else 1.3*math.sin(x/9+y))) for x in range(600,W+4,3)]+[(W,692),(600,692)]),fill=c)
  # far headland on the horizon
  d.polygon(T([(866,L),(876,L-5),(890,L-8),(905,L-7),(916,L-12),(930,L-13),(930,L)]),fill=(112,142,144));d.line(T([(600,L),(W,L)]),fill=(156,206,204),width=int(1.3*Q))
  for i in range(34):
    y=L+3+36*(i/34)**1.2;x=r.uniform(700,W-6);w=4+(y-L)*.35*r.uniform(.6,1.4);c=(120,178,182) if y<L+16 else (76,134,144)
    d.polygon(T([(x-w,y),(x-w*.3,y-1.1),(x+w*.4,y-.7),(x+w,y),(x+w*.2,y+.5)]),fill=c)
  save(im,'sea')
LAND=[(0,586),(60,584),(120,586),(200,588),(260,586),(350,587),(560,586),(650,588),(742,584),(756,600),(763,626),(769,652),(775,690),(0,690)]
def cliff(seed=4,cell=26):
  im,d=new();rng=np.random.default_rng(seed);x1,y0=780,580;w,h=x1*Q,(692-y0)*Q;n=int(x1*112/cell/cell*1.5)
  P=np.stack([rng.uniform(0,w,n),rng.uniform(0,h,n)],1);X,Y=np.meshgrid(np.arange(w),np.arange(h));sh=lambda q:np.stack([(q[:,0]+q[:,1]*.35)*.62,q[:,1]],1)
  D,i=cKDTree(sh(P)).query(sh(np.stack([X.ravel(),Y.ravel()],1).astype(float)),k=2);D=D/Q
  t=np.array([(19,40,45),(24,52,57),(31,66,70),(42,84,87),(16,32,37)]);C=t[rng.choice(5,n,p=[.3,.28,.2,.08,.14])][i[:,0]].reshape(h,w,3).astype(float);e=(D[:,1]-D[:,0]).reshape(h,w);px=P[i[:,0],0].reshape(h,w);py=P[i[:,0],1].reshape(h,w)
  C[(X>px+4*Q)&(Y>py)]*=.82   # one hard shadow facet per stone
  C[(e<2.2)&(e>=1.2)&(X<px)&(Y<py+2*Q)]*=1.5;C[e<1.2]=INK
  step=np.floor(Y/h*4)/4*.34;C=np.clip(C*(1-step[...,None]),0,255).astype('uint8')
  m=Image.new('L',(w,h));ImageDraw.Draw(m).polygon([(x*Q,(y-y0)*Q) for x,y in LAND],fill=255);im.paste(Image.fromarray(C),(0,(y0-TOP)*Q),m);d=ImageDraw.Draw(im)
  r=random.Random(9);top=lambda x:np.interp(x,[p[0] for p in LAND[:9]],[p[1] for p in LAND[:9]])
  d.line(T(LAND[8:13]),fill=INK,width=int(2.6*Q),joint='curve')
  # turf cap with tufts
  low=[(x,top(x)+4+r.uniform(0,3.4)) for x in range(744,-1,-7)];d.polygon(T([(x,top(x)-1) for x in range(0,744,4)]+low),fill=(38,72,58));d.line(T(low),fill=INK,width=int(1.2*Q))
  x=2
  while x<738:
    a=r.uniform(3,6.5);y=top(x);c=[(38,72,58),(52,94,72),(66,112,84)][r.randrange(3)]
    for k in(-1,0,1): d.polygon(T([(x+k*2-1.1,y+1),(x+k*2+1.1,y+1),(x+k*3.4+a*.25,y-a*(1 if k==0 else .7))]),fill=c)
    x+=r.uniform(5,19)
  d.line(T([(x,top(x)-1) for x in range(0,744,4)]),fill=(126,190,158),width=int(.9*Q))
  save(im,'cliff')
sky();sea();cliff()
