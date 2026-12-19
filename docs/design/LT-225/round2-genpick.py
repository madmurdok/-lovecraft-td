import json,math,sys
# usage: genpick.py <cost factor|none> <gold>
f,gold=sys.argv[1],int(sys.argv[2])
R='/Users/valentin/Projects/ClaudeProjects/.worktrees/lovecraft-td/LT-225/tools/balance/'
v=json.load(open(R+'variants/lt225_rooms.json'))
rooms=json.load(open(R+'maps/rooms_v1.rooms.json'))['rooms']
def rnd(x): return max(20,int(math.floor(x/10+0.5))*10)
v['description']=f'LT-225 round 2 pick: room costs x{f} (Shrine kept $120), start ${gold}'
v['patch']['economy.json']['starting_gold']=gold
if f!='none':
    v['patch']['rooms.json']={'rooms':{k:{'cost':(120 if k=='shrine' else rnd(r['cost']*float(f)))} for k,r in rooms.items() if r.get('cost')}}
json.dump(v,open(R+'variants/lt225_pick.json','w'),indent=1)
print(json.dumps({k:x['cost'] for k,x in v['patch'].get('rooms.json',{}).get('rooms',{}).items()}), gold)
