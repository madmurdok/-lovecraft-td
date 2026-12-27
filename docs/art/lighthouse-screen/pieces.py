"""Slot pieces as separate transparent files, 3.5 art px per screen px: underground rooms, padlock, boards, plus sign, the hut on its piles."""
import math,random
from PIL import Image,ImageDraw
K,Q=3.5,2;S=K*Q;INK=(9,18,21);OUT='layers/'
class D:
  def __init__(z,w,h): z.w,z.h=w,h;z.im=Image.new('RGBA',(int(w*S),int(h*S)));z.d=ImageDraw.Draw(z.im)
  def T(z,p): return [(x*S,y*S) for x,y in p]
  def P(z,p,f,w=0): z.d.polygon(z.T(p),fill=f);w and z.d.line(z.T(p+p[:2]),fill=INK,width=int(w*S),joint='curve')
  def L(z,p,f,w): z.d.line(z.T(p),fill=f,width=max(1,int(w*S)),joint='curve')
  def save(z,n): z.im.convert('RGBa').resize((round(z.w*K),round(z.h*K)),Image.LANCZOS).convert('RGBA').save(OUT+n+'.png');print(n,round(z.w*K),round(z.h*K))
def room(name,seed,stair):
  # canvas 156 x 82, clear room 132 x 53 at (12,12), floor line y 65
  z=D(156,82);r=random.Random(seed);u,v,t,f=12,144,12,65;c=[(62,64,60),(74,74,68),(84,82,74),(92,90,80),(70,74,74)]
  rim=[]
  for i in range(34):
    a=i/34*2*math.pi;ca,sa=math.cos(a),math.sin(a);rim.append((78+74*math.copysign(abs(ca)**.34,ca)+r.uniform(-2.2,2.2),41+37*math.copysign(abs(sa)**.34,sa)+r.uniform(-1.8,1.8)))
  z.P(rim,(10,20,23),2.2)
  # broken rock blocks round the mouth
  for i in range(34):
    a,b=rim[i],rim[(i+1)%34];m=lambda p,k:(78+(p[0]-78)*k,41+(p[1]-41)*k);z.P([a,b,m(b,.93),m(a,.93)],[(24,52,57),(31,66,70),(42,84,87)][r.randrange(3)],.9)
    if a[1]<30 or a[0]<30: z.L([a,b],(96,160,158),.7)
  y=t;row=0
  while y<f:
    x=u-(row%2)*10
    while x<v:
      e=x+r.uniform(17,26);q=[(max(u,x),y),(min(v,e),y),(min(v,e),min(f,y+9)),(max(u,x),min(f,y+9))];k=r.choice(c)
      if q[1][0]>q[0][0]:
        z.P(q,k,.7)
        if r.random()<.35:z.L([(q[0][0]+2,y+1.6),(min(q[1][0]-2,q[0][0]+r.uniform(6,14)),y+1.6)],tuple(min(255,n+34) for n in k),.7)
      x=e
    y+=9;row+=1
  # flat shade under the vault and at the right wall, as in the tower
  sh=Image.new('RGBA',z.im.size);q=ImageDraw.Draw(sh);q.polygon(z.T([(u,t),(v,t),(v,f),(v-14,f),(v-20,t+9),(u,t+7)]),fill=(8,14,18,110));z.im.alpha_composite(sh);z.d=ImageDraw.Draw(z.im)
  if stair=='ladder':  # hatch in the vault and a steep ladder at the left wall; clear floor is x 32-144
    z.P([(u+1,t-1),(u+19,t-1),(u+17.5,t+4),(u+2.5,t+4)],(16,24,28),1);z.L([(u+.5,t+4.4),(u+19.5,t+4.4)],INK,3.6);z.L([(u+1,t+4.4),(u+19,t+4.4)],(150,96,56),2)
    for i in range(8): y=t+9.5+i*6;z.L([(u+4.6,y),(u+15.4,y)],INK,3.4);z.L([(u+4.8,y),(u+15.2,y)],(196,150,92),1.9)
    for x in(u+4.6,u+15.4): z.L([(x,t+1),(x,f)],INK,3.8);z.L([(x,t+1.4),(x,f-.6)],(118,76,46),2.2);z.L([(x-.6,t+2),(x-.6,f-1)],(164,112,68),.6)
  elif stair:
    N=11;p=[(78+math.cos(math.pi*(1-i/N*.62))*66,f-i/N*52) for i in range(N+1)]
    z.L([(a,b+3.4) for a,b in p],INK,6)
    z.L([(a,b+3.4) for a,b in p],(70,48,34),4)
    for (a,b),(a2,b2) in zip(p,p[1:]): z.P([(a-.6,b2),(a2+1,b2),(a2+1,b2+2.4),(a-.6,b2+2.4)],(196,150,92),.6);z.L([((a+a2)/2,b2),((a+a2)/2,max(t,b2-9))],INK,.7)
    rl=[((a+a2)/2,b2-9) for (a,b),(a2,b2) in zip(p,p[1:]) if b2-9>t];z.L(rl,INK,2.2);z.L(rl,(150,96,56),1.2)
  z.P([(u-1,f),(v+1,f),(v+1,f+5),(u-1,f+5)],(104,110,98),1.3);z.L([(u,f+1.2),(v,f+1.2)],(158,166,146),.8)
  x=u+14
  while x<v-4: z.L([(x,f),(x,f+5)],INK,.8);x+=r.uniform(16,24)
  z.save(name)
