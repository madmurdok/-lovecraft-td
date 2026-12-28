"""Time rift at the lantern gallery -> layers/rift.png (other world + torn rim), rift_ledge.png (rock up to the deck), rift_crack.png (closed state).
Screen px in, drawn at Z px per screen px, saved at 3.5 (the kit scale) and cropped to the content;
the screen place of each file goes to layers/layout.json. Run: python rift_art.py"""
import numpy as np, math, random, json
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.spatial import cKDTree
Z=7;INK=(9,14,18)
def rift(cx,cy,rx,ry,tip,stand,seed=5,W=930,H=360):
  rn=random.Random(seed);P=lambda p:[(x*Z,y*Z) for x,y in p]
  # torn outline: long spikes at top and bottom, short teeth at the sides
  n=34;pts=[]
  for i in range(n):
    a=2*math.pi*i/n+rn.uniform(-.05,.05);k=(1.0 if i%2 else .84)*rn.uniform(.95,1.05)
    pts.append((cx+rx*k*math.cos(a),max(47,cy+ry*k*math.sin(a))))
  m=Image.new('L',(W*Z,H*Z));ImageDraw.Draw(m).polygon(P(pts),fill=255);M=np.array(m)>0
  im=Image.new('RGB',(W*Z,H*Z),(226,196,140));d=ImageDraw.Draw(im)
  top=cy-ry;bands=[(120,78,104),(158,100,104),(194,134,108),(220,170,120),(234,200,146)]
  for i,c in enumerate(bands):
    y=top+i*ry*.27;q=[(cx-rx-10,H),(cx-rx-10,y)]+[(cx-rx-10+j*(2*rx+20)/24,y+4*math.sin(j*.8+i*2)) for j in range(25)]+[(cx+rx+10,H)];d.polygon(P(q),fill=c)
  sx,sy=cx+rx*.52,cy-ry*.42;d.ellipse([(sx-17)*Z,(sy-17)*Z,(sx+17)*Z,(sy+17)*Z],fill=(250,226,176))
  # windowless basalt towers of the Great Race
  hz=cy+ry*.60
  def tower(x,w,h,c,l,o):
    y=hz-h;d.polygon(P([(x-w*.5,hz+30),(x-w*.4,y),(x+w*.4,y),(x+w*.5,hz+30)]),fill=c,outline=o)
    d.polygon(P([(x-w*.5,hz+30),(x-w*.4,y),(x-w*.2,y),(x-w*.26,hz+30)]),fill=l)
    d.rectangle([(x-w*.48)*Z,(y-3)*Z,(x+w*.48)*Z,(y+2)*Z],fill=l,outline=o,width=4)
    for t in(.3,.62): d.line(P([(x-w*.42,y+h*t),(x+w*.42,y+h*t)]),fill=o,width=4)
  x=cx-rx
  while x<cx+rx: tower(x,rn.uniform(12,20),rn.uniform(40,92),(186,138,112),(206,158,124),(160,116,100));x+=rn.uniform(15,26)
  for fx,w,h in((-.70,26,92),(.72,32,112),(.44,20,70),(-.34,18,58)): tower(cx+rx*fx,w,h,(122,84,88),(150,106,98),(72,48,58))
  # fern jungle
  for row,(c,y0) in enumerate((((112,104,84),hz+4),((62,74,66),hz+16))):
    d.rectangle([0,(y0+8)*Z,W*Z,H*Z],fill=c);x=cx-rx-10
    while x<cx+rx+10:
      for a in range(-70,71,20):
        L=rn.uniform(10,17);r=math.radians(a);ex,ey=x+L*math.sin(r),y0+8-L*math.cos(r)*.9;d.polygon(P([(x-1.4,y0+9),(ex,ey+3),(x+1.4,y0+9)]),fill=c)
      x+=rn.uniform(8,13)
  A=np.array(im)
  # rim: gold, violet, ink from the inside out
  di=nd.distance_transform_edt(M)/Z;do=nd.distance_transform_edt(~M)/Z
  out=np.zeros((H*Z,W*Z,4),'uint8');out[M,:3]=A[M];out[M,3]=255
  out[M&(di<5.2),:3]=(150,84,168);out[M&(di<3.2),:3]=(255,232,170);out[M&(di<1.0),:3]=INK
  g=(~M)&(do<12);out[g,:3]=(255,226,168);out[g,3]=(95*(1-do[g]/12)**1.6).astype('uint8')
  O=Image.fromarray(out,'RGBA');d=ImageDraw.Draw(O)
  # cracks running out of the tear
  for i in range(1,n,2):
    if rn.random()<.55:
      x,y=pts[i];a=math.atan2(y-cy,x-cx);q=[(x-2*math.cos(a),y-2*math.sin(a))];L=rn.uniform(5,10)
      for _ in range(3): a+=rn.uniform(-.6,.6);x+=L*math.cos(a);y+=L*math.sin(a);q.append((x,y))
      if min(b for _,b in q)<47: continue
      for w,c in((3.2,INK),(1.5,(255,232,170))):
        for j in range(3): d.line(P(q[j:j+2]),fill=c,width=max(1,int(w*(1-j*.28)*Z)))
  WORLD=O.copy();O=Image.new('RGBA',O.size)
  # ledge: top runs from the deck to the Yith and on into the other world
  tx,ty=tip;px,py=stand;R=cx+rx+4
  topl=[(tx,ty),(tx+16,ty-1),(tx+34,ty+(py-ty)*.45),(px-46,py-1),(px+48,py),(px+62,py+5),(R,py+9)]
  bot=[(R,py+52),(px+58,py+60),(px+40,py+42),(px+14,py+50),(px-8,py+34),(px-34,py+38),(px-58,py+21),(tx+34,ty+23),(tx+20,ty+14),(tx+8,ty+11),(tx-1,ty+5)]
  mm=Image.new('L',(W*Z,H*Z));ImageDraw.Draw(mm).polygon(P(topl+bot),fill=255);L=np.array(mm)>0
  X,Y=np.meshgrid(np.arange(W*Z),np.arange(H*Z));L&=(M&(di>4.6))|(X<(cx-rx*.35)*Z)   # right and bottom ends stay inside the tear
  rg=np.random.default_rng(seed);k=int(W*H/150);S_=np.stack([rg.uniform(0,W*Z,k),rg.uniform(0,H*Z,k)],1);sh=lambda q:np.stack([(q[:,0]+q[:,1]*.4)*.62,q[:,1]],1)
  ys,xs=np.nonzero(L);dd,ii=cKDTree(sh(S_)).query(sh(np.stack([xs,ys],1).astype(float)),k=2)
  pal=np.array([(96,72,86),(116,88,98),(138,106,110),(168,130,124),(76,58,74)]);C=pal[rg.choice(5,k,p=[.3,.28,.2,.09,.13])][ii[:,0]].astype(float)
  C*=(1-np.clip((ys/Z-ty)/170,0,.5))[:,None];e=dd[:,1]-dd[:,0];hl=(e<2.6*Z)&(xs<S_[ii[:,0],0])&(ys<S_[ii[:,0],1]);C[hl]=np.minimum(255,C[hl]*1.32);C[e<.8*Z]=INK
  out=np.array(O);out[ys,xs,:3]=C.astype('uint8');out[ys,xs,3]=255
  lo=nd.distance_transform_edt(L)/Z;out[L&(lo<1.2),:3]=INK
  O=Image.fromarray(out,'RGBA');d=ImageDraw.Draw(O)
  lit=[(x+(2 if i==0 else 0),y+2.4) for i,(x,y) in enumerate(topl[:-1])];d.line(P(lit),fill=(206,164,140),width=int(2.6*Z),joint='curve');d.line(P([(x,y) for x,y in topl[:-1]]),fill=INK,width=int(1.3*Z),joint='curve')
  # loose stones hanging under the tip
  for x,y,r in((tx+18,ty+30,4.5),(tx+33,ty+41,3.2),(tx+9,ty+23,2.4)):
    q=[(x+r*rn.uniform(.8,1.2)*math.cos(a),y+r*.8*rn.uniform(.8,1.2)*math.sin(a)) for a in(0,1.1,2.2,3.3,4.3,5.3)];d.polygon(P(q),fill=(92,72,84));d.line(P(q+[q[0]]),fill=INK,width=int(1.2*Z))
  return WORLD,O
