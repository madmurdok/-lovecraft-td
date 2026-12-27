from PIL import Image, ImageDraw, ImageFont
import math, random
S=2; W,H=1280,720
INK=(9,18,21);D1=(16,33,37);D2=(28,58,62);D3=(44,88,90);RIM=(138,240,220);AMB=(255,179,71)
WARM=(201,154,96);WARMD=(140,98,60);WOOD=(92,62,40);STONE=(62,76,76);ROCK=(52,60,58);ROCKD=(33,41,41)
SEA=(38,82,96);SEAD=(24,56,70)
F=lambda n:ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial.ttf',n*S)
class C:
  def __init__(s):
    s.im=Image.new('RGB',(W*S,H*S));s.d=ImageDraw.Draw(s.im)
  def p(s,pts,f,o=None,w=2):
    q=[(x*S,y*S) for x,y in pts]; s.d.polygon(q,fill=f)
    if o: s.d.line(q+[q[0]],fill=o,width=int(w*S),joint='curve')
  def r(s,x0,y0,x1,y1,f,o=None,w=2): s.p([(x0,y0),(x1,y0),(x1,y1),(x0,y1)],f,o,w)
  def l(s,pts,f,w=2): s.d.line([(x*S,y*S) for x,y in pts],fill=f,width=int(w*S),joint='curve')
  def e(s,x0,y0,x1,y1,f=None,o=None,w=2): s.d.ellipse([x0*S,y0*S,x1*S,y1*S],fill=f,outline=o,width=int(w*S))
  def t(s,x,y,txt,f=(235,238,230),n=13,a='mm',bg=None):
    ft=F(n)
    if bg:
      b=s.d.textbbox((x*S,y*S),txt,font=ft,anchor=a); s.d.rectangle([b[0]-10,b[1]-6,b[2]+10,b[3]+6],fill=bg)
    s.d.text((x*S,y*S),txt,font=ft,fill=f,anchor=a)
  def sky(s,h=560):
    for y in range(h*S):
      k=y/(h*S); s.d.line([(0,y),(W*S,y)],fill=tuple(int(a+(b-a)*k) for a,b in zip((112,138,140),(196,204,188))))
    for i,(x,y,w) in enumerate([(60,120,260),(520,80,330),(300,200,240),(700,230,240)]): s.e(x,y,x+w,y+26,(150,170,168))
def man(c,x,y,h=30,col=D1,gun=False):
  c.e(x-h*.13,y-h,x+h*.13,y-h*.74,col); c.p([(x-h*.2,y-h*.74),(x+h*.2,y-h*.74),(x+h*.24,y),(x-h*.24,y)],col)
  c.l([(x-h*.2,y-h*.72),(x-h*.24,y)],AMB,1)
  if gun: c.l([(x+h*.1,y-h*.35),(x+h*.7,y-h*.95)],INK,2)
