"""Extra materials for parts where two colours shared one hue band (goes first in spec.json)."""
import json
L=[26,42,62,88,120,160,205]
def add(k,ms):
  s=json.load(open(f'{k}/spec.json'));s['materials']=[m for m in s['materials'] if not m['name'].startswith('x_')]
  s['materials']=[dict(name='x_'+n,hue=h,sat=sa,min_v=26,levels=L,color=None,min_area=8,**kw) for n,h,sa,kw in ms]+s['materials'];json.dump(s,open(f'{k}/spec.json','w'),indent=1)
add('yith',[('trumpet',[340,20],[.58,1],dict(box=[0,0,250,170])),('globe',[20,75],[.3,1],dict(box=[330,50,520,340]))])
add('dynamiter',[('cap',[0,360],[0,.5],dict(poly=[[150,-5],[345,-5],[345,72],[314,94],[278,78],[253,64],[195,78],[150,62]])),('trousers',[0,360],[0,.5],dict(box=[150,650,400,770])),('shirt',[28,62],[.62,1],{}),('dynamite',[345,15],[.6,1],{})])
add('watch_gallery',[('map',[30,80],[0,1],dict(box=[500,225,861,440])),('mapsea',[80,235],[.05,1],dict(box=[500,225,861,440]))])
