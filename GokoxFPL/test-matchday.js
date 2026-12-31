const assert=require('node:assert/strict'),m=require('./dist/matchday.js'),d=require('./dist/data.json'),P=d.players;
let all=Object.values(P),ids=pos=>all.filter(x=>x.pos===pos).map(x=>x.id);
let g=ids('GK'),def=ids('DEF'),mid=ids('MID'),fw=ids('FWD');
let s={xi:[g[0],...def.slice(0,3),...mid.slice(0,4),...fw.slice(0,3)],bench:[g[1],mid[4],def[3],def[4]],captain:fw[0],vice:mid[0],base:1168,hits:4,chip:'none'};
m.validateSquad(s,P);let p=Object.fromEntries([...s.xi,...s.bench].map(x=>[x,{pts:2,mins:90}]));
let r=m.score(s,p,P);assert.equal(r.gross,24);assert.equal(r.net,20);assert.equal(r.total,1188);assert.equal(r.settled,false);
assert.equal(m.score({...s,chip:'3xc'},p,P).gross,26);assert.equal(m.score({...s,chip:'bboost'},p,P).gross,32);
assert.throws(()=>m.validateSquad({...s,vice:s.captain},P));assert.throws(()=>m.validateSquad({...s,bench:s.bench.slice().reverse()},P));assert.throws(()=>m.validateSquad({...s,hits:3},P));
let incomplete={...p};delete incomplete[fw[0]];r=m.score(s,incomplete,P,true);assert.equal(r.missing,1);assert.equal(r.settled,false);
let dp={...p,[g[0]]:{pts:0,mins:0},[fw[0]]:{pts:0,mins:0},[def[0]]:{pts:0,mins:0},[g[1]]:{pts:6,mins:90},[mid[4]]:{pts:5,mins:90},[def[3]]:{pts:6,mins:90},[def[4]]:{pts:4,mins:90}};
r=m.score(s,dp,P,true);assert.equal(r.settled,true);assert.equal(r.cap,s.vice);assert(r.autosubs.some(a=>a[0]===g[0]&&a[1]===g[1]));assert(r.autosubs.some(a=>a[1]===def[3]));assert(r.autosubs.some(a=>a[1]===mid[4]));
assert(m.legalXI(Object.keys(r.mult).map(Number),P));assert.equal(m.score(s,{...dp,[g[0]]:{pts:0,mins:null}},P,true).settled,false);
let feed={gw:19,players:[{id:fw[0],name:P[fw[0]].name,gwPoints:10},{id:fw[1],name:'wrong name',gwPoints:4}]};
assert.equal(Object.keys(m.feedPoints(feed,19,P,false)).length,0);assert.equal(Object.keys(m.feedPoints(feed,20,P,true)).length,0);assert.equal(m.feedPoints(feed,19,P,true)[fw[0]].pts,10);assert.equal(m.feedPoints(feed,19,P,true)[fw[1]],undefined);
console.log('Matchday tests: formation, captain, chips, transfer hit, autosubs, partial coverage, gameweek and player identity checks passed.')
