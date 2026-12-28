"""Pictures for the game: every traced figure and layer cropped to its content -> export/<name>.png, manifest.json, screen.json.
manifest.json: size and, for figures, anchor = bottom centre (the feet), in picture px.
screen.json (screen px, 1280x720): scenery in draw order with places, slots (kind, fill order, marks), furniture rules, the tower rule, rooms (person, tint, height rule, glow). Check: python export.py check"""
import json,os,shutil,sys
from PIL import Image
OLD={'wing_land','wing_sea'}  # sources of the hut, not shipped
LAY=json.load(open('layers/layout.json'))
K=3.5;M={};crop={}
def out(n,p,kind):
  i=Image.open(p).convert('RGBA');b=i.getbbox();crop[n]=(b,i.size);i=i.crop(b);i.save(f'export/{n}.png');M[n]=dict(kind=kind,size=i.size)
  if kind=='figure': M[n]['anchor']=[i.width/2,i.height]
SHIP=['sky','sea','cliff','hut','hut_ripples','underground_ladder','underground_a','underground_b','boards','lock','plus','rift','rift_ledge','rift_crack']
# LT-226 S15: what mocks/final11.py knows beyond the slot numbers, as data (design note LT-226 §3.6).
# rooms: keyed by game room id; 'kit' = the kit's room name (pictures trace/<kit>/, room_items.json key).
# whole_h: height of the whole picture: 'slot' = the slot's h, 'cap' = min(slot h, h), 'fixed' = h.
# person: 'beside' = right of the whole picture (gap) / at the end of the item row, height h (x min(slot h,55)/50 beside a whole picture);
#   'beside_scaled' = scaled like the room's items / its whole picture, overlapping it by `overlap` art px; 'behind' = `dx` art px from the
#   whole picture's left, top at `stack` art px above the floor (the pair is `stack` tall). drop = screen px below the floor line.
GAME={'keeper':'keepers_quarters','ritual':'ritual_chamber'}
ROOMS={}
for k,t in(('keeper',(1.16,.96,.74)),('library',(1,.98,.82)),('ritual',(1.08,.66,.70)),('sigil_room',(.86,.84,1.02)),('watch_gallery',(.84,.92,1.06)),
    ('tillinghast_lab',(.92,.80,.94)),('shooting_range',(1,.92,.78)),('shrine',(.82,.94,.84)),('powder_store',(1,.84,.72)),('lamp_shed',(1,.94,.74)),
    ('observatory',(.76,.82,1.06)),('boathouse',(1,1,1)),('gun_yard',(1,1,1))):
  ROOMS[GAME.get(k,k)]=dict(kit=k,tint=list(t),whole_h=dict(rule='cap',h=50))
