"""Independent fictional fixture: no external data, personal IDs or imported projections."""
import random,json,datetime
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
r=random.Random(1492)
clubs=[f'FC{chr(65+i)}' for i in range(10)]
colors=['#b46d85','#6b9f90','#bf9261','#7a81b7','#a55d4c','#5892af','#91a66b','#9471ae','#c2a952','#6375a0']
roles={'GK':2,'DEF':5,'MID':5,'FWD':3}
P={};teams={};pid=1
for i,cl in enumerate(clubs):
 for pos,ct in roles.items():
  teams.setdefault(pos,[])
  for j in range(max(2,ct-2)):
   x=pid;pid+=1;price=round(r.uniform(4.0,8.9),1);history={}
   for g in range(14,19):
    mins=r.choice([62,78,83,90,90]);pts=r.randint(1,12);goals=r.randint(0,2) if pos in ('MID','FWD') else 0
    history[str(g)]={'pts':pts,'mins':mins,'goals':goals,'assists':r.randint(0,1),'bonus':r.randint(0,2),'price':price,'defcon':r.randint(0,8)}
   weeks={str(g):[round(r.uniform(2.1,7.0),2),r.randint(66,90),95,[[clubs[(i+g)%len(clubs)],bool(g%2),r.randint(1,5)]]] for g in range(19,25)}
   P[str(x)]={'id':x,'name':f'{pos} Player {x:03}','club':cl,'team':i+1,'pos':pos,'price':price,'form':round(sum(q['pts'] for q in history.values())/5,1),'total':sum(q['pts'] for q in history.values())+r.randint(30,85),'owned':round(r.uniform(.1,40),1),'status':'a','news':'','colour':colors[i],'weeks':weeks,'history':history,'goals':sum(q['goals'] for q in history.values()),'assists':sum(q['assists'] for q in history.values()),'defcon':11,'bonus':5,'cleanSheets':4,'priceChange':{'price_change_percent':r.randint(-95,100),'price_change_as_of':'2026-12-30T05:20:00Z','price_change_direction':r.choice(['rise','fall']),'price_change_expected':False,'price_change_projected_tenths':0}}
   teams[pos].append(x)
Path('dist/crests').mkdir(exist_ok=True)
for c,col in zip(clubs,colors):
 im=Image.new('RGBA',(48,48));d=ImageDraw.Draw(im);d.rounded_rectangle((2,2,46,46),radius=11,fill=col);d.text((7,17),c,fill='white',font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',13));im.save('dist/crests/'+c+'.png')
def squad():
 while 1:
  q={pos:r.sample(teams[pos],n) for pos,n in roles.items()}
  ids=sum(q.values(),[])
  if sum(P[str(x)]['price'] for x in ids)<=101.5 and max(sum(P[str(x)]['team']==t for x in ids) for t in range(1,11))<=3:
   return [q['GK'][0],*q['DEF'][:3],*q['MID'][:4],*q['FWD'],q['GK'][1],*q['DEF'][3:],q['MID'][4]]
live={k:p['history']['18']['pts'] for k,p in P.items()};old=squad();draft=squad();cap=lambda s:max(s[:11],key=lambda x:P[str(x)]['weeks']['19'][0])
picks={};rows=[]
for i in range(6):
 t=100001+i;s=old if i==0 else squad();c=cap(s);multipliers=[2 if x==c else 1 if j<11 else 0 for j,x in enumerate(s)]
 picks[str(t)]={'picks':[{'id':x,'mult':m,'captain':x==c,'position':j+1} for j,(x,m) in enumerate(zip(s,multipliers))],'chip':None,'vice':s[1]}
 rows.append({'entry':t,'entry_name':'Demo United' if i==0 else f'Demo Club {i}','manager':'Demo Manager' if i==0 else f'Example Manager {i}','event_total':sum(live[str(x)]*m for x,m in zip(s,multipliers)),'rank':i+1,'last_rank':i+1,'total':1200-i*17})
leagues=[{'id':200001,'name':'Demo League','rows':rows}]
matches=[]
for g in range(18,25):
 for j in range(0,10,2):
  a,b=clubs[(j+g)%10],clubs[(j+g+1)%10]
  stat={k:{'h':[],'a':[]} for k in ['goals_scored','assists','yellow_cards','red_cards','saves','penalties_saved','penalties_missed','own_goals','bonus','bps','defensive_contribution']}
  matches.append({'gw':g,'home':a,'away':b,'homeName':a+' Example','awayName':b+' Example','score':[r.randint(0,3),r.randint(0,3)] if g==18 else None,'date':f'2027-01-{g-17:02}T15:00:00Z','finished':g==18,'h':clubs.index(a)+1,'a':clubs.index(b)+1,'id':g*10+j,'stats':stat})
D={'players':P,'draft':draft,'draftCap':cap(draft),'draftVice':draft[1],'old':old,'oldCap':cap(old),'oldVice':old[1],'budget':101.5,'plans':{},'formPlans':{},'leagues':leagues,'picks':picks,'live':live,'matches':matches,'entry':{'id':100001,'name':'Demo United','points':rows[0]['total'],'gwPoints':rows[0]['event_total'],'rank':999999,'memberships':[{'id':200001,'name':'Demo League','rank':1}]},'deadline':'2027-01-01T18:30:00Z','snapshot':'FICTIONAL SAMPLE','projectionDate':'FICTIONAL SAMPLE','priceSnapshot':'FICTIONAL SAMPLE'}
Path('dist/data.json').write_text(json.dumps(D,separators=(',',':')))
