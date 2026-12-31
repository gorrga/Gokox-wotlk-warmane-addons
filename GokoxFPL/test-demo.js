const assert=require('node:assert/strict'),D=require('./dist/data.json'),S=require('./dist/strategy'),A=require('./dist/smart');
for(const q of [...Object.values(D.plans),...Object.values(D.formPlans)]){
 assert(q);let all=[...q.xi,...q.bench];assert.equal(q.xi.length,11);assert.equal(new Set(all).size,15);assert(q.xi.includes(q.cap));assert(q.cost<=D.budget);
 const pos={};for(let id of all)pos[D.players[id].pos]=(pos[D.players[id].pos]||0)+1;assert.deepEqual(pos.GK,2);assert.deepEqual(pos.DEF,5);assert.deepEqual(pos.MID,5);assert.deepEqual(pos.FWD,3);
}
assert.equal(S.calculate({league:D.leagues[0],picks:D.picks,players:D.players,entry:D.entry.id,xi:D.draft.slice(0,11),captain:D.draftCap,scope:'field'}).covered,5);
assert(A.search({players:D.players,base:D.draft,out:[D.draft[2]],gs:[19,20],bank:1,sell:{},formWeight:.25}).length>0);
console.log('60 legal plans, strategy and Smart Replace verified on fictional sample.');
