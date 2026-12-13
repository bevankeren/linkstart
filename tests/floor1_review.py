"""Offline Floor 1 replay: python tests/floor1_review.py"""
from pathlib import Path
import os
base=Path(__file__).with_name('floor3_review.py').read_text('utf8').split('code=code.replace')[0]
exec(base.replace('LINKSTART_F3','LINKSTART_F1').replace('studiolinkstartfloor3','studiolinkstartfloor1').replace('audits/floor3','audits/floor1'))
boss='IllfangTheKoboldLord'
actors=[boss]+[k for k in re.findall(r'"(\w+)"',cut('\n'.join(read('BestiaryData')),'id = "Floor1"','id = "Floor2"')) if k!=boss and m[k]]
actors+= [k for k in re.findall(r'"(\w+)"','\n'.join(read('BestiaryData')[214:219])) if k not in actors]
assert len(set(actors))==len(actors)==28
# MobClips/init:15211-15218,15261-15318: V2 inherits attack clips, edits only locomotion.
model=m[boss].model
raw='\n'.join(read('MobClips/'+boss))
for key,label in templates[model].attacks.items():
 marker='local tbl_18 = {' if label=='BladeFlurry' else 'state_2.'+label+' = {'
 start=raw.index(marker)
 block=raw[start:start+350]
 imp=re.search(r'\bimpact = \{([0-9., ]+)\}',block)
 files[model,label]='MobClips/'+boss+'.luau:'+str(ln(raw,marker))
 if imp:templates[model].clips[label]=lua.table(impact=lua.table_from([float(x) for x in imp[1].split(',')]))
code='local game={PlaceId=126607615038559}\n'+code
for k in actors:
 v=m[k];model=v.model or k;tm=templates[model]
 for g,b in [('base',v),('phase',v.phase),('finalPhase',v.boss and v.boss.finalPhase)]:
  if not b or not b.attacks:continue
  for a in b.attacks.values():
   if a.feint:
    target=next(h for h in b.attacks.values() if h.id==a.feint)
    for field,val in target.items():
     if a[field] is None and field!='sounds':a[field]=val
   if not v.boss and a.kind=='melee' and a.walk is None and not (a.planted or a.behind or a.near or a.left):a.walk=v.walkSpeed
f1=126607615038559
lua.execute(code+r"""
function inspect(place,name,final,key,mode)
 reset();game.PlaceId=place;mob.MobId=name;mob.FinalPhase=final;mob.Scale=libs.MobData[name].scale or 1
 local a=PE.getMobAttack(name,key,final)
 local function area()handleCombatEvent('AoE',vec(3,0,-5),a.radius,a.telegraph+(a.duration or 0)+(a.kind=='ricochet' and (a.first+a.perch+a.diveTime+(a.hop or 0)*(a.kicks[1]-1)+(a.withdraw and a.withdraw.spring+a.withdraw.flight+a.withdraw.skidTime or 0)) or 0),nil,mob,nil,nil,key) end
 if mode=='reverse' then area() end
 if mode~='solo' then handleCombatEvent('Telegraph',mob,a.telegraph,nil,a.hold,key) end
 if mode=='lateral' then
  local ch=activeCharges[mob]
  hrp.Position=vec(0,0,-20)
  step(ch.startsAt-.2)
  local h=ch.pendingThreat
  assert(h and h.chargeOnCourse and #requests==0)
  hrp.Position=vec(70,0,-20);step(ch.startsAt)
  assert(not h.chargeOnCourse and #requests==0)
  hrp.Position=vec(0,0,-4);step(ch.startsAt+.02)
  assert(h.chargeOnCourse and h.handled and #requests==1)
 end
 if mode=='sync' or mode=='solo' then
  clock=10+a.telegraph
  handleCombatEvent('NPCCharge',mob,a.duration)
 elseif mode=='area' then area()
 elseif mode=='replace' then handleCombatEvent('Telegraph',mob,1.1,nil,0,'BladeFlurry')
 end
 local ch=activeCharges[mob]
 return #queue,queue[1] and queue[1].geo.range,queue[1] and queue[1].hitAt,ch and ch.speed,ch and ch.width,queue[1] and queue[1].geoSource
end
""")
G=lua.globals()
rows=[]
def ms(x):return round(x*1000,3) if x is not None else '-'
def seq(xs):return ';'.join(str(x) for x in xs) or '-'
for k in actors:
 v=m[k];model=v.model or k;tm=templates[model]
 for g,b in [('base',v),('phase',v.phase),('finalPhase',v.boss and v.boss.finalPhase)]:
  if not b or not b.attacks:continue
  for a in b.attacks.values():
   label=tm and tm.attacks[a.clipAs or a.feint or a.id]
   clip=label and tm.clips[label]
   expected='PARRY' if a.deathblow is not None else 'DODGE' if a.parryable==False else 'JUMP' if a.jumpOnly else 'EITHER'
   cat=G.CheckClass(k,a.id,g,expected)
   q=list(G.Trace(k,g,a.id,a.telegraph or 0,a.hold or 0,None).values())
   q.sort(key=lambda h:h.hitAt)
   paths=seq(h.geoSource for h in q)
   row=dict(actor=k,phase=g,move=a.id,kind=a.kind or '-',clip=label or '-',animationID=a.animId or '-',telegraph_ms=ms(a.telegraph),hold_ms=ms(a.hold),hits=a.hits or (0 if a.feint else 1),interval_ms=ms(a.interval),radius=a.radius or '-',range=a.range or '-',width=a.width or '-',impact_ms=seq(ms(x) for x in clip.impact.values()) if clip else '-',queue_ms=seq(ms(h.hitAt-10) for h in q),path=paths,action=seq(G.Probe(h) for h in q),rule=expected,fixture='MobData.luau:'+str(a._idline),clip_file=files.get((model,label),'-'),catalog='03_anim_catalog.lua:623',status='OK')
   assert cat.phase==g and cat.kind==a.kind and cat.telegraph==a.telegraph,(k,a.id)
   assert label and (not a.radius or cat.radius==a.radius)
   base=a.telegraph+(a.hold or 0)
   runtime={'melee':2343,'charge':3916,'leap':1997,'ricochet':2021,'aoe':2343}[a.kind]
   reason='Telegraph; clip alias resolved'
   chain='-'
   if a.feint:
    assert not q
    runtime=1835;reason='Skip feint of '+a.feint;row['hits']=0
   elif a.kind=='charge':
    check=G.inspect(f1,k,g=='finalPhase',a.id,'solo')
    assert check[3:5]==(a.speed,a.width),(k,check)
    assert len(q)==1+bool(a.swing) and q[0].chargeRec and q[0].chargeRec.speed==a.speed,(k,a.id,paths)
    reason='Moving TTC; queue time is a close-range probe, not fixed impact'
    row['status']='FIXED';runtime=3928;reason+='; preserve charge trace across frames'
    if a.id!='Charge':
     row['status']='FIXED';runtime=2388;reason+='; NPCCharge alone resolves phase + duration'
    if a.swing:
     runtime=2370;reason+='; swing follows actual charge end'
     assert abs(q[1].hitAt-10-base-a.duration)<1e-6
     row['hits']='1 charge + 1 swing'
   elif a.kind in ('ricochet','aoe','leap'):
    assert len(q)==1 and abs(q[0].geo.range-a.radius)<1e-5,(k,a.id,q[0].geo.range)
    for order in ('area','reverse'):
     check=G.inspect(f1,k,g=='finalPhase',a.id,order)
     assert check[0]==1 and check[-1]=='SERVER_AOE',(k,a.id,order,check)
    reason='Telegraph + matching AoE: one server zone in either order'
    if a.kind!='ricochet':assert abs(q[0].hitAt-10-base-(a.duration or 0))<1e-5
    if a.id=='HelmSplitter':row['status']='FIXED';reason+='; radius 14 not 45'
    if a.id=='Skyfall':row['status']='NEEDS DATA';reason+='; record withdraw vs Telegraph, Ricochet dive and AoE clocks; clip blow 4250 vs forecast 5350 ms'
    if a.chase:row['status']='NEEDS DATA';reason+='; record chase path, AoE center/time and NPCLand; clip knot is not a damage clock'
   else:
    assert len(q)==(a.hits or 1)
    for i,h in enumerate(q):
     assert abs(h.hitAt-10-base-i*(a.interval or 0))<1e-5
    if len(q)>1:
     runtime=2322
     result=G.Sequence(lua.table_from(q))
     chain=seq(h.plannedAction or h.skipReason or 'held' for h in result.values())
     reason='Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback'
   row.update(runtime='04_timing_runtime.lua:'+str(runtime),sequence=chain,duration_ms=ms(a.duration),speed=a.speed or '-',reason=reason)
   rows.append(row)

  dump('moves',rows)
