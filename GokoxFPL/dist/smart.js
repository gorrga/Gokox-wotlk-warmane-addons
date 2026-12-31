// Gokox FPL smart replacement engine: exact joint incoming cumulative points objective.
(function(root){
'use strict';
const points=(p,gs)=>gs.reduce((s,g)=>s+Number(p.weeks?.[g]?.[0]||0),0);
const minutes=(p,gs)=>gs.reduce((s,g)=>s+Number(p.weeks?.[g]?.[1]||0),0)/gs.length;
function formEquivalent(p){let r=[16,17,18].map(g=>p.history?.[g]);if(r.some(x=>!x||x.pts==null||x.mins==null))return null;let pts=r.reduce((s,x,i)=>s+x.pts*(i+1),0)/6,m=r.reduce((s,x,i)=>s+Math.min(90,x.mins)*(i+1),0)/6;return Math.round(90*Math.max(0,Math.min(1,pts/10))+10*Math.max(0,Math.min(1,m/90)))/10}
function decision(p,gs,weight=0){let xp=points(p,gs),f=formEquivalent(p),w=Math.min(1,Math.max(0,weight));return f==null?xp:(1-w)*xp+w*f*gs.length}
const tenths=n=>Math.round(Number(n)*10);
const roleOrder=['GK','DEF','MID','FWD'];
function search({players,base,out,gs,bank,sell,minMinutes=65,maxPlans=3,excludeFlagged=true,formWeight=0}){
 if(!Array.isArray(out)||out.length<1||out.length>3||new Set(out).size!==out.length||out.some(i=>!base.includes(i)))return [];
 if(!Array.isArray(gs)||!gs.length||!Number.isFinite(Number(bank))||Number(bank)<0)return [];
 let budget=tenths(bank)+out.reduce((s,id)=>s+tenths(sell?.[id]??players[id].price),0);
 let retained=base.filter(id=>!out.includes(id)),clubCount={},used=new Set();
 for(const i of retained){const club=players[i].team;clubCount[club]=(clubCount[club]||0)+1;}
 let slots=out.slice().sort((a,b)=>roleOrder.indexOf(players[a].pos)-roleOrder.indexOf(players[b].pos)||a-b);
 let pools={};for(const pos of new Set(slots.map(i=>players[i].pos))){
  pools[pos]=Object.values(players).filter(p=>p.pos===pos&&!base.includes(p.id)&&(!excludeFlagged||p.status==='a')&&gs.every(g=>p.weeks?.[g]&&p.weeks[g][1]>=minMinutes)&&clubCount[p.team]!==3).map(p=>({id:p.id,club:p.team,cost:tenths(p.price),points:points(p,gs),rank:decision(p,gs,formWeight),min:minutes(p,gs)})).filter(p=>p.cost<=budget).sort((a,b)=>b.rank-a.rank||a.cost-b.cost||a.id-b.id);
  if(!pools[pos].length)return [];
 }
 let best=[],chosen=[],seen=new Set();let outPts=out.reduce((s,i)=>s+points(players[i],gs),0),outDecision=out.reduce((s,i)=>s+decision(players[i],gs,formWeight),0);
 function consider(sum,cost){
  const ids=chosen.map(x=>x.id),key=ids.slice().sort((a,b)=>a-b).join(',');
  if(seen.has(key))return;seen.add(key);
  let raw=chosen.reduce((s,p)=>s+p.points,0);let entry={in:ids,out:slots.slice(),cost:cost/10,budget:budget/10,left:(budget-cost)/10,points:raw,outPts,gain:raw-outPts,decision:sum,outDecision,decisionGain:sum-outDecision};
  best.push(entry);best.sort((a,b)=>b.decision-a.decision||a.cost-b.cost||a.in.join(',').localeCompare(b.in.join(',')));if(best.length>maxPlans)best.pop();
 }
 // The upper bound ignores positional duplicate, cost, and club conflicts, so it never eliminates a valid higher-scoring combination.
 let upper=new Array(slots.length+1).fill(0),lowerPrice=new Array(slots.length+1).fill(0);
 for(let d=slots.length-1;d>=0;d--){let pool=pools[players[slots[d]].pos];upper[d]=upper[d+1]+pool[0].rank;lowerPrice[d]=lowerPrice[d+1]+Math.min(...pool.map(p=>p.cost));}
 function dfs(d,sum,cost,lastIdx){
  if(d===slots.length){consider(sum,cost);return}
  if(cost+lowerPrice[d]>budget)return;
  if(best.length===maxPlans&&sum+upper[d]<best[best.length-1].decision-1e-8)return;
  let pos=players[slots[d]].pos,prior=d>0&&players[slots[d-1]].pos===pos,pool=pools[pos],from=prior?lastIdx+1:0;
  for(let idx=from;idx<pool.length;idx++){
   let p=pool[idx];
   if(best.length===maxPlans&&sum+p.rank+upper[d+1]<best[best.length-1].decision-1e-8)break;
   if(used.has(p.id)||cost+p.cost+lowerPrice[d+1]>budget||(clubCount[p.club]||0)>=3)continue;
   chosen.push(p);used.add(p.id);clubCount[p.club]=(clubCount[p.club]||0)+1;
   dfs(d+1,sum+p.rank,cost+p.cost,idx);
   chosen.pop();used.delete(p.id);clubCount[p.club]--;
  }
 }
 dfs(0,0,0,-1);return best;
}
function bestXI(players,squad,g,minMinutes=65,formWeight=0){
 let by={};for(let pos of roleOrder)by[pos]=squad.filter(i=>players[i].pos===pos).sort((a,b)=>decision(players[b],[g],formWeight)-decision(players[a],[g],formWeight)||minutes(players[b],[g])-minutes(players[a],[g])||a-b);
 let best=null;
 for(let d=3;d<=5;d++)for(let m=2;m<=5;m++){let f=10-d-m;if(f<1||f>3)continue;
  if(by.GK.length<1||by.DEF.length<d||by.MID.length<m||by.FWD.length<f)continue;
  let xi=[by.GK[0],...by.DEF.slice(0,d),...by.MID.slice(0,m),...by.FWD.slice(0,f)];
  let rank=xi.slice().sort((a,b)=>points(players[b],[g])-points(players[a],[g])||minutes(players[b],[g])-minutes(players[a],[g])||a-b);
  let eligible=rank.filter(i=>minutes(players[i],[g])>=minMinutes&&players[i].status==='a');
  let captain=eligible[0]??rank[0],vice=eligible.find(i=>i!==captain)??rank.find(i=>i!==captain);
  let raw=xi.reduce((s,i)=>s+points(players[i],[g]),0)+points(players[captain],[g]);let total=xi.reduce((s,i)=>s+decision(players[i],[g],formWeight),0)+points(players[captain],[g]);
  if(!best||total>best.points+1e-8)best={xi,captain,vice,points:total,rawPoints:raw,rank:[...eligible,...rank.filter(i=>!eligible.includes(i))],risk:!eligible.length};
 }
 return best;
}
function evaluate(players,squad,gs,minMinutes=65,formWeight=0){return gs.reduce((s,g)=>s+(bestXI(players,squad,g,minMinutes,formWeight)?.points||0),0)}
const api={search,bestXI,evaluate,points,minutes,formEquivalent,decision};
if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.GokoxSmart=api;
})(typeof globalThis==='undefined'?this:globalThis);
