import sys,math,random,json;sys.path.insert(0,'.')
from mock import *
import numpy as np
T='../trace/'
fig={}
P2=None
G=lambda n:Image.open('../layers/'+n+'.png').convert('RGBA')
def piece(c,n,x,y,tint=None):
  im=G(n)
  if tint: a=np.array(im).astype(float);w=(a[...,3]>0);w[:42]=0;w[227:]=0;w[:,:42]=0;w[:,504:]=0;a[w,:3]=np.clip(a[w,:3]*np.array(tint)*1.02,0,255);im=Image.fromarray(a.astype('uint8'),'RGBA')
  put(c,im,x,y,x+im.width/3.5,y+im.height/3.5);c.d=ImageDraw.Draw(c.im)
def F(k):
  if k.startswith('p:') and k not in fig: i=Image.open(T+k[2:]+'/figure.png').convert('RGBA');fig[k]=i.crop(i.getbbox())
  if k not in fig: i=Image.open(T+k+'/figure.png').convert('RGBA');fig[k]=i.crop(i.getbbox())
  return fig[k]
def put(c,im,x0,y0,x1,y1):
  im=im.convert('RGBa').resize((max(1,round((x1-x0)*S)),max(1,round((y1-y0)*S))),Image.LANCZOS).convert('RGBA');c.im.paste(im,(round(x0*S),round(y0*S)),im)
def voronoi(c,poly,seed=4,cell=26):
  rng=np.random.default_rng(seed);xs=[p[0] for p in poly];ys=[p[1] for p in poly];x0,x1,y0,y1=int(min(xs)),int(max(xs)),int(min(ys)),int(max(ys))
  w,h=(x1-x0)*S,(y1-y0)*S;n=int((x1-x0)*(y1-y0)/cell/cell*1.5)
  P=np.stack([rng.uniform(0,w,n),rng.uniform(0,h,n)],1);X,Y=np.meshgrid(np.arange(w),np.arange(h))
  from scipy.spatial import cKDTree
  sc=np.array([.62,1.]);sh=lambda q:np.stack([(q[:,0]+q[:,1]*.35)*sc[0],q[:,1]*sc[1]],1)
  d,i=cKDTree(sh(P)).query(sh(np.stack([X.ravel(),Y.ravel()],1).astype(float)),k=2)
  t=np.array([(19,40,45),(24,52,57),(31,66,70),(42,84,87),(16,32,37)]);pick=rng.choice(5,n,p=[.3,.28,.2,.08,.14]);C_=t[pick][i[:,0]].reshape(h,w,3).copy()
  e=(d[:,1]-d[:,0]).reshape(h,w);C_[e<1.7*S/2+.6]=(9,18,21);hl=(e<4.2)&(e>=2.4)&((X.ravel()<P[i[:,0],0]).reshape(h,w));C_[hl]=np.minimum(255,C_[hl]*1.45)
  dep=np.clip((Y/h)*.35,0,.35)[...,None];C_=(C_*(1-dep)).astype('uint8')
  m=Image.new('L',(w,h),0);ImageDraw.Draw(m).polygon([((a-x0)*S,(b-y0)*S) for a,b in poly],fill=255);c.im.paste(Image.fromarray(C_),(x0*S,y0*S),m);c.d=ImageDraw.Draw(c.im)
ROOM={'keeper':('keeper','keeper_man','Смотритель',(1.16,.96,.74)),'library':('library',None,'Библиотека',(1.0,.98,.82)),'ritual':('ritual','ritual_man','Ритуальный зал',(1.08,.66,.70)),}
NEW={'sigil_room':(None,'Комната знака',(.86,.84,1.02)),'watch_gallery':(None,'Галерея',(.84,.92,1.06)),'tillinghast_lab':(None,'Лаборатория',(.92,.80,.94)),'shooting_range':(None,'Стрельбище',(1.0,.92,.78)),'shrine':(None,'Святилище',(.82,.94,.84)),
 'powder_store':('dynamiter','Пороховой склад',(1.0,.84,.72)),'lamp_shed':(None,'Ламповая',(1.0,.94,.74)),'observatory':(None,'Обсерватория',(.76,.82,1.06)),'boathouse':('harpooner','Лодочный сарай',(1,1,1)),'gun_yard':('gunner','Орудийный двор',(1,1,1))}