print(len(rows))
G.inspect(f1,boss,True,'LungeThrust','lateral')
print('PASS lateral miss, re-entry, single input')

f1=126607615038559
for name,key,fp,mode in [(boss,'HelmSplitter',True,'cue'),(boss,'LungeThrust',True,'sync'),(boss,'LungeThrust',True,'replace')]+[(r['actor'],r['move'],r['phase']=='finalPhase','solo') for r in rows if r['kind']=='charge' and r['path']!='-']:
 print(key,mode,G.inspect(f1,name,fp,key,mode))
assert len(rows)==93
for pid in [f1,79696697291467,95274786237968]:
 assert G.inspect(pid,boss,True,'HelmSplitter','cue')[1]==(14 if pid==f1 else 45)
 assert ms(G.inspect(pid,boss,True,'LungeThrust','sync')[2]-10)==(1850 if pid==f1 else 2850)
 assert G.inspect(pid,boss,True,'LungeThrust','replace')[3]==(None if pid==f1 else 110)
 assert G.inspect(pid,boss,True,'BladeRush','solo')[3]==(90 if pid==f1 else 42)
print('PASS',co.Counter(r['status'] for r in rows))

assert m.RagoutRabbit.attacks is not None and not len(m.RagoutRabbit.attacks)
with (O/'moves.md').open('w',encoding='utf8') as out:
 print('# Floor 1 — offline runtime replay\n\nTimes in milliseconds. No numeric animation ID in these attack definitions; clip aliases identify animations. Queue times are synthetic, with configured hold. Charges use a moving contact forecast (probe at 4 studs); the second LungeThrust entry is the finisher. Action is isolated; sequence is without server feedback. File columns: MobData.luau and src/04_timing_runtime.lua. Catalog: src/03_anim_catalog.lua:623–707,729–752.\n',file=out)
 keys='actor phase move clip telegraph_ms hold_ms hits radius queue_ms action sequence status fixture runtime reason'.split()
 print('| '+' | '.join(keys)+' |',file=out)
 print('|'+'---|'*len(keys),file=out)
 for row in rows:print('| '+' | '.join(str(row[k]) for k in keys)+' |',file=out)
 print('\nRagoutRabbit: no moves (MobData.luau:671–696). See moves.csv for clip sources, speed, range, duration and width.',file=out)

