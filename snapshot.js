// Local-only snapshot importer. No network upload or server-side storage.
(function(root){
'use strict';
const KEY='gokox-fpl-personal-snapshot-v1',MAX=4*1024*1024;
function validate(d){
 const fail=(m)=>{throw new Error('Invalid snapshot: '+m)};
 const obj=x=>!!x&&typeof x==='object'&&!Array.isArray(x),id=x=>Number.isSafeInteger(x)&&x>0,num=x=>typeof x==='number'&&Number.isFinite(x),label=x=>typeof x==='string'&&x.length<=300,ids=x=>Array.isArray(x)&&x.every(id);
 // No active markup, path escape or script fragments. All data used as HTML is escaped
 // or subsequently checked for the exact numeric/club/colour schema.
 let total=0;function walk(x,k='',depth=0){if(depth>16||++total>500000)fail('file too complex');if(x===null||typeof x==='boolean'||num(x))return;if(typeof x==='string'){if(x.length>3000||/[<>"&\x00-\x08\x0b\x0c\x0e-\x1f]/.test(x))fail('unsupported markup in text');if(x.includes("'")&&!['name','entry_name','manager','news','homeName','awayName'].includes(k))fail('unsafe attribute text');return}if(Array.isArray(x)){for(const y of x)walk(y,k,depth+1);return}if(obj(x)){for(const [a,b] of Object.entries(x)){if(['__proto__','constructor','prototype'].includes(a)||!/^[-A-Za-z0-9_]+$/.test(a))fail('unexpected key');walk(b,a,depth+1)}return}fail('unsupported value')}
 if(!obj(d))fail('expected a JSON object');walk(d);
 if(!obj(d.players)||Object.keys(d.players).length<15||Object.keys(d.players).length>1500||!obj(d.entry)||!id(d.entry.id)||!label(d.entry.name)||!num(d.entry.gwPoints)||!num(d.entry.points)||!num(d.entry.rank))fail('missing manager or players');
 const playerIds=new Set();
 for(const [k,p] of Object.entries(d.players)){
  if(!obj(p)||!id(p.id)||String(p.id)!==k||!label(p.name)||!id(p.team)||!['GK','DEF','MID','FWD'].includes(p.pos)||!(/^[A-Z]{3}$/.test(p.club))||!(/^#[a-fA-F0-9]{6}$/.test(p.colour))||!num(p.price)||!num(p.total)||!num(p.owned)||!num(p.form)||!obj(p.weeks))fail('player '+k);
  playerIds.add(p.id);
  for(const w of Object.values(p.weeks)){if(!Array.isArray(w)||!num(w[0])||!num(w[1])||!Array.isArray(w[3])||!w[3].every(f=>Array.isArray(f)&&/^[A-Z]{3}$/.test(f[0])&&typeof f[1]==='boolean'&&num(f[2])))fail('forecast '+k)}
  if(p.history&&!Object.values(p.history).every(x=>obj(x)&&Object.values(x).every(v=>v===null||num(v))))fail('player history');
 }
 const squad=(x)=>ids(x)&&x.length===15&&new Set(x).size===15&&x.every(i=>playerIds.has(i));
 if(!squad(d.draft)||!squad(d.old)||!d.draft.slice(0,11).includes(d.draftCap)||!d.old.slice(0,11).includes(d.oldCap)||!num(d.budget)||!label(d.deadline)||!Number.isFinite(Date.parse(d.deadline)))fail('invalid squad or deadline');
 if(!Array.isArray(d.leagues)||!d.leagues.length||!obj(d.picks)||!obj(d.live)||!Array.isArray(d.matches)||!Array.isArray(d.entry.memberships))fail('missing league data');
 for(const l of d.leagues){if(!obj(l)||!id(l.id)||!label(l.name)||!Array.isArray(l.rows)||!l.rows.some(x=>x.entry===d.entry.id))fail('league does not contain your team');for(const q of l.rows)if(!id(q.entry)||!label(q.entry_name)||!label(q.manager)||![q.rank,q.total,q.event_total].every(num))fail('league row')}
 for(const [k,q] of Object.entries(d.picks)){if(!Array.isArray(q.picks)||!q.picks.every(p=>id(p.id)&&playerIds.has(p.id)&&num(p.mult)&&id(p.position)&&typeof p.captain==='boolean'))fail('picks '+k)}
 for(const f of d.matches){if(!id(f.id)||!num(f.gw)||!(/^[A-Z]{3}$/.test(f.home))||!(/^[A-Z]{3}$/.test(f.away))||!label(f.homeName)||!label(f.awayName)||!id(f.h)||!id(f.a)||!label(f.date)||typeof f.finished!=='boolean'||(f.finished&&(!Array.isArray(f.score)||!f.score.every(num))))fail('match data');if(f.stats)for(const a of Object.values(f.stats))for(const rows of [a.h,a.a])if(!Array.isArray(rows)||!rows.every(x=>Array.isArray(x)&&id(x[0])&&num(x[1])))fail('match event')}
 for(const group of [d.plans,d.formPlans]){if(!obj(group))fail('missing plans');for(const p of Object.values(group))if(p!==null&&(!squad([...p.xi,...p.bench])||!p.xi.includes(p.cap)||!num(p.cost)))fail('invalid plan')}
 return d
}
function parse(raw){if(typeof raw!=='string'||raw.length>MAX)throw new Error('Snapshot is too large (4 MB maximum).');return validate(JSON.parse(raw))}
function save(raw){const data=parse(raw);localStorage.setItem(KEY,raw);localStorage.removeItem('gokox-fpl-leagues');return data}
function load(){const raw=localStorage.getItem(KEY);return raw?parse(raw):null}
function clear(){localStorage.removeItem(KEY);localStorage.removeItem('gokox-fpl-leagues')}
const api={KEY,MAX,validate,parse,save,load,clear};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.GokoxSnapshot=api
})(typeof globalThis==='undefined'?this:globalThis);