for k,(m,l,t) in NEW.items(): ROOM[k]=(k,m,l,t)
MH={'dynamiter':44,'harpooner':47,'gunner':45}
def furnish2(c,k,cx,y,mw,mh,people,al):
  a=F('p:'+k);m=F('p:'+ROOM[k][1]) if ROOM[k][1] and people else None
  h=min(mh,56 if k=='boathouse' else 50) if k!='gun_yard' else 63;mhh=MH[ROOM[k][1]]*min(h,55)/50 if m else 0;wm=m.width*mhh/m.height if m else 0;gap=-4 if m else 0
  s=min(h/a.height,(mw-wm-gap)/a.width);W=a.width*s+wm+gap;x=cx-W/2 if al=='c' else cx-W
  put(c,a,x,y-a.height*s,x+a.width*s,y)
  if m: put(c,m,x+a.width*s+gap,y-mhh+.6,x+W,y+.6)
def glow(c,x,y):
  gx,gy=x*S,y*S;m=Image.new('L',c.im.size,0);dd=ImageDraw.Draw(m)
  for r in range(12,0,-1): dd.ellipse([gx-r*3.4*S*.75,gy-r*2.4*S*.75,gx+r*3.4*S*.75,gy+r*1.9*S*.75],fill=int((13-r)*7))
  c.im.paste(Image.new('RGB',c.im.size,(130,255,160)),(0,0),m)
LAY=json.load(open('../layers/layout.json'))
def lay(c,n): q=LAY[n];put(c,G(n),q['x'],q['y'],q['x']+q['w'],q['y']+q['h'])
IT=json.load(open('../room_items.json'))
def spread(c,k,cx,y,mw,mh,W,people,al):
  """Wide slot (W = clear width): items stand apart. Tight slot: the whole picture while it fits at full height, else the main item only."""
  if k not in IT: return False
  R=IT[k];ww,wh=R['size'];man=ROOM[k][1] if people else None
  if k=='keeper': s=min(55,mh)/wh;m=F(man) if man else None;mw_=m.width*s if m else 0;mh_=m.height*s if m else 0
  else: s=min(50,mh)/wh;m=F('p:'+man) if man else None;mh_=MH[man] if m else 0;mw_=m.width*mh_/m.height if m else 0
  its=[(F('p:'+k+'__'+i['name']),(i['box'][2]-i['box'][0])*s,(i['box'][3]-i['box'][1])*s,(wh-i['box'][3])*s,i['name']) for i in R['items']]
  def row(L,gap,al):
    tot=sum(l[1] for l in L)+(mw_ if m else 0)+gap*(len(L)-1+(1 if m else 0));x=cx-tot/2 if al=='c' else cx-tot
    for im,w,h,b,n_ in L:
      put(c,im,x,y-b-h,x+w,y-b)
      if n_=='pedestal': glow(c,x+346*s,y-b-h+50*s)
      x+=w+gap
    if m: put(c,m,x,y-mh_+.6,x+mw_,y+.6)
  n=len(its)-1+(1 if m else 0);tot=sum(l[1] for l in its)+mw_
  if W and (W*.94-tot)/n>=1.5: row(its,min(15,(W*.94-tot)/n),'c');return True
  if ww*s+mw_-4*(m is not None)>mw+1: L=[l for l in its if l[4]==R['main']];row(L,1,al);return True
  return False
def furnish(c,k,cx,y,mw,mh,people=True,al='c',W=0):
  if spread(c,k,cx,y,mw,mh,W,people,al): return
  if k in NEW: return furnish2(c,k,cx,y,mw,mh,people,al)
  f,man,_,_=ROOM[k]; a=F(f)
  if k=='keeper':
    m=F(man);W=a.width+(m.width-6 if people else 0);s=min(mw/W,mh/a.height);x=cx-W*s/2 if al=='c' else cx-W*s
    put(c,a,x,y-a.height*s,x+a.width*s,y)
    if people:put(c,m,x+(a.width-6)*s,y-m.height*s+.5,x+W*s,y+.5)
  elif k=='ritual':
    m=F(man);H=336+246 if people else a.height;s=min(mw/a.width,mh/H);x=cx-a.width*s/2 if al=='c' else cx-a.width*s
    if people: put(c,m,x+128*s,y-(H)*s,x+(128+m.width)*s,y-(H-m.height)*s)
    put(c,a,x,y-a.height*s,x+a.width*s,y)
  else:
    s=min(mw/a.width,mh/a.height);x=cx-a.width*s/2 if al=='c' else cx-a.width*s;put(c,a,x,y-a.height*s,x+a.width*s,y)
    glow(c,x+565*s,y-a.height*s+262*s)
