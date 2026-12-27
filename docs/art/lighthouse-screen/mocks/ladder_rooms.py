"""Check sheet: every ordinary room in the underground slot with the ladder -> mocks/ladder_rooms.png"""
src=open('final11.py').read().split("\nscreen(dict(")[0];exec(src)
ks=[k for k in ROOM if k not in('boathouse','gun_yard')];o=Image.new('RGB',(165*4*S,95*3*S))
for i,k in enumerate(ks):
  screen(dict(t=['free']+['locked']*5,w=['free']*8,u=[k,'free','free']),'_l','x');im=Image.open('_l@2x.png').convert('RGB').crop((345*S,592*S,510*S,687*S));o.paste(im,(i%4*165*S,i//4*95*S))
o.save('ladder_rooms.png');import os;os.remove('_l.png');os.remove('_l@2x.png');print(o.size,S)
