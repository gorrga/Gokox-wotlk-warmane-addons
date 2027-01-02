// Gokox FPL v1.0.0; per-browser cache, no background network polling.
const VERSION='gokox-fpl-v1.0.12',SHELL=['./','index.html','smart.js','impact.js','strategy.js','snapshot.js','latest-feed.js','matchday.js','matchday-snapshot.js','football-live.js','vault.js','manifest.webmanifest','icon-192.png','icon-512.png'];
const scope=new URL(self.registration.scope);
const allowed=(r,kind)=>r.ok&&!r.redirected&&new URL(r.url).origin===scope.origin&&(!kind||r.headers.get('content-type')?.includes(kind));
self.addEventListener('install',event=>event.waitUntil((async()=>{
 const c=await caches.open(VERSION);
 await Promise.all(SHELL.map(async path=>{const req=new Request(new URL(path,scope),{cache:'reload'});const r=await fetch(req);if(allowed(r,path.endsWith('.png')?'image/':path.endsWith('.js')?'javascript':path==='./'||path==='index.html'?'text/html':null))await c.put(req,r);else throw new Error('App shell unavailable: '+path)}));
 // Warm the snapshot cache on first online installation after verifying JSON.
 try{const req=new Request(new URL('data.json',scope),{cache:'reload'}),r=await fetch(req);if(allowed(r,'application/json')){const d=await r.clone().json();if(d.players&&d.leagues&&d.draft)await c.put(req,r)}}catch{}
 await self.skipWaiting();
})()));
self.addEventListener('activate',event=>event.waitUntil((async()=>{for(const k of await caches.keys())if(k.startsWith('gokox-fpl-')&&k!==VERSION)await caches.delete(k);await self.clients.claim()})()));
self.addEventListener('fetch',event=>{
 const req=event.request,url=new URL(req.url);
 if(req.method!=='GET'||url.origin!==scope.origin||!url.pathname.startsWith(scope.pathname))return;
 const path=url.pathname.slice(scope.pathname.length),data=path==='data.json',navigate=req.mode==='navigate';
 if(!data&&!navigate&&!SHELL.includes(path)&&!/^crests\/[A-Z]{3}\.png$/.test(path))return;
 event.respondWith((async()=>{
  const c=await caches.open(VERSION);
  if(!data&&!navigate){const hit=await c.match(req);if(hit)return hit}
  try{
   const r=await fetch(req);
   // Authentication failures/redirects must never be replaced by private cached data.
   if(r.redirected||r.status===401||r.status===403)return r;
   if(allowed(r,data?'application/json':navigate?'text/html':path.endsWith('.png')?'image/':null))await c.put(req,r.clone());
   return r;
  }catch(e){
   const hit=await c.match(req)||(navigate?await c.match(new URL('index.html',scope)):null);
   return hit||new Response('Offline. Open the app online once to cache this view.',{status:503,headers:{'Content-Type':'text/plain'}});
  }
 })())
});
