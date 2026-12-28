"""Cuts the room pictures into separate items -> fixed/<room>__<item>.png + room_items.json (place in the whole picture).
Hidden edges are completed by hand. usage: python split_props.py"""
import json
import numpy as np
from PIL import Image,ImageDraw
INK=(9,13,16,255);S=4
def src(k):
  a=Image.open(f'trace/{k}/src.png' if k in('keeper','library') else f'fixed/{k}.png').convert('RGBA');return a.crop(a.getbbox())
def mask(size,polys):
  m=Image.new('L',(size[0]*S,size[1]*S));d=ImageDraw.Draw(m)
  for p in polys: d.polygon([(x*S,y*S) for x,y in p],fill=255)
  return m.resize(size,Image.LANCZOS)
def cut(a,*polys,neg=False):
  m=np.asarray(mask(a.size,polys)).astype(int);m=255-m if neg else m;o=np.array(a);o[...,3]=o[...,3]*m//255;return Image.fromarray(o)
def under(a,b): o=b.copy();o.alpha_composite(a);return o
def paint(a,f):
  L=Image.new('RGBA',(a.width*S,a.height*S));f(ImageDraw.Draw(L),lambda p:[(x*S,y*S) for x,y in p]);return L.resize(a.size,Image.LANCZOS)
def poly(d,Q,p,c,w=3): d.polygon(Q(p),fill=c+(255,));d.line(Q(p+[p[0]]),fill=INK,width=int(w*S),joint='curve')
R=lambda x0,y0,x1,y1:[(x0,y0),(x1,y0),(x1,y1),(x0,y1)]
out={}
def big(i):  # only the largest connected piece
  from scipy import ndimage as nd
  A=np.array(i);l,c=nd.label(A[...,3]>40);s=nd.sum(np.ones(l.shape),l,range(1,c+1));A[~nd.binary_dilation(l==int(np.argmax(s))+1,iterations=2)]=0;return Image.fromarray(A)
def save(k,main,**items):
  W=src(k);out[k]=dict(size=W.size,main=main,items=[])
  for n,i in items.items():
    A=np.array(i);A[A[...,3]<12]=0
    from scipy import ndimage as nd   # drop crumbs
    l,c=nd.label(A[...,3]>60);s=nd.sum(np.ones(l.shape),l,range(1,c+1));bad=np.isin(l,[j+1 for j,v in enumerate(s) if v<60]);A[nd.binary_dilation(bad,iterations=2)&~np.isin(l,[j+1 for j,v in enumerate(s) if v>=60])]=0
    i=Image.fromarray(A);b=i.getbbox();i.crop(b).save(f'fixed/{k}__{n}.png');out[k]['items'].append(dict(name=n,box=b));print(k,n,b)
# ---- observatory: only the floor shadow joins them
a=src('observatory');save('observatory','orrery',
  orrery=big(cut(a,[(0,0),(435,0),(435,160),(413,176),(411,200),(407,240),(397,300),(390,340),(390,480),(366,500),(362,540),(330,553),(250,559),(100,556),(0,540)])),
  globe=big(cut(a,[(811,0),(436,0),(436,160),(411,200),(407,240),(397,300),(390,340),(392,440),(440,500),(439,534),(468,547),(550,552),(632,547),(661,534),(663,500),(811,440)])))