# hero objects, drawn in a box of height h standing at (x,y) centre-bottom
def hero(c,k,x,y,h):
  u=h/60
  P=lambda pts,f,o=INK:c.p([(x+a*u,y-b*u) for a,b in pts],f,o,1.4)
  E=lambda a,b,r,f=None,o=INK,w=1.5:c.e(x+(a-r)*u,y-(b+r)*u,x+(a+r)*u,y-(b-r)*u,f,o,w)
  L=lambda pts,f=INK,w=2:c.l([(x+a*u,y-b*u) for a,b in pts],f,w)
  if k=='keeper':
    P([(-50,0),(-50,34),(-46,34),(-46,20),(-8,20),(-8,34),(-4,34),(-4,0)],WOOD);P([(-46,20),(-46,26),(-8,26),(-8,20)],(150,60,50))
    P([(14,0),(14,26),(38,26),(38,0)],INK);P([(18,6),(18,18),(34,18),(34,6)],AMB);P([(23,26),(23,60),(30,60),(30,26)],INK)
  if k=='library':
    P([(-52,0),(-52,56),(52,56),(52,0)],WOOD)
    rnd=random.Random(3)
    for r in range(3):
      a=-48
      while a<46:
        w=rnd.choice([5,6,7]);P([(a,3+r*18),(a,3+r*18+rnd.choice([11,13,14])),(a+w,16+r*18),(a+w,3+r*18)],rnd.choice([(128,50,44),(60,96,84),(170,130,70),(70,64,96)]));a+=w
  if k=='sigil':
    E(0,32,27,(26,58,52),(110,235,180),3)
    pts=[(23*math.sin(i*4*math.pi/5),32+23*math.cos(i*4*math.pi/5)) for i in range(6)];L(pts,(130,255,200),2.4);E(0,32,5,(200,255,220))
  if k=='ritual':
    c.e(x-46*u,y-14*u,x+46*u,y+4*u,(70,24,40),(220,60,70),2)
    for a in(-44,-22,22,44): P([(a-3,2),(a-3,20),(a+3,20),(a+3,2)],(225,214,180));E(a,25,3.5,AMB,None)
    P([(-13,4),(-10,46),(0,58),(10,46),(13,4)],(96,28,44))
  if k=='lab':
    for a in(-28,28):
      P([(a-10,0),(a-7,12),(a+7,12),(a+10,0)],INK);P([(a-4,12),(a-4,44),(a+4,44),(a+4,12)],(176,104,52));E(a,49,7,(190,200,196))
    L([(-22,50),(-10,56),(-4,44),(6,55),(22,50)],(214,130,255),3)
  if k=='watch':
    P([(-24,18),(-24,58),(24,58),(24,18)],(196,214,206));L([(0,18),(0,58)]);L([(-24,38),(24,38)]);man(c,x-34*u,y,44*u,D1,True)
  if k=='observ':
    P([(-18,0),(-2,26),(2,26),(18,0),(12,0),(0,20),(-12,0)],WOOD);P([(-30,18),(-26,10),(34,44),(28,56)],(190,140,60));P([(28,58),(36,43),(42,46),(34,62)],(120,84,40))
  if k=='lamp':
    P([(-12,0),(-6,16),(6,16),(12,0)],INK);E(0,36,21,(60,72,74));E(5,36,15,(255,224,150))
  if k=='boat':
    P([(-54,26),(-40,8),(38,8),(56,30)],(140,84,50));L([(-52,22),(52,25)],AMB,1.5);L([(-30,60),(34,34)],INK,2.4);P([(34,30),(46,30),(36,40)],(200,208,204))
  if k=='range':
    for r,f in((24,(226,214,184)),(16,(168,44,44)),(8,(226,214,184)),(3,(168,44,44))):E(12,32,r,f)
    L([(4,10),(-2,0)],WOOD,3);L([(20,10),(26,0)],WOOD,3);man(c,x-36*u,y,40*u,D1,True)
  if k=='powder':
    for a,b in((-26,0),(0,0),(26,0),(-13,25),(13,25)):
      P([(a-11,b),(a-13,b+12),(a-11,b+24),(a+11,b+24),(a+13,b+12),(a+11,b)],(124,62,44));L([(a-12,b+7),(a+12,b+7)],INK,1.4);L([(a-12,b+18),(a+12,b+18)],INK,1.4)
  if k=='gun':
    P([(-22,20),(-26,34),(44,58),(48,48)],(52,64,70));E(-14,14,14,(92,62,40));E(-14,14,4,INK);P([(-6,4),(28,4),(22,16),(0,18)],WOOD)
  if k=='shrine':
    P([(-26,0),(-26,10),(26,10),(26,0)],STONE);P([(-15,10),(-17,42),(0,60),(17,42),(15,10)],(96,112,108));E(0,34,8,(110,235,180),None)
    for a in(-22,22):P([(a-2,10),(a-2,22),(a+2,22),(a+2,10)],(225,214,180));E(a,26,3,AMB,None)
