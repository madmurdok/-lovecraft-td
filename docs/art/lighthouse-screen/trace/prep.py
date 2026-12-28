"""Splits the chosen sketches, adds the doorway, draws the tower (closed and cut open) from the board miniature."""
import os,json,math,random
from PIL import Image,ImageDraw
import numpy as np
from scipy import ndimage as nd
os.chdir(os.path.dirname(os.path.abspath(__file__)))
def save(im,k):
  os.makedirs(k,exist_ok=True);im=im.crop(im.getbbox());im.save(f'{k}/src.png');w,h=im.size
  cw,ch=[min(2048,-(-(v+64)//64)*64) for v in(w,h)]
  L=[26,42,62,88,120,160,205];M=lambda n,h,s,v0=26,a=8:dict(name=n,hue=h,sat=s,min_v=v0,levels=[l for l in L if l>=v0],color=None,min_area=a)
  spec=dict(src='src.png',scale=1,anchor=[cw//2,ch-32],ink='#090d10',canvas=[cw,ch],eps=EPS.get(k,.6),smooth=.6,
   materials=[M('grey',[0,360],[0,.24]),M('red',[335,12],[0,1]),M('brown',[12,45],[0,1]),M('gold',[45,75],[0,1]),M('green',[75,150],[0,1]),M('teal',[150,235],[0,1]),M('violet',[235,335],[0,1])],
   parts=[dict(name='body',pivot=[w/2,h],parent=None)],game=dict(canvas=[cw//2,ch//2],scale=.5))
  json.dump(spec,open(f'{k}/spec.json','w'),indent=1);print(k,im.size,(cw,ch))
EPS=json.load(open('eps.json')) if os.path.exists('eps.json') else {}
def poly(im,p,v=0):
  a=im.getchannel('A');ImageDraw.Draw(a).polygon(p,fill=v);im.putalpha(a);return im
def white_out(im,box=None):  # white background left in enclosed pockets
  A=np.array(im);z=(A[...,:3].min(-1)>232)&(A[...,3]>0)
  lab,n=nd.label(z);s=nd.sum(z,lab,range(1,n+1))
  k=np.isin(lab,[i+1 for i,v in enumerate(s) if v>120])
  if box: m=np.zeros_like(k);m[box[1]:box[3],box[0]:box[2]]=1;k&=m.astype(bool)
  A[nd.binary_dilation(k,iterations=2),3]=0;return Image.fromarray(A)
def main_blob(im,n=1):
  A=np.array(im);lab,c=nd.label(A[...,3]>90);s=nd.sum(np.ones(lab.shape),lab,range(1,c+1));o=np.argsort(-s)[:n]+1
  A[~nd.binary_dilation(np.isin(lab,o),iterations=2),3]=0;return Image.fromarray(A)
def noshadow(im): # pale grey floor shadow
  A=np.array(im).astype(int);mx=A[...,:3].max(-1);mn=A[...,:3].min(-1);z=(mx-mn<14)&(mx>95)
  lab,n=nd.label(z);s=nd.sum(z,lab,range(1,n+1));k=np.isin(lab,[i+1 for i,v in enumerate(s) if v>700]);k[:int(im.height*.8)]=0
  A[nd.binary_dilation(k,iterations=2),3]=0;return Image.fromarray(A.astype('uint8'))
src=lambda n:Image.open(f'../gen/cut/{n}.png').convert('RGBA')
def main():
  K=src('keeper_crew_s203');split=[(524,0),(524,420),(518,470),(518,542)]
  f=white_out(K.copy(),(500,340,883,542));man=poly(f.copy(),[(0,0)]+[(536,0),(536,300),(532,430),(528,470),(522,542)]+[(0,542)]);man=poly(man,[(500,418),(556,418),(552,462),(500,462)]);save(main_blob(man),'keeper_man')
  b=poly(K.copy(),[(883,0),(534,0),(534,300),(526,420),(524,455),(528,542),(883,542)]);save(main_blob(b),'keeper')
  L=noshadow(white_out(src('library_group_s205'),(480,520,560,687)));save(main_blob(L),'library')
  R=noshadow(src('ritual_crew_s204'));robe=[(135,0),(520,0),(520,120),(488,225),(438,215),(420,343),(236,343),(243,222),(172,206),(160,60)]
  a=Image.new('L',R.size,0);ImageDraw.Draw(a).polygon(robe,fill=255);m=R.copy();m.putalpha(Image.fromarray(np.minimum(np.array(a),np.array(R)[...,3])));save(main_blob(m),'ritual_man')
  save(main_blob(poly(R.copy(),robe)),'ritual')
  save(main_blob(src('grotto_ref_s206')),'grotto')
  save(main_blob(white_out(src('wing_land_ref_s205'))),'wing_land')
  H=main_blob(src('wing_sea_ref_s210'));S=4;big=H.resize((H.width*S,H.height*S),Image.LANCZOS);d=ImageDraw.Draw(big)
  q=lambda p:[(x*S,y*S) for x,y in p]
  def P(p,f,w=3): d.polygon(q(p),fill=f);d.line(q(p+[p[0],p[1]]),fill=(6,10,12),width=int(w*S),joint='curve')
  # doorway in the left wall seen from inside: daylight and the gangway beyond
  P([(268,292),(299,306),(299,446),(268,484)],(86,58,38),3);P([(273,302),(294,312),(294,446),(273,474)],(178,206,196),2)
  d.polygon(q([(273,440),(294,425),(294,446),(273,474)]),fill=(196,158,96))
  # the leaf swung out over the gangway, lantern above it
  P([(228,286),(170,304),(170,522),(228,492)],(104,70,44),4)
  for t in(.25,.5,.75):
    x=228-58*t;d.line(q([(x,286+18*t),(x,492+30*t)]),fill=(30,20,14),width=2*S)
  d.line(q([(228,286),(170,304)]),fill=(170,230,214),width=2*S);d.line(q([(171,304),(171,520)]),fill=(214,164,96),width=3*S)
  for y,z in((322,336),(446,466)): P([(228,y),(178,z),(178,z+12),(228,y+11)],(48,58,62),2)
  P([(180,398),(188,396),(188,408),(180,410)],(214,164,70),2)
  P([(236,246),(196,246),(196,253),(236,253)],(48,58,62),2);P([(192,258),(210,258),(213,284),(189,284)],(255,196,96),2.4);P([(188,253),(214,253),(210,259),(192,259)],(48,58,62),2)
  save(big.resize(H.size,Image.LANCZOS),'wing_sea')
  tower(False);tower(True)
# ---- tower: mock px (1280x720 screen), centre x=100, y = screen y - 40; 3.5 art px per mock px
KK=3.5;Q=2;G,H_,BW,TW=544,69,80,62;TOP=G-6*H_
INK=(7,12,14);D0=(11,24,28);D1=(16,36,41);D2=(27,60,65);D3=(42,88,92);D4=(66,124,124);RIM=(140,240,220)
hw=lambda y:TW+(y-TOP)/(G-TOP)*(BW-TW)
def tower(cut):
  rn=random.Random(11);im=Image.new('RGBA',(int(200*KK*Q),int(552*KK*Q)),(0,0,0,0));d=ImageDraw.Draw(im);s=KK*Q;X=100
  T=lambda p:[((X+x)*s,y*s) for x,y in p]
  def P(p,f,w=0):
    d.polygon(T(p),fill=f)
    if w:d.line(T(p+[p[0],p[1]]),fill=INK,width=int(w*s),joint='curve')
  def L(p,f=INK,w=.7): d.line(T(p),fill=f,width=max(1,int(w*s)),joint='curve')
  tone=lambda u:D4 if u<-.86 else D3 if u<-.42 else D2 if u<.36 else D1 if u<.8 else D0
  def stones(y0,y1,W,pal,ch,joint=.55,light=True,skip=.22,x0=-1,x1=1):
    y=y0;r=0
    while y<y1-.5:
      yb=min(y1,y+ch*rn.uniform(.88,1.12));n=9;off=(r%2)*.5
      es=[-1]+[math.sin((-.5+(i+off+rn.uniform(-.12,.12))/n)*math.pi) for i in range(1,n)]+[1];es=sorted(e for e in es if -1<=e<=1)
      for a,b in zip(es,es[1:]):
        if b-a<.02: continue
        c=pal((a+b)/2);j=rn.uniform(.86,1.12);c=tuple(min(255,int(v*j)) for v in c)
        P([(a*W(y),y),(b*W(y),y),(b*W(yb),yb),(a*W(yb),yb)],c)
        if rn.random()>skip: L([(b*W(y),y),(b*W(yb),yb)],INK,joint)
        if light and rn.random()<.3: L([(a*W(y)+1.2,y+1.2),(a*W(y)+(b-a)*W(y)*.6,y+1.2)],tuple(min(255,int(v*1.45)) for v in c),.7)
      if rn.random()>.06: L([(-W(yb),yb),(W(yb),yb)],INK,joint)
      y=yb;r+=1
  P([(-BW,G),(-TW,TOP),(TW,TOP),(BW,G)],D2);stones(TOP,G,hw,tone,8.6)
  wall=lambda y:hw(y)-9
  for i in range(6):
    y1=G-i*H_-6;y0=y1-H_+11
    if not cut:
      yy=(y0+y1)/2-3
      if i:
        P([(-10,yy+17),(-10,yy-8),(-6,yy-16),(0,yy-19),(6,yy-16),(10,yy-8),(10,yy+17)],D4,1.1);P([(-6.5,yy+14),(-6.5,yy-7),(0,yy-15),(6.5,yy-7),(6.5,yy+14)],(5,10,13),.8);L([(0,yy-15),(0,yy+14)],D1,1.2);L([(-6.5,yy),(6.5,yy)],D1,1.2);P([(-12,yy+17),(12,yy+17),(12,yy+20),(-12,yy+20)],D3,.9)
      else:
        P([(-16,G),(-16,yy),(-9,yy-14),(0,yy-19),(9,yy-14),(16,yy),(16,G)],D4,1.2);P([(-11,G),(-11,yy+1),(0,yy-13),(11,yy+1),(11,G)],(64,42,28),1)
        for q in(-5.5,0,5.5):L([(q,yy-9),(q,G)],INK,.7)
    else:
      W=lambda y:wall(y)
      g=[(74,70,62),(96,90,78),(118,110,94),(86,80,70),(58,54,49)]
      stones(y0,y1,W,lambda u:g[0] if u<-.8 else g[1] if u<-.4 else g[2] if u<.3 else g[3] if u<.75 else g[4],8.2,.45,False,.4)
      # stair: a quarter of the spiral, rising to the right on every floor
      n=11;pts=[]
      for k in range(n+1):
        u=k/n;th=math.pi*(1-u*.62);yb=y1-5-u*(y1-y0-3);pts.append((math.cos(th)*W(yb),yb))
      for k in range(n):
        (a,b),(a2,b2)=pts[k],pts[k+1];P([(a,b+6),(a,b2),(a2,b2),(a2,b2+6)],(44,36,30));L([(a2,b2),(a2,b2+6)],INK,.5)
      for k in range(n):
        (a,b),(a2,b2)=pts[k],pts[k+1];P([(a-.6,b2),(a2+.8,b2),(a2+.8,b2+1.9),(a-.6,b2+1.9)],(196,150,92),.45);L([((a+a2)/2,b2),((a+a2)/2,b2-11)],INK,.5) if b2-11>y0 else None
      L([(a,b+6) for a,b in pts],INK,.8);L([((a+a2)/2,b2-11) for (a,_),(a2,b2) in zip(pts,pts[1:]) if b2-11>y0],(150,108,64),1.3)
      # ceiling shade, floor boards, joists
      P([(-W(y0),y0),(W(y0),y0),(W(y0),y0+2.4),(-W(y0),y0+2.4)],(26,24,24))
      P([(-W(y1)-1,y1-5),(W(y1)+1,y1-5),(W(y1)+1,y1),(-W(y1)-1,y1)],(136,92,56),.9)
      for q in range(-5,6):L([(q*W(y1)/5.4,y1-5),(q*W(y1)/5.0,y1)],INK,.5)
      yb=y1+5
      P([(-hw(y1)+1,y1),(hw(y1)-1,y1),(hw(yb)-1,yb),(-hw(yb)+1,yb)],(64,44,32),.8)
      # cut faces of the wall: pale section, blocks
      for sg in(-1,1):
        y=y0-1;t=0
        while y<y1-1:
          yn=min(y1,y+rn.uniform(8,12));o=[(sg*W(y),y),(sg*hw(y),y),(sg*hw(yn),yn),(sg*W(yn),yn)]
          P(o,(120,146,140) if sg<0 else (84,106,104),.8);y=yn
      L([(-W(y0),y0),(-W(y1),y1)],INK,1.1);L([(W(y0),y0),(W(y1),y1)],INK,1.1)
  for q in(4,):
    y=G-q*H_;P([(-hw(y)-3,y-5),(hw(y)+3,y-5),(hw(y)+3,y+4),(-hw(y)-3,y+4)],D1,1.2);P([(-hw(y)-3,y-5),(-hw(y)*.4,y-5),(-hw(y)*.4,y-1),(-hw(y)-3,y-1)],D4)
  P([(-BW-5,G-5),(BW+5,G-5),(BW+7,G+5),(-BW-7,G+5)],D1,1.2);P([(-BW-5,G-5),(-20,G-5),(-20,G-2),(-BW-5,G-2)],D4)
  L([(-BW,G-5),(-TW,TOP)],RIM,2);L([(-BW-.8,G-5),(-TW-.8,TOP)],INK,1.1);L([(BW,G-5),(TW,TOP)],INK,1.6)
  # gallery and lantern
  y=TOP;w=74
  for k in range(7):
    u=-.9+k*.3;a=u*TW*.98;P([(a-3,y+14),(a+3,y+14),(u*w+4,y-1),(u*w-4,y-1)],D1 if u>0 else D2,.8)
  P([(-w,y-8),(w,y-8),(w-3,y+1),(-w+3,y+1)],D2,1.2);P([(-w,y-8),(-w*.3,y-8),(-w*.3,y-5),(-w,y-5)],D4)
  P([(-37,y-60),(37,y-60),(37,y-8),(-37,y-8)],(150,184,178),1.4);P([(8,y-60),(37,y-60),(37,y-8),(8,y-8)],(112,146,144))
  P([(-12,y-14),(-15,y-30),(-10,y-48),(10,y-48),(15,y-30),(12,y-14)],(206,222,206),1)
  for q in(-24,-34,-42):L([(-13,y+q+4),(13,y+q+4)],(104,140,136),1.1)
  for q in(-37,-18.5,0,18.5,37):L([(q,y-60),(q,y-8)],INK,2)
  L([(-37,y-36),(37,y-36)],INK,1.4);P([(-39,y-20),(39,y-20),(39,y-8),(-39,y-8)],D1,1.2);P([(-39,y-20),(-8,y-20),(-8,y-17),(-39,y-17)],D4)
  P([(-57,y-60),(0,y-112),(57,y-60),(40,y-56),(-40,y-56)],D2,1.4);P([(8,y-105),(0,y-112),(57,y-60),(40,y-56),(16,y-56)],D1);P([(34,y-81),(57,y-60),(44,y-57)],D0)
  for k in range(1,6):
    t=k/6;a=57*t;yy=y-112+52*t;L([(-a,yy),(-a*.4,yy+3*t),(a*.4,yy+3*t),(a,yy)],INK,.8)
    for m in range(-k,k+1):
      z=(m+.5*(k%2))/(k+1)*a;L([(z,yy+2*t),(z*1.13,yy+8.6)],INK,.6)
  L([(-57,y-60),(0,y-112),(57,y-60)],INK,1.5);L([(-55.5,y-60),(-.6,y-110)],RIM,1.7)
  L([(0,y-112),(0,y-126)],INK,3.4);L([(0,y-112),(0,y-126)],(190,140,64),1.8);d.ellipse([*T([(-4,y-120)])[0],*T([(4,y-112)])[0]],fill=(190,140,64),outline=INK,width=int(s))
  for k in range(13):
    q=-w+k*w/6;L([(q,y-24),(q,y-8)],INK,1.5);L([(q-.3,y-23),(q-.3,y-9)],D4 if k<5 else D3,.7)
  L([(-w,y-24),(w,y-24)],INK,2.6);L([(-w,y-24.4),(w,y-24.4)],RIM,.9)
  save(im.resize((im.width//Q,im.height//Q),Image.LANCZOS),'tower_cut' if cut else 'tower')
main()