for k in('keepers_quarters','library','ritual_chamber'): ROOMS[k]['whole_h']=dict(rule='slot')
ROOMS['boathouse']['whole_h']=dict(rule='cap',h=56);ROOMS['gun_yard']['whole_h']=dict(rule='fixed',h=63)
ROOMS['keepers_quarters'].update(items_h=55,person=dict(picture='keeper_man',place='beside_scaled',overlap=6,drop=.6,whole_drop=.5))
ROOMS['ritual_chamber']['person']=dict(picture='ritual_man',place='behind',dx=128,stack=582)
for g,p,h in(('powder_store','dynamiter',44),('boathouse','harpooner',47),('gun_yard','gunner',45)): ROOMS[g]['person']=dict(picture=p,place='beside',h=h,gap=-4,drop=.6)
ROOMS['library']['glow']=dict(item='pedestal',x=346,y=50,whole_x=565,whole_y=262)
# tower: the closed picture whole, the cut picture over it from the floor line above the highest open floor down (y = floor1_y - step x open,
# the ground floor counted); seam: with `open` floors a band of the closed picture (rows from..to of the tower picture around that line) on top.
# tint: per built floor i (0 = ground) the cut picture's interior, rows row(i+1)+pad_top .. row(i)-pad_bottom (tower picture px,
# row(i) = (floor1_y - i x step - rect top) x 3.5), half width wall(y) - inset screen px around centre_x, wall(y) = w0 + (y - y0) / dy x dw,
# multiplied by the room's tint x factor.
TOWER=dict(centre_x=432,floor1_y=584,step=69,seams=[dict(open=4,rows=[-20,18])],tint=dict(pad_top=16,pad_bottom=34,w0=62,y0=170,dw=18,dy=414,inset=10,factor=.86))
def extras(sl,rule,full):
  """Slot kind and fill order, the marks of each slot as screen rects ([x, y, w, h] of the cropped picture), the glow shape.
  final11 places a mark by its uncropped layer canvas (top left, canvas size / 3.5; boards stretched to the room width)."""
  sz=lambda n:(crop[n][1][0]/K,crop[n][1][1]/K);r2=lambda v:[round(a,2) for a in v]
  def canvas(n,x,y,w=None): w=w or sz(n)[0];return r2(full(n,x,y,x+w,y+sz(n)[1]))
  plus=lambda x,y:canvas('plus',x-13,y-13);lock=lambda x,y:canvas('lock',x-12,y-17)
  def boards(x0,x1,y1): w=max(sz('boards')[0],x1-x0-2);return canvas('boards',(x0+x1)/2-w/2,y1-62,w)
  box={'big_1':(24.5,166.5,574),'big_2':(172.5,314.5,574),'big_3':(24.5,166.5,505),'big_4':(172.5,314.5,505),'lean_1':(511,630,574),'lean_2':(508,630,505)}
  order=dict(big_1=1,big_2=2,lean_1=3,big_3=4,big_4=5,lean_2=6,lean_attic=7)
  for s in sl:
    i=s['id']
    if i.startswith('tower'): s.update(kind='tower',order=int(i[6:]),plus=plus(446,s['floor']-24),lock=lock(432,s['floor']-26),boards=None)
    elif i in box: x0,x1,y1=box[i];s.update(kind='house',order=order[i],plus=plus((x0+x1)/2,y1-31),lock=lock((x0+x1)/2,y1-28),boards=boards(x0,x1,y1))
    elif i=='lean_attic': s.update(kind='house',order=7,plus=plus(546,410),lock=lock(546,410),boards=[513,388,70,44])
    elif i=='hut': s.update(kind='water',order=1,plus=plus(847,535),lock=None,boards=None)
    else: j=int(i[6:])-1;u=(362,202,42)[j];s.update(kind='under',order=j+1,plus=plus(u+66+(10 if j==0 else 0),638),lock=lock(u+66,642),boards=canvas('boards',u+3,608))
  rule['person_scale']=dict(cap=55,per=50,note='beside a whole picture: person height = h x min(whole picture height, cap) / per')
  rule['glow_shape']=dict(rings=12,half_w=2.55,up=1.8,down=1.425,alpha_step=7,color=[130,255,160],note='ring r = rings..1: ellipse r x half_w wide each side, r x up above, r x down below the point (screen px), alpha (rings + 1 - r) x alpha_step / 255; a point takes the alpha of the smallest ring holding it (not summed), colour blended normally')