TINT=dict(keeper=(196,140,86),library=(170,122,84),sigil=(74,118,106),ritual=(120,62,72),lab=(108,88,132),watch=(150,166,156),observ=(84,100,134),lamp=(196,160,92),boat=(120,142,140),range=(168,150,110),powder=(158,108,82),gun=(126,140,142),shrine=(96,128,116))
NAME=dict(keeper='Смотритель',library='Библиотека',sigil='Зал знака',ritual='Ритуальный зал',lab='Лаборатория',watch='Дозор',observ='Обсерватория',lamp='Ламповая',boat='Лодочный',range='Тир',powder='Порох',gun='Батарея',shrine='Святилище')
def room(c,k,x0,y0,x1,y1,name=True,hs=.86,crew=0):
  if k=='free':
    c.r(x0,y0,x1,y1,(74,88,87));
    for yy in range(int(y0)+12,int(y1),14): c.l([(x0,yy),(x1,yy)],(62,76,75),1)
    m=(x0+x1)/2;n=(y0+y1)/2
    c.l([(m-10,n),(m+10,n)],(240,236,214),3);c.l([(m,n-10),(m,n+10)],(240,236,214),3);return
  if k=='locked':
    c.r(x0,y0,x1,y1,INK)
    for i in range(3):
      yy=y0+(y1-y0)*(i+.3)/3; c.p([(x0,yy-5),(x1,yy-8+i*3),(x1,yy+3+i*3),(x0,yy+7)],WOOD,INK,1)
    m=(x0+x1)/2;n=(y0+y1)/2;c.r(m-8,n-2,m+8,n+11,(176,140,64),INK,1.5);c.d.arc([(m-6)*S,(n-13)*S,(m+6)*S,(n+3)*S],180,360,fill=(176,140,64),width=3*S);return
  t=TINT[k];c.r(x0,y0,x1,y1,t);c.r(x0,y1-5,x1,y1,WOOD)
  c.r(x0,y0,x0+(x1-x0)*.1,y1-5,tuple(int(v*.75) for v in t))
  b=16 if name else 0; hh=(y1-y0-5)*hs
  hh=min(hh,(x1-x0)/1.95)
  hero(c,k,(x0+x1)/2,y1-5,hh)
  if name: c.t((x0+x1)/2,y1+1,NAME[k],n=11,bg=(12,20,22))
def stair(c,x,y0,y1,w=26,turns=None):
  c.r(x-w/2-2,y0,x+w/2+2,y1,(22,42,45)); n=int((y1-y0)/5)
  for i in range(n):
    a=i*.42; yy=y1-3-i*5; z=math.cos(a)*w/2
    f=(176,150,104) if math.sin(a)>0 else (96,84,64); c.l([(x,yy),(x+z,yy)],f,2.6)
  c.l([(x,y0),(x,y1)],(200,176,124),2)
def cap(c,x,y,w):  # lantern on top, y = base
  c.r(x-w*.62,y-10,x+w*.62,y,D1,INK);c.l([(x-w*.62,y-26),(x+w*.62,y-26)],RIM,1.5)
  for i in range(9): c.l([(x-w*.62+i*w*1.24/8,y-26),(x-w*.62+i*w*1.24/8,y-10)],D3,1.3)
  c.r(x-w*.34,y-54,x+w*.34,y-10,(150,176,170),INK)
  for i in(-1,0,1):c.l([(x+i*w*.17,y-54),(x+i*w*.17,y-10)],INK,2)
  c.p([(x-w*.46,y-54),(x,y-92),(x+w*.46,y-54)],D2,INK);c.p([(x,y-92),(x+w*.46,y-54),(x+w*.12,y-54)],D1);c.l([(x-w*.46,y-54),(x,y-92)],RIM,2)
def shed(c,k,x0,y1,w,h,roof=1,stilts=0,ground=None):
  if stilts:
    for xx in(x0+8,x0+w/2,x0+w-8): c.l([(xx,y1),(xx,y1+stilts)],WOOD,4)
  c.r(x0-5,y1-h,x0+w+5,y1+5,D1,INK);room(c,k,x0,y1-h,x0+w,y1)
  rp=[(x0-12,y1-h),(x0+w/2,y1-h-24),(x0+w+12,y1-h)] if roof==1 else [(x0-10,y1-h-(20 if roof==2 else 4)),(x0+w+10,y1-h-(4 if roof==2 else 20)),(x0+w+10,y1-h+2),(x0-10,y1-h+2)]
  c.p(rp,D2,INK); c.l(rp[:2],RIM,2)
def boat(c,x,y,k=1):
  c.p([(x-34*k,y-10*k),(x+36*k,y-13*k),(x+24*k,y+4*k),(x-24*k,y+4*k)],(70,44,30),INK);c.l([(x+4*k,y-10*k),(x+4*k,y-62*k)],INK,3);c.p([(x+7*k,y-60*k),(x+34*k,y-20*k),(x+7*k,y-18*k)],(206,196,164),INK)
  man(c,x-14*k,y-7*k,26*k)
def yith(c,x,y,h=70):
  c.e(x-h*.36,y-h,x+h*.36,y,(214,190,140),(250,232,180),3)
  c.p([(x-h*.2,y-h*.12),(x-h*.05,y-h*.62),(x+h*.05,y-h*.62),(x+h*.2,y-h*.12)],(120,104,82),INK)
  c.l([(x-h*.03,y-h*.6),(x-h*.18,y-h*.78)],(120,104,82),3);c.l([(x+h*.03,y-h*.6),(x+h*.17,y-h*.82)],(120,104,82),3);c.e(x-h*.07,y-h*.86,x+h*.07,y-h*.7,(120,104,82),INK)
