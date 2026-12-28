import json,sys
import numpy as np
from PIL import Image
for k in sys.argv[1:]:
  s=json.load(open(f'{k}/spec.json'));im=Image.open(f'{k}/src.png');w,h=im.size;a=np.array(im)[...,3]>200
  cw=s['canvas'][0];ch=s['canvas'][1]
  while a.sum()>.46*cw*ch and cw<2048: cw+=64
  ys,xs=np.where(a);i=((xs-w/2)**2+(ys-h*.7)**2)
  from scipy import ndimage as nd
  e=nd.binary_erosion(a,iterations=8);ys,xs=np.where(e);i=((xs-w/2)**2+(ys-h*.7)**2).argmin()
  s['canvas']=[cw,ch];s['anchor']=[cw//2,ch-32];s['game']['canvas']=[cw//2,ch//2];s['parts'][0]['pivot']=[int(xs[i]),int(ys[i])]
  json.dump(s,open(f'{k}/spec.json','w'),indent=1);print(k,s['canvas'],s['parts'][0]['pivot'])
