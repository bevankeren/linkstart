"""Offline Floor 3 fixture tests. Run at repo root; does not run the old report generator."""
import os, re, json, csv
from pathlib import Path
HD=Path(__file__).with_name('defense_matrix.py').read_text(encoding='utf-8-sig')
# Reuse only the offline data parser, clip reader, and runtime sandbox.
exec(HD[:HD.index("m=data('MobData'")].replace('i==2019','i==2050').replace('i==2025','i==2056'))
F=Path(os.environ.get('LINKSTART_F3',Path.home()/'Downloads/studiolinkstartfloor3'))
P=F/'ReplicatedStorage/Shared'
O=root/'audits/floor3'
O.mkdir(exist_ok=True)
m=data('MobData',[(6,14603)])
c=data('CombatConfig',[(99,101),(115,120),(153,860),(887,979),(1371,2083),(2094,2386),(2424,2485),(2600,2613),(2843,2855)])
s=data('SkillData',[(8,1940)],c)
anim=load('\n'.join(read('AnimData')[14:]),None)
exec(cut(HD,'# Parse clip metadata','def getattack('))
exec(cut(HD,'# Fixture leap scaling','lua.execute(code)').replace('2355:2392','2386:2423'))
code=code.replace('local function noop()', 'local game={PlaceId=95274786237968}\nlocal function noop()')
code+=r"""
local nerius='NeriusTheEvilTreant'
local function facing(key,place,actorName)
 reset()
 game.PlaceId=place
 mob.MobId=actorName
 hrp.CFrame=cf(hrp.Position)
 local origLook=hrp.CFrame.LookVector
 local center=hrp.Position+vec(0,0,-17)
 handleCombatEvent('AoE',center,21,.08,nil,mob,nil,nil,key)
 local q=queue[1]
 step()
 assert(q.handled and q.plannedAction=='Block' and q.fixedOriginCF.Position==center)
 assert((hrp.CFrame.LookVector-origLook).Magnitude<1e-6,'auto face attacker must never snap CFrame '..key..' '..place)
end
for _,key in ipairs({'RightJab','LeftJab'})do
 facing(key,95274786237968,nerius)
 facing(key,2,nerius)
 facing(key,95274786237968,'Other')
end
facing('Missing',95274786237968,nerius)
local function rain(reverse,place,offset,linger,otherActor)
 reset()
 game.PlaceId=place
 mob.MobId=nerius
 local pos=hrp.Position+vec(0,0,-7.358838706)
 local function area()handleCombatEvent('AoE',pos,5.5,.65,nil,mob,linger,nil,'RoofClimb')end
 local function vine()
  local target=offset and pos+vec(offset,0,0) or pos
  handleCombatEvent('RoofVine',otherActor and other or mob,vec(),target,110.571,1.5,5.5)
 end
 if reverse then vine();area() else area();vine() end
 if offset or linger or otherActor or place~=95274786237968 then
  assert(#queue==2,'separate hazards')
  return
 end
 assert(#queue==1,'roof dual event')
 local q=queue[1]
 assert(q.serverSynced and math.abs(q.hitAt-10.571)<.00001 and q.source=='RoofClimb')
 step(10.45);step(10.56)
 assert(q.handled and q.plannedAction=='Block' and #requests==1)
end
for _,rev in ipairs({true,false}) do
 rain(rev,95274786237968)
 rain(rev,95274786237968,1)
 rain(rev,95274786237968,nil,'linger')
 rain(rev,95274786237968,nil,nil,true)
 rain(rev,2)
end
game.PlaceId=2
reset()
mob.MobId='TheIndolentTreent'
handleCombatEvent('Telegraph',mob,1.3,nil,0,'Whirl')
handleCombatEvent('IndolentWhirl',mob,111.15,8)
assert(not queue[1].serverSynced and math.abs(queue[1].hitAt-11.3)<.00001)
game.PlaceId=95274786237968
reset()
mob.MobId='TheIndolentTreent'
handleCombatEvent('Telegraph',mob,1.3,nil,0,'Whirl')
assert(math.abs(queue[1].hitAt-11.3)<.00001)
handleCombatEvent('IndolentWhirl',mob,111.15,8)
assert(queue[1].serverSynced and math.abs(queue[1].hitAt-11.15)<.00001)
step(11.09);assert(queue[1].plannedAction=='Block')
step(11.68);assert(queue[1].serverSynced and math.abs(queue[1].hitAt-11.75)<.00001)
local elf=Trace('Greatsword','Combos','1',0,0,'Greenwarden')
assert(#elf==1 and elf[1].geoSource=='PVP_COMBO' and Probe(elf[1])=='Block')
print("PASS Floor3: Whirl clock, both Jabs, AoE/Vine either order, distinct centers, linger, actor, floor, miss, Greatsword C1")
"""
lua.execute(code)
G=lua.globals()

