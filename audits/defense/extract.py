from pathlib import Path
import re,csv,collections as co
from lupa import LuaRuntime,lua_type
O=Path(__file__).parent
P=Path.home()/'Downloads/studiolinkstartfloor2/ReplicatedStorage/Shared'
def read(f):return (P/(f+'.luau')).read_text(encoding='utf-8-sig').splitlines()
def save(f,h,rows):
 with (O/(f+'.csv')).open('w',newline='',encoding='utf-8-sig') as out:
  w=csv.writer(out);w.writerow(h.split());w.writerows([['-' if v is None else v for v in row] for row in rows])
lua=LuaRuntime()
load=lua.eval("""function(s,c)
local env={state={},CombatConfig=c,table={insert=table.insert,clone=function(t)local r={} for k,v in pairs(t) do r[k]=v end return r end},math=math,string=string,pairs=pairs,ipairs=ipairs,Color3={fromRGB=function()end},Vector3={new=function()end}}
return assert(load(s,'fixture','t',env))() end""")
def data(f,ranges,c=None):
 arr=read(f);code=[]
 for a,b in ranges:
  for i in range(a,b+1):
   l=arr[i-1]
   l=re.sub(r': (string|number|boolean)\??(?=[,)])','',l)
   l=re.sub(r'^(\s*)(id|hits) = ',rf'\1_\2line = {i}, \2 = ',l)
   l=re.sub(r'for (.+?) in ([\w.]+|\{ .*? \}) do',r'for \1 in pairs(\2) do',l)
   l=l.replace('for key, value in {','for key, value in ipairs({') if i==29 and f=='MobData' else l
   if f=='MobData' and l=='} do':l='}) do'
   if f=='CombatConfig' and i==2019:l='if Heavy_8 and not tbl_25[Heavy_8] then'
   if f=='CombatConfig' and i==2025:l='end end'
   l=re.sub(r'([\w.]+) \*= ',r'\1 = \1 * ',l)
   code.append(l)
 return load('\n'.join(code)+'\nreturn state',c)
m=data('MobData',[(6,14600)])
rows=[];blocks=[];seen=set()
for name,v in sorted(m.items()):
 for phase,x in [('base',v),('finalPhase',v.boss and v.boss.finalPhase),('phase',v.phase),('flood',v.boss and v.boss.flood)]:
  if not x or x.attacks is None:continue
  t=x.attacks;blocks.append([name,phase,len(t)])
  for i in range(1,len(t)+1):
   a=t[i];seen.add(a._idline)
   resp='JUMP' if a.jumpOnly else 'DODGE' if a.parryable==False else 'PARRY' if a.deathblow!=None or a.dodgeable==False else 'EITHER'
   rows.append([name,a.id,a._idline,a.kind,a.tell,a.deathblow,a.jumpOnly,a.parryable,a.dodgeable,resp,phase,a.feint])
save('enemies','actor_id attack_id line kind tell deathblow jumpOnly parryable_raw dodgeable_raw required_response phase feint',rows)
save('blocks','actor phase count',blocks)
print(len(list(m.keys())),len(blocks),len(rows),len(seen),co.Counter(x[9] for x in rows),co.Counter(x[4] for x in rows))
for x in rows:
 if x[9]!='EITHER':pass
c=data('CombatConfig',[(153,860),(887,979),(1340,2052),(2063,2355),(2393,2454)])
s=data('SkillData',[(8,1940)],c)
print(len(list(s.keys())))

weapons=[]
def show(x):return round(x,6) if isinstance(x,float) else x
def move(w,k,t,src):
 h=t.hits
 def col(key):
  return ';'.join(str(show(h[i][key])) if h[i][key]!=None else '-' for i in range(1,len(h)+1)) if h and len(h) else t[key]
 weapons.append([w,k,t.order,show(t.windup),col('at'),col('range'),col('width'),len(h) if h else None,False if t.unblockable else None,t.parryable,src,t._idline or t._hitsline,t.deathblow,t.dodgeable])
for k,t in sorted(s.items()):move(t.weapon,k,t,'SkillData')
for g in ['Combos','Moves','ItemMoves','HolyMoves']:
 for w,t in sorted(c[g].items()):
  if g=='HolyMoves':move('Holy',w,t,g);continue
  for k,u in sorted(t.items()):
   if lua_type(u)=='table':move(w,k,u,g)
