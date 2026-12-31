const fs=require('fs'),assert=require('node:assert/strict'),S=require('./dist/snapshot');
let data=fs.readFileSync('dist/data.json','utf8'),d=S.parse(data);assert(d.entry.id);assert(S.parse(data).players);
let bad=JSON.parse(data);bad.players[Object.keys(bad.players)[0]].colour='" onload="alert(1)';assert.throws(()=>S.parse(JSON.stringify(bad)));
assert.throws(()=>S.parse('{"__proto__": {}}'));
const fakeStorage=new Map();global.localStorage={getItem:k=>fakeStorage.get(k)||null,setItem:(k,v)=>fakeStorage.set(k,v),removeItem:k=>fakeStorage.delete(k)};
assert(S.save(data));assert.equal(S.load().entry.id,d.entry.id);S.clear();assert.equal(S.load(),null);
if(process.argv[2]){const p=S.parse(fs.readFileSync(process.argv[2],'utf8'));S.save(JSON.stringify(p));assert.equal(S.load().entry.id,p.entry.id);console.log('Personal snapshot validated with '+Object.keys(p.players).length+' players and '+p.leagues.length+' leagues.')}
console.log('Local import tests passed.')