def gaunt(c,x,y,h=36):
  c.p([(x,y-h*.7),(x-h*.9,y-h*1.15),(x-h*.55,y-h*.35),(x-h*.2,y-h*.3)],INK);c.p([(x,y-h*.7),(x+h*.9,y-h*1.15),(x+h*.55,y-h*.35),(x+h*.2,y-h*.3)],INK)
  c.p([(x-h*.16,y),(x-h*.18,y-h*.75),(x+h*.18,y-h*.75),(x+h*.16,y)],D1,INK,1);c.e(x-h*.14,y-h,x+h*.14,y-h*.7,D1);c.l([(x-h*.18,y-h*.75),(x-h*.9,y-h*1.15)],RIM,1.4)
def sea(c,x,y,y2=640):
  c.r(x,y,930,y2,SEA);c.r(x,y+34,930,y2,SEAD)
  for i in range(16):
    a=x+20+(i*97)%(930-x-60);b=y+8+(i*37)%(y2-y-16);c.l([(a,b),(a+22,b)],(92,142,150),1.5)
def ui(c,title):
  c.r(0,0,W,44,(20,22,28));c.t(16,22,'< На карту',n=14,a='lm');c.t(460,22,title,n=15,f=(226,200,130));c.t(1180,22,'Рассудок 95/95',n=13)
  c.r(930,44,W,H,(24,26,33));c.l([(930,44),(930,H)],(80,78,100),2)
  c.t(946,64,'ПОСТРОИТЬ',a='lm',n=13,f=(226,200,130))
  for i in range(6): c.r(944,82+i*52,1266,126+i*52,(38,40,52),(84,84,108),1)
  c.t(946,414,'ЛЮДИ',a='lm',n=13,f=(226,200,130))
  for i in range(4): c.r(944,432+i*52,1266,476+i*52,(32,34,44),(70,70,92),1)
def legend(c,items,y=664):
  c.r(0,640,930,H,(20,22,28))
  for i,s in enumerate(items): c.t(16,656+i*20,s,a='lm',n=13,f=(210,214,206))
def tag(c,x,y,s): c.t(x,y,s,n=11,f=(30,26,16),bg=(240,206,120))
def save(c,n): c.im.resize((W,H),Image.LANCZOS).save(n)
# ---------- A: equal cells, oriels, two-tier wings
def A():
  c=C();c.sky(600);ground=596
  sea(c,560,566)
  c.p([(0,560),(150,548),(300,566),(560,578),(640,600),(700,640),(0,640)],ROCK);c.l([(0,560),(150,548),(300,566),(560,578)],RIM,1.5)
  x=450;h=72;top=ground-6*h
  c.p([(x-112,ground),(x-86,top),(x+86,top),(x+112,ground)],D2,INK,3);c.l([(x-112,ground),(x-86,top)],RIM,3)
  R=['keeper','library','free','sigil','locked','locked']
  for i,k in enumerate(R):
    y1=ground-i*h-6;y0=y1-h+10
    if i==3:   # oriel
      c.p([(x-116,y0-6),(x-20,y0-6),(x-20,y1+8),(x-86,y1+22),(x-116,y1+8)],D1,INK);c.l([(x-116,y0-6),(x-116,y1+8)],RIM,2)
      room(c,k,x-110,y0,x+40,y1)
    else:
      room(c,k,x-(96-i*3.4),y0,x+(50 if i<3 else 42),y1)
  stair(c,x+68,top+6,ground-4,28)
  cap(c,x,top,112)
  # land wings two tiers
  shed(c,'range',170,ground-14,124,62,2);shed(c,'powder',24,ground-22,124,62,1)
  shed(c,'lamp',170,ground-122,124,62,2);c.l([(170,ground-117),(150,ground-84)],WOOD,4);c.l([(294,ground-117),(352,ground-117)],WOOD,5)
  shed(c,'free',24,ground-138,124,62,1);c.l([(148,ground-133),(170,ground-117)],WOOD,4)
  c.l([(294,ground-9),(340,ground-6)],WOOD,5)
  # sea wings
  shed(c,'boat',600,ground-34,124,62,0,44);shed(c,'gun',752,ground-34,124,62,1,60)
  shed(c,'free',600,ground-142,124,62,0,0);shed(c,'locked',752,ground-142,124,62,1,0)
  for xx in(606,718,758,870): c.l([(xx,ground-137),(xx,ground-100)],WOOD,4)
  c.l([(556,ground-29),(600,ground-29)],WOOD,5);c.l([(548,ground-137),(600,ground-137)],WOOD,5);c.l([(724,ground-137),(752,ground-137)],WOOD,5)
  boat(c,898,ground+20,.8);tag(c,880,ground+34,'контрабандисты')
  yith(c,650,330,74);tag(c,650,342,'йит в окне времени')
  gaunt(c,x+86,top-26,34);tag(c,x+150,top-58,'слуги Ноденса')
  ui(c,'А. Обжитый маяк');legend(c,['Все помещения одного размера: наверху комната выступает из башни эркером, крылья стоят в два яруса с мостками.','Одна картинка комнаты подходит к любому месту. Скупщики приходят каждый со своей стороны: море, окно в воздухе, галерея.']);save(c,'A.png')
