// SportScore developer API - free app use with visible attribution.
// https://sportscore.com/developers/football-api/ and https://sportscore.com/developers/terms/
// Official match events are distinct from provisional fantasy estimates.
(function(root){
'use strict';
const BASE='https://sportscore.com',TTL=60000,STORE='gokox-football-cache-v1',LEAGUE='english-premier-league';
const slugClub={'arsenal':'ARS','aston-villa':'AVL','bournemouth-afc':'BOU','afc-bournemouth':'BOU','bournemouth':'BOU','brentford':'BRE','brighton-hove-albion':'BHA','brighton':'BHA','chelsea':'CHE','coventry-city':'COV','crystal-palace':'CRY','everton':'EVE','fulham':'FUL','hull-city':'HUL','ipswich-town':'IPS','ipswich':'IPS','leeds-united':'LEE','leeds':'LEE','liverpool':'LIV','manchester-city':'MCI','manchester-united':'MUN','newcastle-united':'NEW','nottingham-forest':'NFO','sunderland':'SUN','tottenham-hotspur':'TOT','tottenham':'TOT'};
const trim=(s,n=100)=>typeof s==='string'?s.trim().slice(0,n):'';
const norm=s=>String(s||'').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replaceAll('ø','o').replaceAll('ł','l').replaceAll('ß','ss').replace(/[^a-z0-9]+/g,' ').trim();
const num=v=>v===null||v===undefined||v===''?null:Number.isFinite(Number(v))?Number(v):null;
const validDate=s=>/^\d{4}-\d{2}-\d{2}$/.test(s)&&!isNaN(Date.parse(s+'T00:00:00Z'));
const day=t=>new Date(t).toISOString().slice(0,10);
const club=(slug,name)=>slugClub[slug]||slugClub[norm(name).replace(/ /g,'-')]||'';
const gameId=r=>trim(r.id,40)||((r.url||'').match(/\/([a-z0-9]{8,40})\/$/)||[])[1]||'';
function fixture(r){const id=gameId(r),time=trim(r.time,40),hc=club(r.home_slug,r.home),ac=club(r.away_slug,r.away);if(!/^[a-z0-9]{8,40}$/i.test(id)||!Number.isFinite(Date.parse(time))||!hc||!ac||hc===ac||r.competition_slug!==LEAGUE)return null;return {id,time,hc,ac,home:trim(r.home),away:trim(r.away),hs:num(r.home_score),as:num(r.away_score),status:trim(r.status,35),statusText:trim(r.status_text,70),minute:num(r.live_minute)}}
function incidents(a){if(!Array.isArray(a))return [];return a.slice(0,220).map(x=>({minute:num(x.time),type:trim(x.type,55),side:['home','away'].includes(x.side)?x.side:'',player:trim(x.player),in:trim(x.player_in),out:trim(x.player_out),assist:trim(typeof x.assist==='string'?x.assist:x.assist?.name||x.assist_player||x.assistant),goal:x.is_goal===true,card:x.is_card===true,sub:x.is_sub===true,hs:num(x.home_score),as:num(x.away_score)})).filter(x=>x.minute!==null&&x.type&&x.side)}
function lineup(x){const a=Array.isArray(x)?x:[];return a.slice(0,25).map(o=>trim(o.name)).filter(Boolean)}
function detail(r){let m=r?.match,f=fixture(m||{});if(!f)return null;let l=m.lineups||{};return {...f,events:incidents(m.incidents),lineups:{confirmed:l.confirmed===true,home:lineup(l.home_xi),away:lineup(l.away_xi),homeBench:lineup(l.home_subs),awayBench:lineup(l.away_subs)},stats:Array.isArray(m.stats)?m.stats.slice(0,24).map(s=>({label:trim(s.label,50),home:num(s.home),away:num(s.away),suffix:trim(s.suffix,5)})):[],updated:trim(r.updated,40)}}
function lookup(name,c,players){
 const n=norm(name);if(!n||!c)return null;
 const pool=Object.values(players||{}).filter(p=>p.club===c);
 const exact=pool.filter(p=>norm(p.name)===n);if(exact.length===1)return exact[0];if(exact.length>1)return null;
 const parts=n.split(' '),first=parts[0],candidates=pool.filter(p=>{const q=norm(p.name);if(!q)return false;const t=q.split(' ');if(t.length>1&&t[0].length===1)return first.startsWith(t[0])&&n.endsWith(' '+t.slice(1).join(' '));return n.endsWith(' '+q)||n.startsWith(q+' ')});
 return candidates.length===1?candidates[0]:null;
}
const goalValue={GK:10,DEF:6,MID:5,FWD:4};
const concluded=s=>/^(finished|ft|ended|full.?time|after.?extra.?time)$/i.test(s);
const live=s=>!concluded(s)&&!/^(upcoming|not.?started|scheduled|postponed|cancelled|abandoned)$/i.test(s);
function estimate(m,players){
 const points={},seed=(p)=>p&&(points[p.id]||(points[p.id]={pts:0,mins:null,appearance:0,goals:0,assists:0,cards:0,clean:0,conceded:0,extras:0,events:[],known:true}));
 const which=s=>s==='home'?m.hc:m.ac,other=s=>s==='home'?m.ac:m.hc;
 const played=concluded(m.status)||live(m.status);if(!played)return points;
 const now=concluded(m.status)?90:Math.max(0,Math.min(90,m.minute??0));let tracked={};
 const minutes=t=>Math.max(0,Math.min(90,t));
 let completeLineup=m.lineups?.confirmed&&m.lineups.home.length===11&&m.lineups.away.length===11;
 if(completeLineup){
  for(const side of ['home','away']){
   let c=which(side);
   for(const name of m.lineups[side]){let p=lookup(name,c,players);if(p){tracked[p.id]={p,side,in:0,out:now,red:false};seed(p)}}
   for(const e of m.events.filter(x=>x.side===side&&(/substitution/i.test(x.type)||x.sub))){
    const out=lookup(e.out,c,players),into=lookup(e.in,c,players),t=Math.min(now,minutes(e.minute));
    if(out&&tracked[out.id])tracked[out.id].out=t;
    if(into){tracked[into.id]={p:into,side,in:t,out:now,red:false};seed(into)}
   }
  }
 }
 let goals=[],red=new Set(),yellow=new Set(),eventAssists=new Set(),lastHome=0,lastAway=0;
 for(const ev of m.events){const ty=ev.type.toLowerCase(),c=which(ev.side),ownGoal=/own goal/.test(ty);
  let p=lookup(ev.player,ownGoal?other(ev.side):c,players);
  if(ownGoal&&p==null)p=lookup(ev.player,c,players);
  const q=seed(p),label=ev.minute+"' "+ev.type;
  const isGoal=(ev.goal||/^(goal|penalty goal|goal \(penalty\)|own goal|penalty scored)$/.test(ty))&&!/missed|cancel|disallow/.test(ty);
  if(isGoal){if(q){q.goals+=ownGoal?-2:goalValue[p.pos]||0;q.events.push(label)}
   if(ev.hs!==null&&ev.as!==null&&ev.hs+ev.as===lastHome+lastAway+1){let conceded=ev.hs>lastHome?'away':'home';goals.push({side:conceded,minute:minutes(ev.minute)});lastHome=ev.hs;lastAway=ev.as;}
   else {goals.push({side:ev.side==='home'?'away':'home',minute:minutes(ev.minute)});if(ev.side==='home')lastHome++;else lastAway++;}
   if(ev.assist){let a=lookup(ev.assist,c,players);if(a&&a.id!==p?.id){let ar=seed(a),k=ev.minute+':'+a.id;if(!eventAssists.has(k)){ar.assists+=3;ar.events.push(ev.minute+"' assist (provider)");eventAssists.add(k)}}}
  }
  if(!q)continue;
  if(/red card|second yellow|yellow red/.test(ty)){red.add(p.id);if(tracked[p.id]){tracked[p.id].out=Math.min(tracked[p.id].out,minutes(ev.minute));tracked[p.id].red=true}q.events.push(label)}
  else if(/yellow card/.test(ty)){yellow.add(p.id);q.events.push(label)}
  if(/penalty.*miss/.test(ty)){q.extras-=2;q.events.push(label)}
  if(/penalty.*sav/.test(ty)&&p.pos==='GK'){q.extras+=5;q.events.push(label)}
  if(ty==='assist'){let key=ev.minute+':'+p.id;if(!eventAssists.has(key)){q.assists+=3;q.events.push(label);eventAssists.add(key)}}
 }
 // Only estimate clean sheet/conceded when the timeline accounts for the reported score.
 const goalTimeline=Number.isInteger(m.hs)&&Number.isInteger(m.as)&&goals.length===m.hs+m.as&&lastHome===m.hs&&lastAway===m.as;
 for(let id of Object.keys(tracked)){const x=tracked[id],q=points[id],p=x.p;q.mins=Math.max(0,x.out-x.in);q.appearance=q.mins>=60?2:q.mins>0?1:0;let exposure=goals.filter(g=>g.side===x.side&&g.minute>=x.in&&(x.red||g.minute<=x.out)).length;
  if(goalTimeline){if(q.mins>=60&&exposure===0)q.clean=p.pos==='GK'||p.pos==='DEF'?4:p.pos==='MID'?1:0;if((p.pos==='DEF'||p.pos==='GK')&&q.mins>0)q.conceded=-Math.floor(exposure/2)}
 }
 for(const [id,q] of Object.entries(points)){q.cards=red.has(+id)?-3:yellow.has(+id)?-1:0;q.pts=q.appearance+q.goals+q.assists+q.cards+q.clean+q.conceded+q.extras}
 return points;
}
const api={fixture,detail,lookup,estimate,concluded,live,validDate,day};
if(typeof module!=='undefined'&&module.exports){module.exports=api;return}
let model,personal=false,selected=day(Date.now()),automatic=true,dateCache={},detailCache={},errors={},lastTry={},busy=false,timer=null,lastLoaded=0;
const e=x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const attribution='<a href="https://sportscore.com/" target="_blank" rel="noopener noreferrer nofollow">Powered by SportScore</a>';
function saveCache(){try{let keep=Object.entries(dateCache).sort((a,b)=>b[0].localeCompare(a[0])).slice(0,10);const keepIds=new Set(keep.flatMap(([d,x])=>x.matches.map(m=>m.id)));localStorage.setItem(STORE,JSON.stringify({days:Object.fromEntries(keep),details:Object.fromEntries(Object.entries(detailCache).filter(([k])=>keepIds.has(k)))}))}catch{}}
function init(d,p){model=d;personal=p;selected=day(Date.now());automatic=true;try{const q=JSON.parse(localStorage.getItem(STORE)||'{}');dateCache=q.days||{};detailCache=q.details||{}}catch{dateCache={};detailCache={}}start();void refresh(false)}
function start(){clearInterval(timer);timer=null;if(!document.hidden)timer=setInterval(()=>refresh(false),TTL)}
document.addEventListener('visibilitychange',()=>{start();if(!document.hidden&&model)void refresh(false)});
async function request(path){const c=new AbortController,t=setTimeout(()=>c.abort(),12000);try{const r=await fetch(BASE+path,{mode:'cors',credentials:'omit',referrerPolicy:'no-referrer',signal:c.signal});if(!r.ok)throw Error('HTTP '+r.status);let j=await r.json();return j}finally{clearTimeout(t)}}
function relevantGW(now=Date.now()){if(!personal||!Array.isArray(model?.matches))return null;let ds=model.matches.filter(f=>{let time=Date.parse(f.date);return Number.isFinite(time)&&time<=now+6*3600000&&time>=now-5*86400000}).sort((a,b)=>b.gw-a.gw);return ds[0]?.gw??null}
function daysForGW(gw){return [...new Set((model?.matches||[]).filter(f=>f.gw===gw).map(f=>f.date.slice(0,10)))].filter(validDate).sort()}
function fixtureWeek(f){if(!personal||!model?.matches)return null;const x=model.matches.filter(m=>m.home===f.hc&&m.away===f.ac&&Math.abs(Date.parse(m.date)-Date.parse(f.time))<36*3600000);return x.length===1?x[0].gw:null}
function weekPoints(gw){let result={};if(!personal||!model||!Number.isInteger(gw))return result;for(const {match} of Object.values(detailCache)){if(fixtureWeek(match)!==gw)continue;let est=estimate(match,model.players);for(const [id,r] of Object.entries(est)){let q=result[id]||(result[id]={pts:0,mins:null,events:[],goals:0,assists:0,cards:0,appearance:0,clean:0,conceded:0,extras:0});for(const k of ['pts','goals','assists','cards','appearance','clean','conceded','extras'])q[k]+=r[k];if(r.mins!==null)q.mins=(q.mins??0)+r.mins;q.events.push(...r.events)}}return result}
async function refresh(force=false){if(!model||busy||document.hidden)return;const today=day(Date.now());if(automatic)selected=today;
 let gw=relevantGW(),days=Array.from(new Set([selected,...(gw?daysForGW(gw).filter(d=>d<=today):[])]));if(force===true&&Date.now()-lastLoaded<30000)return;
 busy=true;lastLoaded=Date.now();update();try{
 for(const date of days){if(!validDate(date))continue;let rec=dateCache[date],past=date<today;const ttl=past?6*3600000:date>today?15*60000:TTL;
  if((!rec||Date.now()-rec.checked>=ttl||force===true)&&Date.now()-(lastTry[date]||0)>=TTL){lastTry[date]=Date.now();try{const data=await request('/api/v1/fixtures/?sport=football&date='+date+'&competition='+LEAGUE);if(!Array.isArray(data.matches))throw Error('Unexpected fixture response');const ms=data.matches.map(fixture).filter(Boolean);if(data.matches.length&&!ms.length)throw Error('No recognizable Premier League fixtures');dateCache[date]={matches:ms,checked:Date.now()};delete errors[date]}catch(err){errors[date]=err.message}}
 }
 let items=[];for(const date of days){for(const f of dateCache[date]?.matches||[]){if(!concluded(f.status)&&!live(f.status))continue;const old=detailCache[f.id],ttl=concluded(f.status)?(date===today?10*60000:12*3600000):TTL;if(old&&Date.now()-old.checked<ttl&&!(concluded(f.status)&&!concluded(old.match.status)))continue;if(Date.now()-(lastTry[f.id]||0)<TTL)continue;lastTry[f.id]=Date.now();items.push(f)}}
 for(let i=0;i<items.length;i+=3){await Promise.all(items.slice(i,i+3).map(async f=>{try{let m=detail(await request('/api/widget/match/?sport=football&id='+encodeURIComponent(f.id)));if(!m||m.id!==f.id||m.hc!==f.hc||m.ac!==f.ac)throw Error('Fixture identity mismatch');detailCache[f.id]={match:m,checked:Date.now()};delete errors[f.id]}catch(err){errors[f.id]=err.message}}))}
 saveCache();
 }finally{busy=false;update();if(root.GokoxMatchday?.refreshFootball)root.GokoxMatchday.refreshFootball()}}
function pickDate(v){if(validDate(v)){selected=v;automatic=v===day(Date.now());update();void refresh(false)}}
function adjust(n){let t=new Date(selected+'T12:00:00Z');t.setUTCDate(t.getUTCDate()+n);pickDate(day(t))}
function mySquad(gw){if(!personal||!model)return null;if(gw===19)return {xi:model.draft.slice(0,11),bench:model.draft.slice(11),cap:model.draftCap};if(gw===18)return {xi:model.old.slice(0,11),bench:model.old.slice(11),cap:model.oldCap};return null}
function personalSummary(gw){const picks=mySquad(gw);if(!picks)return '';const points=weekPoints(gw),has=picks.xi.filter(id=>points[id]);if(!has.length)return '<p class="source">No mapped player events for your XI yet. Your confirmed FPL points are unchanged.</p>';let total=has.reduce((a,id)=>a+points[id].pts*(picks.cap===id?2:1),0);return '<div class="lf-own"><div class="topline"><b>My XI · GW'+gw+' event estimate</b><strong>'+total+' pts*</strong></div><p class="source">'+has.length+'/11 starters with mapped events or minutes · captain multiplier included</p><div class="lf-player-list">'+has.map(id=>{let p=model.players[id],q=points[id];return '<div><b>'+e(p.name)+(id===picks.cap?' (C)':'')+'</b><span>'+e(q.events.slice(-2).join(' · ')|| (q.mins!==null?q.mins+' min':'Recorded'))+'</span><strong>'+q.pts*(id===picks.cap?2:1)+'</strong></div>'}).join('')+'</div><p class="source">* Partial estimate. FPL-specific assists, bonus, saves and defensive contributions may be missing. No autosubs until verified via Matchday sync. '+attribution+'</p></div>'}
function eventText(x){return e(x.minute)+"′ "+e(x.type)+(x.player?' · '+e(x.player):x.in||x.out?' · '+e(x.in)+' on / '+e(x.out)+' off':'')+(x.assist?' (assist '+e(x.assist)+')':'')}
function row(m,full){const det=detailCache[m.id]?.match,f=det||m,picks=mySquad(fixtureWeek(f)),ids=new Set(picks?.xi||[]);let latest=(det?.events||[]).filter(x=>!x.sub&&/goal|card|penalty|assist/i.test(x.type)).slice(-3).reverse();let eventHtml=latest.map(x=>{let p=personal?lookup(x.player,x.side==='home'?f.hc:f.ac,model.players):null;return '<div class="lf-event '+(p&&ids.has(p.id)?'lf-owned':'')+'">'+eventText(x)+(p&&ids.has(p.id)?' · My XI':'')+'</div>'}).join('');return '<article class="lf-match"><button class="lf-score" onclick="GokoxFootball.match(\''+f.id+'\')"><span>'+e(f.home)+'</span><strong>'+ (f.hs!==null&&f.as!==null?f.hs+' – '+f.as:new Date(f.time).toLocaleTimeString(undefined,{hour:'2-digit',minute:'2-digit'}))+'</strong><span>'+e(f.away)+'</span></button><p class="lf-meta '+(live(f.status)?'green':'')+'">'+e(f.statusText||f.status)+(f.minute!==null&&live(f.status)?' · '+f.minute+'′':'')+'</p>'+eventHtml+'</article>'}
function panel(where){return '<section id="football-live-panel" class="panel section" data-location="'+where+'"></section>'}
function update(){let p=document.getElementById('football-live-panel');if(!p||!model)return;const full=p.dataset.location==='matches',rec=dateCache[selected],ms=rec?.matches||[],err=errors[selected],gw=relevantGW()||fixtureWeek(ms[0]||{})||null,now=selected===day(Date.now());p.innerHTML='<div class="topline"><h2 style="margin:0">Live football updates</h2><span class="pill">'+(busy?'Refreshing…':now?'60 sec refresh':'Date view')+'</span></div><div class="lf-controls"><button aria-label="Previous date" onclick="GokoxFootball.adjust(-1)">‹</button><input type="date" aria-label="Live match date" value="'+selected+'" onchange="GokoxFootball.pickDate(this.value)"><button aria-label="Next date" onclick="GokoxFootball.adjust(1)">›</button><button class="secondary" onclick="GokoxFootball.refresh(true)">Refresh</button></div><p class="subtle">'+(rec?'Checked '+new Date(rec.checked).toLocaleTimeString(undefined,{hour:'2-digit',minute:'2-digit'})+(err?' · refresh failed; showing cached scores':''):err?'Feed unavailable: '+e(err):busy?'Loading matches…':'Awaiting first update.')+'</p>'+(ms.length?ms.slice(0,full?20:3).map(m=>row(m,full)).join(''):'<p class="notice">'+(busy?'Loading live football…':rec?'No Premier League matches on this date.':'No verified fixtures yet.')+'</p>')+(ms.length>3&&!full?'<button class="secondary sr-full" onclick="go(\'matches\')">All '+ms.length+' matches</button>':'')+(personal&&gw?personalSummary(gw):'')+'<div class="source">'+attribution+' · Independently reported football data, refreshes while app is open. Official FPL totals and bonus use the separate FPL statistics/manual feed.</div>'}
async function match(id){let m=detailCache[id]?.match;if(!m){let f=Object.values(dateCache).flatMap(q=>q.matches).find(x=>x.id===id);if(!f)return;modal('<h2>'+e(f.home)+' – '+e(f.away)+'</h2><p>'+e(f.statusText)+'</p><p class="source">Match events will appear when available. '+attribution+'</p>',{kind:'football-live'});return}
 const html='<h2>'+e(m.home)+' '+m.hs+' – '+m.as+' '+e(m.away)+'</h2><p class="subtle">'+e(m.statusText)+'</p><h3>Match events</h3>'+m.events.map(x=>'<div class="lf-event">'+eventText(x)+'</div>').join('')+'<h3>Lineups</h3><div class="grid2"><div><b>'+e(m.home)+'</b>'+m.lineups.home.map(x=>'<p class="source">'+e(x)+'</p>').join('')+'</div><div><b>'+e(m.away)+'</b>'+m.lineups.away.map(x=>'<p class="source">'+e(x)+'</p>').join('')+'</div></div><p class="source">'+attribution+'</p>';modal(html,{kind:'football-live'})
}
root.GokoxFootball={...api,init,refresh,update,panel,pickDate,adjust,match,weekPoints,attribution,daysForGW}
})(typeof globalThis==='undefined'?this:globalThis);