def label(c,x,y,k): c.d=ImageDraw.Draw(c.im);c.t(x,y,ROOM[k][2],n=11,bg=(12,20,22))
def plus(c,x,y): piece(c,'plus',x-13,y-13)
def lock(c,x,y): piece(c,'lock',x-12,y-17)
def wing(c,kind,x0,y1,w,h,roof,legs,k,people=True):
  im=F(kind);a,b,d,e,z=(100,327,602,592,612) if kind=='wing_land' else (254,217,654,492,512)
  sx=w/(d-a);sy=h/(e-b);L=x0-a*sx;R=L+im.width*sx;yt=y1-h;ym=yt+(z-b)*sy
  put(c,im.crop((0,0,im.width,b)),L,yt-roof,R,yt);put(c,im.crop((0,z,im.width,im.height)),L,ym,R,ym+legs);put(c,im.crop((0,b,im.width,z)),L,yt,R,ym+.4)
  if k=='free': plus(c,x0+w/2,y1-h/2)
  elif k=='locked':
    c.d=ImageDraw.Draw(c.im)
    for i in range(4):
      q=yt+5+i*(h-6)/4;c.p([(x0+2,q),(x0+w-2,q-2+i%2*4),(x0+w-2,q+9+i%2*4),(x0+2,q+11)],(84,58,40) if i%2 else (98,68,46),INK,1.4)
    lock(c,x0+w/2,y1-h/2)
  else: furnish(c,k,x0+w/2,y1-3,w*.84,h*.93,people);label(c,x0+w/2,y1+4,k)
BUY=[('smugglers','Контрабандисты','грот'),('yith','Йит','разлом у площадки'),('nodens','Посланник Ноденса','прилетает к площадке')]
def buyers(c,on):
  c.d=ImageDraw.Draw(c.im);c.r(934,402,1278,646,(24,26,33));c.t(946,414,'ПРОДАТЬ РЕЛИКВИИ',a='lm',n=13,f=(226,200,130))
  for i,(k,n,w) in enumerate(BUY):
    y=432+i*52;s=k in on;c.r(944,y,1266,y+44,(74,60,40) if s else (32,34,44),(226,200,130) if s else (70,70,92),2 if s else 1);c.t(958,y+15,n,a='lm',n=13);c.t(958,y+32,w+(' – здесь' if s else ''),a='lm',n=10,f=(170,172,176))