# ---------- B: torn breach
def B():
  c=C();c.sky(600);ground=596;sea(c,600,572)
  c.p([(0,556),(200,560),(420,574),(620,590),(690,640),(0,640)],ROCK);c.l([(0,556),(200,560),(420,574)],RIM,1.5)
  x=460;h=74;top=ground-6*h
  f=lambda y:86+(y-top)/(ground-top)*44
  c.p([(x-f(ground),ground),(x-f(top),top),(x+f(top),top),(x+f(ground),ground)],D3,INK,3)
  c.p([(x+f(top)*.3,top),(x+f(top),top),(x+f(ground),ground),(x+f(ground)*.3,ground)],D2);c.l([(x-f(ground),ground),(x-f(top),top)],RIM,3)
  rn=random.Random(5)
  for j in range(1,27):
    yy=top+j*17;o=(j%2)*20
    for q in range(-6,7):
      xx=x+q*40+o
      if abs(xx-x)<f(yy)-6:c.l([(xx,yy-17),(xx,yy)],D2,1.2)
    c.l([(x-f(yy)+4,yy),(x+f(yy)-4,yy)],D2,1.2)
  def bite(x0,y0,x1,y1,k):
    def edge(a,b,n,j): return [(a[0]+(b[0]-a[0])*i/n+rn.uniform(-j,j),a[1]+(b[1]-a[1])*i/n+rn.uniform(-j,j)) for i in range(n)]
    P=edge((x0,y0),(x1,y0),9,5)+edge((x1,y0),(x1,y1),5,5)+edge((x1,y1),(x0,y1),9,3)+edge((x0,y1),(x0,y0),5,5)
    m=Image.new('L',c.im.size,0);md=ImageDraw.Draw(m);md.polygon([(a*S,b*S) for a,b in P],fill=255)
    t=C();t.im=c.im.copy();t.d=ImageDraw.Draw(t.im)
    room(t,k,x0-6,y0-6,x1+6,y1-2,False,.8)
    c.im.paste(t.im,(0,0),m);c.d=ImageDraw.Draw(c.im)
    c.l(P+[P[0]],INK,5);c.l(P[-6:]+[P[0]]+P[:6],RIM,1.5)
    if k not in('free','locked'):c.t((x0+x1)/2,y1-1,NAME[k],n=11,bg=(12,20,22))
  R=['keeper','ritual','lab','free','observ',None]
  for i,k in enumerate(R):
    y1=ground-i*h-8;y0=y1-h+16
    sx=x+62-i*3
    c.r(sx-13,y0+4,sx+15,y1-2,INK);stair(c,sx+1,y0+6,y1-4,20)
    if k is None:
      c.r(x-34,y0+8,x+6,y1-4,WOOD,INK);c.l([(x-14,y0+8),(x-14,y1-4)],INK,2);c.r(x-20,y0+24,x-8,y0+34,(176,140,64),INK,1);continue
    if k=='free': bite(x-62,y0+6,x+22,y1-2,k)
    else: bite(x-86+i*1.5,y0,x+44-i*2,y1,k)
  cap(c,x,top,112)
  # wings: closed houses with breaches
  def house(x0,y,w,hh,k,st=0):
    if st:
      for xx in(x0+10,x0+w-10):c.l([(xx,y),(xx,y+st)],WOOD,5)
    c.r(x0,y-hh,x0+w,y,D3,INK);c.p([(x0-12,y-hh),(x0+w/2,y-hh-38),(x0+w+12,y-hh)],D1,INK);c.l([(x0-12,y-hh),(x0+w/2,y-hh-38)],RIM,2)
    if k=='locked': c.r(x0+w/2-15,y-44,x0+w/2+15,y,WOOD,INK);c.r(x0+w/2-6,y-26,x0+w/2+6,y-16,(176,140,64),INK,1)
    else: bite(x0+12,y-hh+12,x0+w-12,y-6,k)
  house(180,578,140,84,'library');house(22,566,136,84,'free')
  house(630,574,140,84,'boat',40);house(800,574,118,84,'locked',50)
  c.l([(320,578),(336,584)],WOOD,5);c.l([(590,578),(630,574)],WOOD,6)
  boat(c,700,628,.62);tag(c,800,630,'контрабандисты')
  yith(c,250,420,76);tag(c,250,432,'йит в окне времени');gaunt(c,x-88,top-26,34);tag(c,x-160,top-60,'слуги Ноденса')
  ui(c,'Б. Рваный пролом');legend(c,['Маяк целый снаружи, стена проломлена там, где есть комната: широкий пролом = построено, узкий = свободно, целая стена = закрыто.','Рваный край прячет стыки, поэтому одна картинка комнаты ложится в любой пролом.']);save(c,'B.png')
