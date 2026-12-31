(function(root){
'use strict';
// Differential impact from the viewed manager's perspective, against average of other loaded league members.
function validSquad(d){return Array.isArray(d?.picks)&&d.picks.length===15&&new Set(d.picks.map(p=>p.id)).size===15&&d.picks.every(p=>Number.isFinite(p.mult)&&p.mult>=0&&p.mult<=3)}
function calculate(league,picks,viewedId,points){
 const members=league?.rows||[],valid=members.filter(r=>validSquad(picks[r.entry])),mine=valid.find(r=>r.entry===viewedId),others=valid.filter(r=>r.entry!==viewedId);
 if(!mine||!others.length)return {differentials:[],threats:[],loaded:valid.length,total:members.length,available:false}
 const ids=new Set(),maps=valid.map(r=>{const p=new Map(picks[r.entry].picks.map(q=>[q.id,q]));for(const id of p.keys())ids.add(id);return {entry:r.entry,p}}),mineMap=maps.find(x=>x.entry===viewedId).p,otherMaps=maps.filter(x=>x.entry!==viewedId);
 let rows=[];
 for(const id of ids){
  const own=mineMap.get(id),myMult=own?.mult??0;
  const otherMult=otherMaps.reduce((s,x)=>s+(x.p.get(id)?.mult??0),0)/others.length;
  const impact=myMult-otherMult;
  if(Math.abs(impact)<1e-9)continue;
  const all=maps.map(x=>x.p.get(id)).filter(Boolean),owners=all.length,starters=all.filter(p=>p.mult>0).length,cap=all.filter(p=>p.mult===2).length,tc=all.filter(p=>p.mult===3).length;
  const raw=points[id],pts=typeof raw==='number'&&Number.isFinite(raw)?raw:null;
  rows.push({id,viewedOwn:!!own,viewedActive:myMult>0,myMult,otherMult,impact:impact*100,cap,tc,owners,starters,points:pts,gain:pts===null?null:impact*pts,teamCaptain:myMult>=2,loaded:valid.length,total:members.length})
 }
 return {differentials:rows.filter(x=>x.impact>0),threats:rows.filter(x=>x.impact<0),loaded:valid.length,total:members.length,available:true}
}
function sorted(rows,mode,players){
 return [...rows].sort((a,b)=>{
  const impact=Math.abs(b.impact)-Math.abs(a.impact),score=Math.abs(b.gain??0)-Math.abs(a.gain??0),captain=Number(b.teamCaptain)-Number(a.teamCaptain)||Number(b.cap+b.tc>0)-Number(a.cap+a.tc>0);
  if(mode==='swing'){const aSwing=a.gain===null?-Infinity:(a.impact>0?a.gain:-a.gain),bSwing=b.gain===null?-Infinity:(b.impact>0?b.gain:-b.gain);return (bSwing-aSwing)||impact||captain||String(players[a.id]?.name||'').localeCompare(String(players[b.id]?.name||''))}
  if(mode==='points')return (b.points??-Infinity)-(a.points??-Infinity)||impact||captain||String(players[a.id]?.name||'').localeCompare(String(players[b.id]?.name||''));
  return impact||captain||score||String(players[a.id]?.name||'').localeCompare(String(players[b.id]?.name||''));
 })
}
const api={calculate,sorted,validSquad};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.GokoxImpact=api;
})(typeof globalThis==='undefined'?this:globalThis);
