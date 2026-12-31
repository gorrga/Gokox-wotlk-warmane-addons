(function(root){
'use strict';
function valid(x){return Array.isArray(x?.picks)&&x.picks.length===15&&new Set(x.picks.map(p=>p.id)).size===15&&x.picks.every(p=>Number.isFinite(p.mult)&&p.mult>=0&&p.mult<=3)}
function calculate({league,picks,players,entry,xi,captain,mode='auto',scope='nearest',gw=19}){
 const ranks=[...(league?.rows||[])].sort((a,b)=>a.rank-b.rank||b.total-a.total),i=ranks.findIndex(r=>r.entry===entry);
 if(i<0||ranks.length<2)return {available:false};
 const me=ranks[i],actualMode=mode==='auto'?(i===0?'protect':'chase'):mode;
 const nearest=actualMode==='protect'?(ranks[i+1]||ranks[i-1]):(ranks[i-1]||ranks[i+1]);
 const targets=scope==='nearest'?[nearest]:ranks.filter(r=>r.entry!==entry),verified=targets.filter(r=>valid(picks[r.entry]));
 if(!verified.length)return {available:false,target:nearest,covered:0,total:targets.length,mode:actualMode};
 const xs=new Set(xi),own=id=>xs.has(id)?(id===captain?2:1):0;
 const counts=new Map();
 for(const r of verified)for(const p of picks[r.entry].picks){
  const a=counts.get(p.id)||{owned:0,scoring:0};a.owned++;a.scoring+=p.mult;counts.set(p.id,a)
 }
 const rows=Object.values(players).filter(p=>Number.isFinite(p.weeks?.[gw]?.[0])).map(p=>{
  const c=counts.get(p.id)||{owned:0,scoring:0},eo=c.scoring/verified.length,exposure=own(p.id)-eo,xp=p.weeks[gw][0];
  return {id:p.id,xp,minutes:p.weeks[gw][1],eo:100*eo,ownership:100*c.owned/verified.length,own:own(p.id),swing:exposure*xp,exposure};
 });
 const bySwing=(a,b)=>b.swing-a.swing||b.xp-a.xp||a.id-b.id;
 const risks=rows.filter(a=>a.exposure<0&&a.xp>0).sort((a,b)=>bySwing(b,a)).slice(0,8);
 const gains=rows.filter(a=>a.own>0&&a.exposure>0&&a.xp>0).sort(bySwing).slice(0,8);
 const candidates=rows.filter(a=>!a.own&&a.eo<=25&&a.minutes>=65&&players[a.id].status==='a'&&a.xp>=3.5).sort((a,b)=>b.xp*(1-b.eo/100)-a.xp*(1-a.eo/100)||b.xp-a.xp).slice(0,8);
 const eligible=rows.filter(a=>xs.has(a.id)&&a.minutes>=65&&players[a.id].status==='a').sort((a,b)=>b.xp-a.xp);
 const best=eligible[0],safe=best?eligible.filter(a=>a.xp>=best.xp-1).sort((a,b)=>actualMode==='protect'?b.eo-a.eo||b.xp-a.xp:a.eo-b.eo||b.xp-a.xp)[0]:null;
 return {available:true,mode:actualMode,scope,nearest,me,gap:Math.abs(me.total-nearest.total),covered:verified.length,total:targets.length,risks,gains,candidates,best,safe,estimatedSwing:rows.reduce((s,r)=>s+r.swing,0)};
}
const api={calculate,valid};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.GokoxStrategy=api
})(typeof globalThis==='undefined'?this:globalThis);