# ---------- V: down into the rock
def V():
  c=C();c.sky(420);sea(c,640,372)
  c.p([(0,352),(180,344),(330,366),(620,372),(664,400),(690,470),(720,560),(800,640),(0,640)],ROCK);c.l([(0,352),(180,344),(330,366),(620,372)],RIM,2)
  for a in range(5): c.l([(0,410+a*48),(180,400+a*50),(420,420+a*50),(690+a*18,440+a*46)],ROCKD,2)
  x=450;g=372;h=46;top=g-5*h
  c.p([(x-92,g),(x-72,top),(x+72,top),(x+92,g)],D2,INK,3);c.l([(x-92,g),(x-72,top)],RIM,3)
  R=['keeper','range','watch','free','locked']
  for i,k in enumerate(R):
    y1=g-i*h-4;room(c,k,x-(80-i*3.6),y1-h+7,x+(38-i*1.5),y1)
  # cap smaller
  cap(c,x,top,84)
  def cave(k,x0,y0,x1,y1,s=1):
    rn=random.Random(int(x0+y0));m=[]
    for i in range(22):
      a=i/22*2*math.pi;ca,sa=math.cos(a),math.sin(a);q=.42
      m.append(((x0+x1)/2+(x1-x0)/2*1.1*math.copysign(abs(ca)**q,ca)+rn.uniform(-4,4),(y0+y1)/2+(y1-y0)/2*1.16*math.copysign(abs(sa)**q,sa)+rn.uniform(-4,4)))
    c.p(m,ROCKD,INK,3);room(c,k,x0,y0,x1,y1)
  stair(c,x+58,top+6,602,26)
  for y in(424,500): c.r(x+30,y+34,x+50,y+42,INK)
  cave('library',x-96,398,x+30,458);cave('sigil',x-96,478,x+30,538)
  cave('ritual',x-264,398,x-134,458);cave('free',x-264,478,x-134,538);cave('locked',28,440,150,500)
  for a,b,y in((x-134,x-96,450),(x-134,x-96,530),(150,x-264,486)): c.l([(a,y),(b,y)],INK,9)
  # surface wings
  shed(c,'powder',206,352,112,52,2);shed(c,'lamp',60,340,112,52,1);shed(c,'boat',650,366,112,52,0,30);shed(c,'gun',796,366,112,52,1,40)
  c.l([(318,357),(360,366)],WOOD,5);c.l([(540,368),(650,368)],WOOD,5)
  # sea cave
  P=[(520,560),(560,520),(660,500),(760,512),(800,560),(930,566),(930,640),(330,640),(350,590),(430,566)];c.p(P,(20,34,38),INK,3)
  c.r(560,606,930,640,(30,84,92));c.p([(330,640),(350,604),(560,604),(590,640)],STONE,INK)
  boat(c,700,612,.8);tag(c,700,630,'контрабандисты');c.e(470,560,570,612,(70,110,112));yith(c,410,608,62);tag(c,410,620,'йит');gaunt(c,520,604,34);tag(c,520,620,'слуги Ноденса')
  ui(c,'В. Маяк и бездна');legend(c,['Маяк уходит вниз, в скалу: наверху обычные комнаты, внизу оккультные, на дне морской грот.','Все скупщики ждут в гроте. Мест для комнат больше всего, но башня мельче: этажи в полтора раза ниже, чем в А.']);save(c,'V.png')
if __name__=="__main__": A();B();V()