room('underground_stair',3,True);room('underground_ladder',3,'ladder');room('underground_a',4,False);room('underground_b',9,False)
z=D(24,30)
z.d.arc([5*S,2*S,19*S,20*S],180,360,fill=INK,width=int(5.4*S));z.d.arc([6.1*S,3.1*S,17.9*S,19*S],180,360,fill=(206,164,76),width=int(3*S));z.P([(3,12),(21,12),(21,27),(3,27)],(196,152,66),1.7);z.P([(4,13),(7,13),(7,26),(4,26)],(236,200,112));z.P([(17.5,13),(20,13),(20,26),(17.5,26)],(142,104,44))
z.d.ellipse([10*S,16*S,14*S,20*S],fill=INK);z.P([(11.2,19),(12.8,19),(13.4,24),(10.6,24)],INK);z.save('lock')
z=D(126,62);r=random.Random(6)
for i in range(4):
  y=3+i*14.5;t=r.uniform(-3,3);k=[(98,68,46),(84,58,40),(112,78,52)][i%3];q=[(1,y+t),(125,y-t),(124.4,y-t+11),(1.6,y+t+11)];z.P(q,k,1.6);z.L([(3,y+t+1.6),(123,y-t+1.6)],tuple(n+40 for n in k),.9)
  for _ in range(6): a=r.uniform(8,100);z.L([(a,y+r.uniform(4,9)),(a+r.uniform(8,20),y+r.uniform(4,9))],(48,32,24),.5)
  for x in(6,120): z.d.ellipse([(x-1.5)*S,(y+4)*S,(x+1.5)*S,(y+7)*S],fill=(150,156,150),outline=INK,width=int(.6*S))
z.save('boards')
z=D(26,26);[z.L(p,INK,6) for p in([(2,13),(24,13)],[(13,2),(13,24)])];[z.L(p,(240,236,214),3) for p in([(3.4,13),(22.6,13)],[(13,3.4),(13,22.6)])];z.save('plus')
# hut: same geometry as the accepted mock (mocks/final3.py). Local origin = screen (726.7, 456); the back piles end at the
# water line at 659, the front ones at 669; the ripples belong to the sea, so they are a separate file
import numpy as np
im=Image.open('trace/wing_sea/figure.png').convert('RGBA');im=im.crop(im.getbbox());sx,sy=106/400,64/275;yt=46;Y=lambda q:yt+(q-217)*sy;X=lambda q:q*sx
WW,HH=X(im.width)+2,218;o=Image.new('RGBA',(round(WW*K),round(HH*K)));zz=214;R=D(WW,HH)
def put(a,x0,y0,x1,y1): a=a.convert('RGBa').resize((max(1,round((x1-x0)*K)),max(1,round((y1-y0)*K))),Image.LANCZOS).convert('RGBA');o.alpha_composite(a,(round(x0*K),round(y0*K)))
for a,b,w in((288,348,203),(552,614,203),(216,288,213),(622,700,213)):
  put(im.crop((a,532,b,612)),X(a),Y(530),X(b),w);m=(X(a)+X(b))/2;e=[(m-13+26*i/20,w+2.4*math.sin(math.pi*i/20)) for i in range(21)];R.P(e+[(m+13,w),(m-13,w)][:0]+[(p[0],w-1.6*math.sin(math.pi*(1-i/20))) for i,p in enumerate(e[::-1])],(42,90,102) if w<210 else (30,72,86));R.L(e,(150,200,200),1.3)
put(im.crop((zz,512,im.width,535)),X(zz),Y(512),X(im.width),Y(535));put(im.crop((0,0,im.width,217)),0,0,X(im.width),yt)
gl=im.crop((0,512,zz,690));ar=np.array(gl)
for q in range(zz):
  bot=(596 if 38<=q<=78 else 566 if q<112 else 566-(q-112)*.32)-512;ar[int(bot):,q,3]=0
put(Image.fromarray(ar,'RGBA'),0,Y(512),X(zz),Y(690));put(im.crop((0,217,im.width,512)),0,yt,X(im.width),Y(512)+.4)
ar=np.array(o).astype(int);H0=ar.shape[0];w=(ar[...,:3].min(-1)>214)&(ar[...,3]>200);w[:,:int(X(255)*K)]=0;w[:,int(X(300)*K):]=0;ar[w,:3]=(180,203,192);o=Image.fromarray(ar.astype('uint8'),'RGBA')
o.save(OUT+'hut.png');print('hut',o.size);R.save('hut_ripples')
