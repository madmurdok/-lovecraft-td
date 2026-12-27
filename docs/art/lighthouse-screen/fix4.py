"""Fixes after the S8 check: four Yith trumpets, gun chain up to the ceiling. Reads fixed/, run once on the originals."""
from PIL import Image,ImageDraw
INK=(9,13,16,255);S=4
def big(im): return im.resize((im.width*S,im.height*S),Image.LANCZOS)
y=Image.open('fixed/yith.png').convert('RGBA');bb=y.getbbox();b=big(y);d=ImageDraw.Draw(b)
Z=lambda p:[((bb[0]+40+a*.4904)*S,(bb[1]+10+c*.4904)*S) for a,c in p]
d.polygon(Z([(106,128),(122,106),(146,88),(168,78),(176,94),(190,112),(204,130),(200,140),(180,140),(160,150),(146,168),(143,196),(134,206),(120,196),(112,176),(112,146)]),fill=(128,18,36,255))
d.polygon(Z([(112,126),(128,108),(150,94),(166,88),(170,100),(150,108),(132,122),(120,140)]),fill=(176,34,52,255))
for q in([(168,96),(172,118),(168,142)],[(150,104),(156,124),(154,148)],[(132,118),(142,140),(143,166)],[(118,140),(130,160),(138,186)]): d.line(Z(q),fill=INK,width=int(1.6*S),joint='curve')
b.resize(y.size,Image.LANCZOS).save('fixed/yith.png')
g=Image.open('fixed/gun_yard.png').convert('RGBA');g=g.crop(g.getbbox());N=104;o=Image.new('RGBA',(g.width,g.height+N));b=Image.new('RGBA',(o.width*S,o.height*S));d=ImageDraw.Draw(b);cx=314
for i,cy in enumerate((N-2,N-27,N-52,N-77,N-102)):
  w,h=(12.5,18) if i%2 else (5,17)
  def ring(e,c,wd): d.ellipse([(cx-w-e)*S,(cy-h-e)*S,(cx+w+e)*S,(cy+h+e)*S],outline=c,width=int(wd*S))
  if i%2: ring(0,INK,9);ring(-2.4,(142,76,30,255),4.4);d.arc([(cx-w+2.4)*S,(cy-h+2.4)*S,(cx+w-2.4)*S,(cy+h-2.4)*S],150,280,fill=(196,116,50,255),width=int(2*S))
  else: d.rounded_rectangle([(cx-w)*S,(cy-h)*S,(cx+w)*S,(cy+h)*S],5*S,fill=(142,76,30,255),outline=INK,width=int(2.6*S))
o=b.resize(o.size,Image.LANCZOS);o.alpha_composite(g,(0,N));o.save('fixed/gun_yard.png')
