const assert=require('node:assert/strict'),L=require('./dist/football-live.js');
const p={1:{id:1,name:'Raya',club:'ARS',pos:'GK'},2:{id:2,name:'Ødegaard',club:'ARS',pos:'MID'},3:{id:3,name:'Haaland',club:'MCI',pos:'FWD'},4:{id:4,name:'Saka',club:'ARS',pos:'MID'},5:{id:5,name:'Gabriel',club:'ARS',pos:'DEF'},6:{id:6,name:'Silva',club:'MCI',pos:'MID'}};
let raw={home:'Arsenal',away:'Manchester City',home_slug:'arsenal',away_slug:'manchester-city',competition_slug:'english-premier-league',url:'/football/match/example/abcde12345/',time:'2027-01-01T15:00:00Z',status:'finished',status_text:'Finished',home_score:'1',away_score:'1'};
assert.equal(L.fixture(raw).hc,'ARS');assert.equal(L.fixture({...raw,competition_slug:'other'}),null);assert.equal(L.lookup('Martin Odegaard','ARS',p).id,2);assert.equal(L.lookup('Erling Haaland','ARS',p),null);
let lineup=(names)=>names.map(name=>({name}));
let detail=L.detail({match:{...raw,id:'abcde12345',incidents:[
{time:20,type:'Goal',side:'home',player:'Bukayo Saka',assist:'Martin Odegaard',is_goal:true,home_score:1,away_score:0},
{time:75,type:'Goal',side:'away',player:'Erling Haaland',is_goal:true,home_score:1,away_score:1},
{time:10,type:'Yellow card',side:'away',player:'Bernardo Silva',is_card:true},
{time:80,type:'Second yellow card',side:'away',player:'Bernardo Silva',is_card:true},
{time:65,type:'Substitution',side:'home',player_out:'Gabriel',player_in:'Other sub',is_sub:true}],
lineups:{confirmed:true,home_xi:lineup(['David Raya','Martin Odegaard','Bukayo Saka','Gabriel',...Array(7).fill('Unknown')]),away_xi:lineup(['Erling Haaland','Bernardo Silva',...Array(9).fill('Unknown')])}}});
let pts=L.estimate(detail,p);assert.equal(pts[4].goals,5);assert.equal(pts[2].assists,3);assert.equal(pts[3].goals,4);assert.equal(pts[6].cards,-3);assert.equal(pts[5].mins,65);assert.equal(pts[5].clean,4);assert.equal(pts[1].clean,0);assert.equal(pts[1].pts,2);
assert.equal(Object.keys(L.estimate({...detail,status:'upcoming'},p)).length,0);
assert.equal(L.lookup('Silva','MCI',{...p,7:{id:7,name:'Silva',club:'MCI',pos:'DEF'}}),null);
let noLineup=L.estimate({...detail,lineups:{confirmed:false}},p);assert.equal(noLineup[3].pts,4);assert.equal(noLineup[3].mins,null);
let inconsistent=L.estimate({...detail,hs:3},p);assert.equal(inconsistent[5].clean,0);
console.log('Live goal, assist, card, substitution, clean sheet, identity and coverage tests passed.');
