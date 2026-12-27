import json,numpy as np,os,shutil
from PIL import Image,ImageDraw
def go(k,poly,f,add,teal=False):
  if not os.path.exists(f'{k}/src0.png'): shutil.copy(f'{k}/src.png',f'{k}/src0.png')
  im=Image.open(f'{k}/src0.png');A=np.array(im).astype(float);m=Image.new('L',im.size,0);ImageDraw.Draw(m).polygon(poly,fill=255);m=np.array(m)>0
  rgb=A[...,:3];mx=rgb.max(-1);z=m&(mx>22);rgb[z]=rgb[z]*f+np.array(add)*(np.clip((mx[z]-22)/20,0,1))[:,None]
  A[...,:3]=np.clip(rgb,0,235);Image.fromarray(A.astype('uint8')).save(f'{k}/src.png')
  s=json.load(open(f'{k}/spec.json'))
  for t in s['materials']:
    if t['name']=='teal': t['min_v']=12;t['levels']=[12]+[l for l in t['levels'] if l>12]
  json.dump(s,open(f'{k}/spec.json','w'),indent=1)
go('wing_land',[(100,330),(350,95),(602,330),(602,592),(100,592)],1.75,(20,14,8))
go('wing_sea',[(254,217),(654,217),(654,492),(254,492)],1.6,(18,13,8))
go('ritual',[(0,0),(700,0),(700,410),(0,410)],1.0,(0,0,0))
im=Image.open('ritual/src0.png');A=np.array(im).astype(float);r=A[...,:3];mx=r.max(-1);z=(np.arange(im.height)[:,None]>120)&(mx>20)&((mx-r.min(-1))<40)&(mx<120)
r[z]=r[z]*1.7+np.array((14,20,24));A[...,:3]=np.clip(r,0,255);Image.fromarray(A.astype('uint8')).save('ritual/src.png')