def build():
  os.makedirs('export',exist_ok=True)
  for n in sorted(os.listdir('trace')):
    p=f'trace/{n}/figure.png'
    if n not in OLD and os.path.exists(p): out(n,p,'figure')
  for n in SHIP: out(n,f'layers/{n}.png','layer')
  def full(n,x0,y0,x1,y1): b,(w,h)=crop[n];sx,sy=(x1-x0)/w,(y1-y0)/h;return [x0+b[0]*sx,y0+b[1]*sy,(b[2]-b[0])*sx,(b[3]-b[1])*sy]   # place of the uncropped canvas -> place of the crop
  at=lambda n,x,y: full(n,x,y,x+crop[n][1][0]/K,y+crop[n][1][1]/K)
  def foot(n,x,y,w=None,h=None): W,H=M[n]['size'];s=w/W if w else h/H if h else 1/K;return [x,y-H*s,W*s,H*s]
  def mid(n,cx,y,**k): r=foot(n,0,y,**k);r[0]=cx-r[2]/2;return r
  S=[];add=lambda n,r,when='always': S.append(dict(name=n,rect=[round(v,2) for v in r],when=when))
  for n in('sky','sea','cliff'): add(n,full(n,0,44,930,690))
  add('grotto',[532,590,240,102]);add('smugglers',foot('smugglers',620,687,w=86),'smugglers called')
  add('house_big',foot('house_big',1.5,588));add('house_lean',foot('house_lean',495,588))
  hx=794-254*.265
  for n in('hut','hut_ripples'): add(n,at(n,hx,456))
  q=LAY['rift_crack'];add('rift_crack',[q[k] for k in'xywh'],'yith not called')
  for n in('rift','rift_ledge'): q=LAY[n];add(n,[q[k] for k in'xywh'],'yith called')
  q=LAY['yith'];add('yith',mid('yith',q['cx'],q['feet_y'],h=q['h']),'yith called')
  add('tower',mid('tower',432,589),'closed floors');add('tower_cut',mid('tower_cut',432,589),'open floors')
  for n,x in(('underground_ladder',350),('underground_a',190),('underground_b',30)): add(n,at(n,x,599))
  q=LAY['nodens_envoy'];add('nodens_envoy',foot('nodens_envoy',q['x'],q['y']+q['h'],h=q['h']),'messenger called')
  # slots: cx = centre of the furniture (or its right edge, align r), floor = y of the feet, w/h = largest whole picture, wide = clear width (0: tight slot)
  sl=[]
  for i in range(6): yb=584-i*69-9;sl.append(dict(id=f'tower_{i+1}',cx=round(432+62+(yb-170)/414*18-13,2),align='r',floor=yb,w=98-i*3.4,h=50,wide=0,label=[432,yb+4]))
  for n,(a,b),y in(('big_1',(26,168),574),('big_2',(174,316),574),('big_3',(26,168),505),('big_4',(174,316),505)): x=(a+b)/2-1.5;sl.append(dict(id=n,cx=x,align='c',floor=y-3,w=round(142*.84,2),h=55,wide=142,label=[x,y+4]))
  for n,a,b,y in(('lean_1',511,630,574),('lean_2',508,630,505)): sl.append(dict(id=n,cx=(a+b)/2,align='c',floor=y-3,w=round((b-a)*.84,2),h=55,wide=b-a,label=[(a+b)/2,y+4]))
  sl.append(dict(id='lean_attic',cx=548,align='c',floor=434,w=74,h=50,wide=0,label=[558,440]))
  sl.append(dict(id='hut',cx=847,align='c',floor=563,w=round(106*.84,2),h=55,wide=106,only=['boathouse','gun_yard'],label=[847,570]))
  for n,u,c,w in(('under_1',362,76,110),('under_2',202,66,132),('under_3',42,66,132)): sl.append(dict(id=n,cx=u+c,align='c',floor=665,w=96,h=52,wide=w,label=[u+66,671]))
  rule=dict(item_h=50,keeper_h=55,max_gap=15,wide_fill=.94,people=dict(dynamiter=44,harpooner=47,gunner=45),person_drop=.6,boathouse_h=56,gun_yard_h=63,
    glow=dict(item='library__pedestal',x=346,y=50,whole_picture='library',wx=565,wy=262,note='px of the room picture from the item\'s (or picture\'s) left top',color=[130,255,160]))
  extras(sl,rule,full)
  json.dump(dict(scenery=S,slots=sl,furniture=rule,tower=TOWER,rooms=ROOMS),open('export/screen.json','w'),indent=1)
  shutil.copy('room_items.json','export/');json.dump(M,open('export/manifest.json','w'),indent=1)
  if os.path.exists('export/layout.json'): os.remove('export/layout.json')   # my earlier copy, now part of screen.json
  print(len(M),'pictures,',round(sum(v['size'][0]*v['size'][1] for v in M.values())*4/1e6),'MB uncompressed')
def check():
  """Rebuild the empty screen from export/ alone and compare with the mock (slots empty, all floors open)."""
  import numpy as np
  os.chdir('mocks');ns={};exec(open('final11.py').read().split("\nscreen(dict(")[0],ns)
  for f in('plus','label','lock'): ns[f]=lambda *a,**k:None
  s=ns['S'];E=json.load(open('../export/screen.json'))
  for on in((),('smugglers','yith','nodens')):
    ns['screen'](dict(t=['free']*6,w=['free']*8,u=['free']*3),'../checks/chk','x',on)
    a=np.array(Image.open('../checks/chk@2x.png').convert('RGB')).astype(int);c=Image.new('RGB',(1280*s,720*s))
    for q in E['scenery']:
      if q['when'] in('smugglers called','messenger called','yith called') and not on or q['when']=='yith not called' and on or q['name']=='tower': continue
      x,y,w,h=q['rect'];im=Image.open('../export/'+q['name']+'.png').convert('RGBa').resize((round((x+w)*s)-round(x*s),round((y+h)*s)-round(y*s)),1).convert('RGBA');c.paste(im,(round(x*s),round(y*s)),im)
    b=np.array(c).astype(int);d=np.abs(a-b).max(-1)[46*s:688*s,:928*s];print(on,'mean diff',round(d.mean(),3),'share >60:',round((d>60).mean()*100,3),'%');Image.fromarray(np.clip(d*2,0,255).astype('uint8')).save(f'../checks/chk_diff{len(on)}.png');c.save(f'../checks/chk_new{len(on)}.png')
build() if 'check' not in sys.argv else check()