def crack(cx,cy,seed=3,W=930,H=360):
  """Closed rift: a thin bright tear with a few side branches."""
  rn=random.Random(seed);im=Image.new('RGBA',(W*Z,H*Z));P=lambda p:[(x*Z,y*Z) for x,y in p];d=ImageDraw.Draw(im)
  main=[(cx+18,cy-92),(cx+6,cy-66),(cx+17,cy-48),(cx-4,cy-22),(cx+9,cy-2),(cx-9,cy+24),(cx+3,cy+44),(cx-12,cy+68),(cx-8,cy+92)]
  wid=[0,2.2,3.4,5.2,6.4,5.0,3.4,2.0,0]
  def tear(g,c): d.polygon(P([(x-w/2-g*(w>0),y) for (x,y),w in zip(main,wid)]+[(x+w/2+g*(w>0),y) for (x,y),w in list(zip(main,wid))[::-1]]),fill=c)
  br=[]
  for i,s in ((2,1),(3,-1),(4,1),(5,-1),(6,1)):
    x,y=main[i];a=(0 if s>0 else math.pi)+rn.uniform(-.7,.7);q=[(x,y)]
    for L in (15,12,9): a+=rn.uniform(-.7,.7);x+=L*math.cos(a);y+=L*math.sin(a);q.append((x,y))
    br.append(q)
  def branches(k,c):
    for q in br:
      for j in range(3): d.line(P(q[j:j+2]),fill=c,width=max(1,int(k*(1-j*.28)*Z)))
  branches(3.4,INK);tear(3.4,INK);branches(1.6,(255,232,170));tear(1.9,(150,84,168));tear(.5,(255,240,196))
  m=np.array(im)[...,3]>0;do=nd.distance_transform_edt(~m)/Z;o=np.array(im);g=(~m)&(do<14);o[g,:3]=(255,226,168);o[g,3]=(110*(1-do[g]/14)**1.6).astype('uint8');return Image.fromarray(o,'RGBA')
if __name__=='__main__':
  w,l=rift(612,180,196,130,(498,161),(640,184))
  J={}
  for n,i in(('rift',w),('rift_ledge',l),('rift_crack',crack(598,165))):
    i=i.convert('RGBa').resize((i.width//2,i.height//2),Image.LANCZOS).convert('RGBA');b=i.getbbox();i=i.crop(b);i.save('../layers/'+n+'.png');J[n]=dict(x=b[0]/3.5,y=b[1]/3.5,w=i.width/3.5,h=i.height/3.5);print(n,i.size,J[n])
  J['yith']=dict(cx=640,feet_y=186,h=112);J['nodens_envoy']=dict(x=166,y=72,h=117)   # figures, not layers
  json.dump(J,open('../layers/layout.json','w'),indent=1)