# ---- gallery
a=src('watch_gallery');line=[(228,0),(226,480),(190,578),(176,612),(176,658)]
fl=cut(a,[(0,0)]+line+[(0,658)]);fl=under(fl,paint(a,lambda d,Q:poly(d,Q,[(170,574),(203,577),(206,582),(204,596),(170,604)],(78,28,20))))
save('watch_gallery','binoculars',flags=fl,binoculars=big(cut(a,line+[(545,658),(545,600),(500,430),(500,290),(660,250),(660,0)])),map=big(cut(a,[(660,250),(500,290),(500,400),(545,420),(515,658),(861,658),(861,250)])))
# ---- range
a=src('shooting_range');save('shooting_range','target',target=cut(a,R(0,0,397,643)),rack=cut(a,R(397,0,785,643)))
# ---- keeper: bed gets its right end back
a=src('keeper');st=[(388,0),(388,20),(404,32),(404,58),(409,62),(409,245),(398,250),(398,266),(348,266),(330,282),(332,290),(346,295),(346,430),(338,452),(338,470),(328,505),(523,505),(523,0)]
bed=cut(a,st,neg=True);ext=cut(a,R(284,292,342,410));sh=Image.new('RGBA',a.size);sh.paste(ext.crop((284,285,346,415)),(345,280));bed=under(bed,sh)
bp=Image.new('RGBA',a.size);bp.paste(a.crop((318,238,344,264)),(318,272));bed=under(bed,bp);post=a.crop((40,66,70,500));o=Image.new('RGBA',a.size);o.paste(post,(392,52));bed.alpha_composite(o)
stove=np.array(cut(a,st));z=(stove[...,:3].min(-1)>225);z[:440]=0;stove[z]=0
bed=cut(bed,R(417,0,523,505),neg=True)
save('keeper','bunk',bunk=bed,stove=Image.fromarray(stove))
# ---- library: bottom board and side of the bookcase
a=src('library');ped=[(388,150),(388,316),(361,316),(361,339),(390,343),(390,520),(402,532),(318,523),(262,547),(262,566),(228,572),(225,590),(213,600),(213,659),(744,659),(744,150)]
case=cut(a,ped,neg=True);fix=Image.new('RGBA',a.size);fix.paste(a.crop((354,344,374,372)),(354,314));case=under(case,fix)
b=paint(a,lambda d,Q:(poly(d,Q,[(200,556),(382,532),(378,577),(200,600)],(56,28,18)),poly(d,Q,[(200,541),(376,518),(386,523),(383,534),(200,558)],(96,50,28)),d.line(Q([(204,570),(376,546)]),fill=(92,48,28,255),width=2*S)))
case=under(case,b);save('library','bookcase',bookcase=case,pedestal=cut(a,ped))
# ---- laboratory
a=src('tillinghast_lab')
save('tillinghast_lab','resonator',resonator=cut(a,[(0,0),(290,0),(290,200),(268,212),(268,238),(263,243),(265,326),(264,338),(238,346),(238,535),(262,566),(262,602),(232,620),(206,630),(206,648),(0,648)]),
 box=under(cut(a,[(288,345),(298,328),(303,322),(303,255),(368,255),(374,318),(420,322),(434,340),(434,548),(452,565),(464,590),(464,606),(328,634),(300,625),(290,604)]),paint(a,lambda d,Q:d.line(Q([(300,328),(289,346),(291,604)]),fill=INK,width=5*S))))
# ---- powder: the third keg is a copy of the left one, behind
a=src('powder_store');lk=R(0,222,238,536);k3=Image.new('RGBA',a.size);hf=cut(a,lk).crop((0,222,118,536));k3.paste(hf,(178,218));k3.paste(hf.transpose(Image.FLIP_LEFT_RIGHT),(296,218))
tb=cut(a,R(150,0,308,273),R(300,0,392,226),lk);fl=Image.new('RGBA',a.size);fl.paste(a.crop((148,220,236,274)).transpose(Image.FLIP_LEFT_RIGHT),(305,220));kegs=under(under(tb,fl),k3)
crate=cut(a,[(290,340),(328,324),(312,276),(330,260),(326,233),(340,233),(352,252),(366,266),(392,300),(394,277),(411,262),(403,240),(416,238),(430,256),(430,196),(442,162),(474,162),(482,196),(515,176),(552,178),(556,206),(580,204),(612,204),(626,238),(600,328),(632,332),(626,502),(466,578),(290,500)])
save('powder_store','kegs',kegs=kegs,crate=crate)
# ---- lamp: the lower edge of the lens is the upper one mirrored
a=src('lamp_shed');L=cut(a,[(60,384),(196,384),(196,581),(0,581),(0,384)],[(452,440),(500,415),(535,415),(535,0),(916,0),(916,581),(452,581)],[(398,508),(425,488),(454,470),(454,504),(410,522)],[(190,488),(222,488),(222,514),(190,522)],neg=True)
fl=a.transpose(Image.FLIP_TOP_BOTTOM);m=Image.new('RGBA',a.size);m.paste(fl,(0,530-a.height));m=cut(m,[(90,383),(197,383),(197,480),(90,480)],[(451,404),(500,404),(500,470),(451,470)]);L=cut(under(L,m),R(441,530,460,581),neg=True)
sh=np.array(cut(a,[(535,0),(535,415),(500,415),(452,440),(452,578),(850,578),(850,0)]))
save('lamp_shed','lens',can=cut(a,[(64,395),(100,390),(160,390),(193,395),(193,570),(180,578),(80,578),(64,570)]),lens=L,shelf=Image.fromarray(sh))
json.dump(out,open('room_items.json','w'),indent=1)