# Playtest mapping: retain file + seq, never join different sessions on seq.
import collections
play=Path(os.environ.get("LINKSTART_F3_LOGS",F.parent/"floor 3 playtest"))
misses=[];byName=collections.defaultdict(list)
for file in sorted(play.glob("*.txt")):
 snap=json.loads(file.read_text(encoding="utf-8-sig"))
 assert snap['placeId']==95274786237968
 rows=snap['logs'];index={x['seq']:x for x in rows}
 for x in rows:
  key=f"{file.name}:{x['seq']}"
  byName[x['att']].append((key,dict(index.get(x.get('defenseSeq'),{}),**x)))
  if x['ev']!='HIT':continue
  q=index.get(x.get('defenseSeq'),{})
  k=x.get('attack','-')
  if k in ['LeftJab','RightJab']:reason='Arah guard dan pusat hitbox berbeda. Perlu posisi dan arah saat input.'
  elif k=='Whirl':reason='Jam event tidak menyelaraskan forecast. Rekam waktu mulai dan tick pertama.'
  elif k=='LogRoll':reason='Dodge dipilih; perlu lintasan roll, titik kontak, kecepatan dan waktu Dodge diterima.'
  elif k=='Greatsword:C1':reason='C1 terdeteksi, Block lokal; rekam speedTag, windup efektif, input dan status swing server.'
  elif x.get('match')=='ambiguous':reason='Lebih dari satu kandidat; rekam koordinat AoE dan RoofVine beserta timestamp.'
  elif not q:reason='Tanpa pasangan; perlu ID serangan, event sebelum HIT dan sumber damage.'
  else:reason='Aksi lokal bukan konfirmasi server. Perlu transform, waktu kontak dan hasil server per pukulan.'
  st=q.get('state',{})
  misses.append(dict(file_seq=key,version=snap['placeVersion'],actor=x['att'],attack=k,match=x.get('match'),defenseSeq=q.get('seq','-'),animId=x['animId'],
    **{f:q.get(f,'-') for f in ('hb','plannedAction','localOk','etaMs','windowMs','dist','range','width','frameMs','ping','phase','hitIndex')},
    **{f:st.get(f,'-') for f in ('moveKind','swingWaitMs','feintWindowMs','stunMs','paralysisMs')},
    outcomeLatencyMs=x.get('deltaMs','-'),localBlockAtHit=x['state']['localBlock'],status='BUTUH DATA',need=reason))
events=[]
fixes={'RightJab':'04:675-686,897,963,3746','LeftJab':'04:675-686,897,963,3746','Whirl':'04:2817-2840,3644','RoofClimb':'04:1043-1057,2343,2503'}
def row(actor,name,phase,key,source,catalog,path,marker,hs,aliases=(),model='-',expected='-',skill=False):
 binds=[];observed=[];fails=[]
 for ref,x in byName[name]:
  attack=(x.get('attack') or x['src']).split('#')[0]
  if key=='-' or attack not in (key,*aliases) or x.get('phase',phase)!=phase:continue
  if x['ev']=='HIT':fails.append(ref)
  if x['ev'] in ('PARRY','PERFECT_DODGE','BLOCK','EVADE'):binds.append(ref)
  observed.append(ref)
 actions=[G.Probe(h) for h in hs]
 if any(a not in ('Dodge','Block','Jump') for a in actions):raise AssertionError((actor,key,actions))
 fix=fixes.get(key,'-') if actor in ('TheIndolentTreent','NeriusTheEvilTreant') else '-'
 status='FIXED' if fix!='-' else 'OK' if binds and not fails else 'BUTUH DATA'
 if key=='-' and not skill:status='OK'
 events.append(dict(actor=actor,name=name,phase=phase,attack=key,animation_id='NOT_REQUIRED' if not any(v['animId']!='-' for _,v in byName[name]) else 'UNKNOWN',
  identity='Action/SkillMotion, bukan track' if skill else 'MobId + fase + attackId; clip jika ada',model=model,clip=marker,fixture=source,catalog=catalog,runtime=path,
  queue=';'.join(h.geoSource for h in hs) or '-',mock_action=';'.join(actions) or '-',expected=expected,log_file_seq=';'.join(observed) or '-',hit_seq=';'.join(fails) or '-',positive_seq=';'.join(binds) or '-',
  issue=('Tidak ada attacks langsung' if key=='-' else 'Perbaikan jalur lokal; dampak HIT belum terbukti' if fix!='-' else 'Perlu bukti kontak dan status server' if fails else 'Tidak ada outcome positif yang terikat' if not binds else 'Ada outcome positif terikat; bukan jaminan semua cast'),fix=fix,status=status))