save('weapons','weapon skill_id order windup strike_at range width hits is_blockable is_parryable source line deathblow dodgeable',weapons)
print(co.Counter(x[10] for x in weapons),[x[:2] for x in weapons if not x[11]])
defs={x[2]:x for x in rows}
print('definitions',len(defs),co.Counter(x[9] for x in defs.values()),co.Counter(x[4] for x in defs.values()),co.Counter(x[9] for x in defs.values() if x[4]=='unblockable'))
print('actors',len({x[0] for x in rows if x[4]=='unblockable' and x[9]=='EITHER'}))
save('definitions','actor_id attack_id line kind tell deathblow jumpOnly parryable_raw dodgeable_raw required_response phase feint',sorted(defs.values(),key=lambda x:x[2]))
scan=[]
for f in ['MobData','CombatConfig','SkillData','SwordSwings','SkillFits','WeaponTiers']+[x.stem for x in sorted(P.glob('SwingClips*.luau'))]:
 a=read(f)
 scan.append([f,len(a)]+[sum(bool(re.search(r'\b'+k+r'\s*=(?!=)',l)) for l in a) for k in ['tell','deathblow','jumpOnly','parryable','dodgeable','unblockable','blockable']])
save('coverage','file lines tell deathblow jumpOnly parryable dodgeable unblockable blockable',scan)

raw=read('MobData')
assert sum('attacks = {' in l for l in raw)==97
assert [sum(x[i]!=None for x in defs.values()) for i in (4,5,6,7)]==[94,9,3,11]
disable=set(re.findall(r'"(\w+)"',' '.join(read('SkillData')[1957:1974])))
orders=dict(re.findall(r'(\w+) = \{ \d+, (\d+) \}',' '.join(read('SkillData')[1983:1999])))
save('skill_modes','skill_id order_Memories order_non_Memories source',[[k,t.order,'removed' if k in disable or t.bossSkill else orders.get(k,t.order),'SkillData:1942-2004'] for k,t in sorted(s.items())])
src=O.parent.parent/'src'
A=(src/'03_anim_catalog.lua').read_text(encoding='utf8')
R=(src/'04_timing_runtime.lua').read_text(encoding='utf8').splitlines()
def catalog(text):
 code=text[text.index('local mobData = LS.shared("MobData")'):text.index('PE.catalogReady = true',text.index('local mobData = LS.shared("MobData")'))]
 return lua.eval('function(data) local LS={shared=function() return data end};local PE={mobAttackDb={},mobAttackDbFinal={},mobAttackDbPhase={},mobAtkCount=0};'+code+' return PE end')(m)
old=catalog((O/'03_anim_catalog.lua.before').read_text(encoding='utf8'))
new=catalog(A)
print('ingested',old.mobAtkCount,new.mobAtkCount)
tel=lua.eval('function(atk) '+'\n'.join(R[1559:1563])+' return isDeathblow,isUnparryable,isPreferDodge end')
aoe=lua.eval('function(directAtk) '+'\n'.join(R[2132:2136]+R[2143:2148])+' return isDeathblow,isUnparryable,isPreferDodge,isJumpOnly end')
changes=[]
for name,id,line,kind,tell,death,jump,par,dodge,resp,phase,feint in rows:
 def get(pe):
  db={'base':pe.mobAttackDb,'finalPhase':pe.mobAttackDbFinal}.get(phase,pe.mobAttackDbPhase)
  return db[name] and db[name][id]
 x=get(new);y=get(old)
 assert x is not None,(name,id)
 assert (x.parryable,x.dodgeable)==(not jump and par!=False,not jump and dodge!=False and death==None),(name,id)
 expect=(death!=None,par==False,par==False)
 assert tel(x)==expect and aoe(x)==expect+(bool(jump),),(name,id,tel(x),aoe(x))
 if not y or y.preferDodge!=x.preferDodge or y.unblockable!=x.unblockable:
  changes.append([name,id,line,phase,resp,y and y.preferDodge,x.preferDodge,y and y.unblockable,x.unblockable])
save('changes','actor attack line phase response old_prefer new_prefer old_unblock new_unblock',changes)
print('changes',co.Counter((v[4],v[5],v[6]) for v in changes))
print('actors',len(set(v[0] for v in changes)),len(set(v[0] for v in changes if v[4]=='EITHER' and v[5])))
pvp=lua.eval('function(mv) return {'+'\n'.join(R[3079:3081])+'} end')
for key in ['Charged','ChargedAlt']:
 z=pvp(c.ItemMoves.Dragonslayer[key]);assert z.deathblow and z.unblockable
for f in ['03_anim_catalog.lua','04_timing_runtime.lua']:
 def diagnostics(s):return co.Counter(re.findall(r'^(?:warning|error)\[.*$',(O/(f+s)).read_text(encoding='utf8'),re.M))
 assert not diagnostics('.after')-diagnostics('.baseline')
print('PASS',len(rows),'catalog/telegraph/direct AoE checks; Dragonslayer x2; no additional lint diagnostics')