def screen(st,name,title,on=()):
  c=C();g,h,x,SL=584,69,432,652
  for k in('sky','sea','cliff'): put(c,Image.open('../layers/'+k+'.png'),0,44,930,690)
  GX=532;put(c,F('grotto'),GX,590,GX+240,692);c.d=ImageDraw.Draw(c.im)
  if 'smugglers' in on: im=F('p:smugglers');bx,by=GX+88,687;put(c,im,bx,by-86*im.height/im.width,bx+86,by)
  tw=lambda y:62+(y-170)/(414)*18
  def place(k,x0,y1): im=F(k);put(c,im,x0,y1-im.height/3.5,x0+im.width/3.5,y1)
  HX=1.5;im=F('house_big');place('house_big',HX,588);ox=HX+13*0+.0
  # room boxes: left/right columns, two floors (screen px)
  hb=lambda q:HX+(q-3)+0
  def fill(k,x0,x1,y1,mw=.84,mh=55):
    if k=='free': plus(c,(x0+x1)/2,y1-31)
    elif k=='locked': b=G('boards');w=max(b.width/3.5,x1-x0-2);put(c,b,(x0+x1)/2-w/2,y1-62,(x0+x1)/2+w/2,y1-62+b.height/3.5);lock(c,(x0+x1)/2,y1-28)
    else: furnish(c,k,(x0+x1)/2,y1-3,(x1-x0)*mw,mh,True,'c',x1-x0);label(c,(x0+x1)/2,y1+4,k)
  for i,(col,y1) in enumerate([((26,168),574),((174,316),574),((26,168),505),((174,316),505)]): fill(st['w'][i],hb(col[0]),hb(col[1]),y1)
  LX=496;place('house_lean',LX-1,588)
  fill(st['w'][4],LX+15,LX+134,574);fill(st['w'][5],LX+12,LX+134,505)
  if st['w'][6]=='free': plus(c,LX+50,410)
  elif st['w'][6]=='locked': lock(c,LX+50,410)
  else: furnish(c,st['w'][6],LX+52,434,74,50);label(c,LX+62,440,st['w'][6])
  X0,Y1,W_=794,566,106;piece(c,'hut',X0-254*.265,456);piece(c,'hut_ripples',X0-254*.265,456)
  if st['w'][7]=='boat': c.d=ImageDraw.Draw(c.im);c.t(X0+W_/2,Y1+4,'Лодочный сарай',n=11,bg=(12,20,22))
  else: fill(st['w'][7],X0,X0+W_,Y1)
  # time rift: closed crack, or the open rift with the Yith on the ledge
  if 'yith' in on:
    for n in('rift','rift_ledge'): lay(c,n)
    im=F('p:yith');q=LAY['yith'];r=q['h']*im.width/im.height/2;put(c,im,q['cx']-r,q['feet_y']-q['h'],q['cx']+r,q['feet_y'])
  else: lay(c,'rift_crack')
  # tower: closed picture, cut picture shown floor by floor
  im1,im2=F('tower'),F('tower_cut').copy();ww=im1.width/3.5;top=589-im1.height/3.5;row=lambda i:(g-i*h-top)*3.5
  sh=im1.copy();n=len(st['t']);arr=np.array(im2).astype(float)
  for i,k in enumerate(st['t']):
    if k in ROOM:
      ya,yb=int(row(i+1))+16,int(row(i))-34;t=ROOM[k][3];half=lambda y:(tw(top+y/3.5)-10)*3.5
      for y in range(ya,yb):
        l=int(im2.width/2-half(y));r=int(im2.width/2+half(y));arr[y,l:r,:3]=np.clip(arr[y,l:r,:3]*np.array(t)*.86,0,255)
  im2=Image.fromarray(arr.astype('uint8'),'RGBA')
  opened=[i for i,k in enumerate(st['t']) if k!='locked'];hi=max(opened)+1
  y=int(row(hi));sh.paste(im2.crop((0,y,im2.width,im2.height)),(0,y))
  put(c,sh,x-ww/2,top,x+ww/2,589)
  band=im1.crop((0,int(row(4))-20,im1.width,int(row(4))+18))
  if hi==4: put(c,band,x-ww/2,top+(int(row(4))-20)/3.5,x+ww/2,top+(int(row(4))+18)/3.5)
  for i,k in enumerate(st['t']):
    yb=g-i*h-9
    if k=='locked': lock(c,x,yb-26)
    elif k=='free': plus(c,x+14,yb-24)
    else: furnish(c,k,x+tw(yb)-13,yb,98-i*3.4,50,True,'r');label(c,x,yb+4,k)
  # rooms under the ground
  for j,(u,n) in enumerate([(362,'underground_ladder'),(202,'underground_a'),(42,'underground_b')]):
    k=st['u'][j];piece(c,n,u-12,599,ROOM[k][3] if k in ROOM else None)
    if k=='free': plus(c,u+66+(10 if j==0 else 0),638)
    elif k=='locked': piece(c,'boards',u+3,608);lock(c,u+66,642)
    else: furnish(c,k,u+(76 if j==0 else 66),665,96,52,True,'c',110 if j==0 else 132);label(c,u+66,671,k)
  # visitors
  if 'nodens' in on:
   ng=F('p:nodens_envoy');q=LAY['nodens_envoy'];put(c,ng,q['x'],q['y'],q['x']+ng.width*q['h']/ng.height,q['y']+q['h']);c.d=ImageDraw.Draw(c.im)
  ui(c,title);buyers(c,on);c.r(0,690,930,H,(20,22,28));c.t(16,705,'Нажмите на комнату, чтобы посмотреть её, или на «+», чтобы построить новую.',a='lm',n=13,f=(210,214,206))
  c.im.save(name+'@2x.png');save(c,name+'.png')
screen(dict(t=['keeper','sigil_room','library','free','locked','locked'],w=['shooting_range','lamp_shed','free','locked','powder_store','free','locked','free'],u=['ritual','free','locked']),'u_day','МАЯК, день 4')
screen(dict(t=['keeper','sigil_room','library','ritual','tillinghast_lab','watch_gallery'],w=['shooting_range','powder_store','lamp_shed','observatory','keeper','library','shrine','boathouse'],u=['ritual','shrine','sigil_room']),'u_yith','МАЯК, продаём Йиту',('yith',))
screen(dict(t=['library','tillinghast_lab','shrine','observatory','sigil_room','watch_gallery'],w=['powder_store','keeper','ritual','library','lamp_shed','shooting_range','sigil_room','gun_yard'],u=['tillinghast_lab','powder_store','observatory']),'u_other','МАЯК, продаём контрабандистам и посланнику Ноденса',('smugglers','nodens'))