best='\n'.join(read('BestiaryData'))
actors=re.findall(r'"(\w+)"',cut(best,'id = "Floor3"','id = "Floor4"'))
actors=sorted({k for k in actors if m[k]}|{'RoaringWolfPup','BarkBorer','NeriusVineWall','NeriusVineStalk'})
assert len(actors)==21
for actor in actors:
 t=m[actor];model=t.model or actor;tm=templates[model]
 for phase,block in [('base',t),('phase',t.phase),('finalPhase',t.boss and t.boss.finalPhase)]:
  if not block or not block.attacks:continue
  if not len(block.attacks):
   row(actor,t.name,phase,'-','MobData:'+str(t._idline),'-','-','-',[],model=model)
  for a in block.attacks.values():
   k=a.id
   cue='JUMP' if a.jumpOnly else 'PARRY' if a.deathblow!=None else 'DODGE' if a.parryable==False else 'EITHER'
   assert G.CheckClass(actor,k,phase,cue).phase==phase
   q=G.Trace(actor,phase,k,a.telegraph or 0,a.hold or 0,None)
   clip=tm and (tm.attacks[a.clipAs or k] or tm.attacks[k])
   marker=clip+' '+files.get((model,clip),'') if clip else '-'
   alias={'RoofClimb':['RoofVine','RoofDrop'],'SwordWhirl':['SwordWhirl:Wave'],'LifeforceStalks':['LifeforceRing']}.get(k,[])
   row(actor,t.name,phase,k,'MobData:'+str(a._idline),'03:597,729','04:1638,2094,2267,3761',marker,list(q.values()),alias,model,cue)
fighter='\n'.join(read('FighterData'))
groups=list(re.finditer(r'^\t((?:ForestElf|DarkElf)\w+|HeartwoodTraitor) = \{(.*?)^\t\},',fighter,re.M|re.S))
assert len(groups)==11
for z in groups:
 actor,body=z.groups()
 def attr(k):return re.search(r'\b'+k+r' = "(.*?)"',body)[1]
 w=attr('weaponType');name=attr('name');source='FighterData:'+str(fighter.count('\n',0,z.start())+1)
 for kind in ['Combos','Moves']:
  for key,t in sorted(c[kind][w].items()):
   k=w+':'+('C' if kind=='Combos' else '')+str(key)
   q=G.Trace(w,kind,str(key),0,0,attr('weapon'))
   assert len(q)==len(t.hits)
   row(actor,name,kind,k,source+';CombatConfig:'+str(t._hitsline),'03:tidak ada entri mob; CombatConfig','04:3141-3220','-',list(q.values()),model=attr('weapon'),skill=True)
 for key in re.findall(r'"(\w+)"',re.search(r'skills = \{([^}]+)',body)[1]):
  t=s[key]
  assert t is not None,(actor,key)
  q=G.Trace(w,'SkillData',key,0,0,attr('weapon'))
  row(actor,name,'SkillData',key,source+';SkillData:'+str(t._idline),'03:519','04:3102,3141','-',list(q.values()),[t.name],attr('weapon'),skill=True)
assert {r['file_seq'] for r in misses if r['match']=='estimated'}=={key for r in events for key in r['hit_seq'].split(';') if key!='-'}
dump('mapping',events);dump('hits',misses)
print('Floor3 mapping',len(actors),len(groups),len(events),'HIT',len(misses),co.Counter(x['match'] for x in misses))
print('by group',co.Counter(x['phase'] for x in events),co.Counter(x['status'] for x in events))

