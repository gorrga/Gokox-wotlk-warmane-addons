import json,numpy as np
from scipy.optimize import milp,Bounds,LinearConstraint
from scipy.sparse import lil_matrix
from pathlib import Path
p=Path('dist/data.json');d=json.loads(p.read_text());players=d['players'];ids=[int(i) for i,p in players.items() if p['status']=='a'];n=len(ids)
def ff(p):
 rs=[p.get('history',{}).get(str(g)) for g in [16,17,18]]
 if any(not r or r['pts'] is None or r['mins'] is None for r in rs):return None
 pts=sum(r['pts']*(j+1) for j,r in enumerate(rs))/6
 mins=sum(min(90,r['mins'])*(j+1) for j,r in enumerate(rs))/6
 # JS Math.round nonnegative
 return int(90*max(0,min(1,pts/10))+10*max(0,min(1,mins/90))+.5)/10
def plan(start,h,m,w):
 gs=range(start,start+h);raw=[];scores=[];mins=[]
 for i in ids:
  x=players[str(i)];pts=sum(x['weeks'][str(g)][0] for g in gs);f=ff(x);raw.append(pts);scores.append(pts if f is None else (1-w)*pts+w*f*h);mins.append(min(x['weeks'][str(g)][1] for g in gs))
 scores=np.array(scores);raw=np.array(raw);rows=[];lo=[];hi=[]
 def eq(r,l,u=None):rows.append(r);lo.append(l);hi.append(l if u is None else u)
 def cf(k,j):return {k*n+i:1 for i in j}
 eq(cf(0,range(n)),15);eq(cf(1,range(n)),11);eq(cf(2,range(n)),1)
 eq({j:players[str(i)]['price'] for j,i in enumerate(ids)},0,d['budget']+1e-7)
 for role,ct,low,high in [('GK',2,1,1),('DEF',5,3,5),('MID',5,2,5),('FWD',3,1,3)]:
  idx=[j for j,i in enumerate(ids) if players[str(i)]['pos']==role];eq(cf(0,idx),ct);eq(cf(1,idx),low,high)
 for club in {p['team'] for p in players.values()}:eq(cf(0,[j for j,i in enumerate(ids) if players[str(i)]['team']==club]),0,3)
 for j in range(n):eq({n+j:1,j:-1},-np.inf,0);eq({2*n+j:1,n+j:-1},-np.inf,0)
 A=lil_matrix((len(rows),3*n))
 for k,r in enumerate(rows):
  for j,v in r.items():A[k,j]=v
 ub=np.ones(3*n);ub[n:2*n]=np.array(mins)>=m;ub[2*n:]=ub[n:2*n]
 # captain continues to use raw xP, form weight only on XI selection, tiny bench tie-break.
 c=-np.concatenate([scores*.0001,scores,raw])
 o=milp(c,integrality=np.ones(3*n),bounds=Bounds(np.zeros(3*n),ub),constraints=LinearConstraint(A.tocsr(),lo,hi),options={'time_limit':3,'mip_rel_gap':.005})
 if o.x is None:return None
 s=[i for j,i in enumerate(ids) if o.x[j]>.5];xi=[i for j,i in enumerate(ids) if o.x[n+j]>.5];cap=next(i for j,i in enumerate(ids) if o.x[2*n+j]>.5);return {'xi':xi,'bench':[i for i in s if i not in xi],'cap':cap,'cost':round(sum(players[str(i)]['price'] for i in s),1),'exact':o.status==0}
plans={}
for w in (0,25,55):
 for start in (19,20):
  for h in range(1,6):
   for m in (45,65):
    k=f'{start}-{h}-{m}-{w}';plans[k]=plan(start,h,m,w/100);print(k,plans[k] and plans[k]['cost'],flush=True)
d['formPlans']={k:v for k,v in plans.items() if not k.endswith('-0')}
d['plans']={k[:-2]:v for k,v in plans.items() if k.endswith('-0')}
p.write_text(json.dumps(d,separators=(',',':'),ensure_ascii=False))
print('Generated',len(plans))
