// Device-local encrypted snapshot, never part of public GitHub source or URL.
(function(root){
'use strict';
const KEY='gokox-fpl-vault-v1',ROUNDS=310000,MAX=6*1024*1024;
const b64=a=>{let s='';for(let i=0;i<a.length;i+=8192)s+=String.fromCharCode(...a.subarray(i,i+8192));return btoa(s)};
const unb64=s=>Uint8Array.from(atob(s),c=>c.charCodeAt(0));
function pinOK(pin){return typeof pin==='string'&&/^\d{5,12}$/.test(pin)}
function recordOK(r){return r&&r.format==='gokox-vault-1'&&r.iterations===ROUNDS&&typeof r.salt==='string'&&/^[A-Za-z0-9+/]{22}==$/.test(r.salt)&&typeof r.iv==='string'&&/^[A-Za-z0-9+/]{16}$/.test(r.iv)&&typeof r.cipher==='string'&&r.cipher.length>20&&r.cipher.length<=MAX&&/^[A-Za-z0-9+/]+={0,2}$/.test(r.cipher)}
async function key(pin,salt,usage){if(!pinOK(pin))throw Error('Enter a PIN with 5–12 digits.');const c=crypto.subtle;if(!c)throw Error('Open this app in a secure HTTPS browser.');let base=await c.importKey('raw',new TextEncoder().encode(pin),'PBKDF2',false,['deriveKey']);return c.deriveKey({name:'PBKDF2',salt,iterations:ROUNDS,hash:'SHA-256'},base,{name:'AES-GCM',length:256},false,[usage])}
async function seal(raw,pin){if(typeof raw!=='string'||raw.length>4*1024*1024)throw Error('Snapshot too large');let salt=crypto.getRandomValues(new Uint8Array(16)),iv=crypto.getRandomValues(new Uint8Array(12)),k=await key(pin,salt,'encrypt');let encrypted=await crypto.subtle.encrypt({name:'AES-GCM',iv},k,new TextEncoder().encode(raw));return {format:'gokox-vault-1',iterations:ROUNDS,salt:b64(salt),iv:b64(iv),cipher:b64(new Uint8Array(encrypted))}}
async function open(r,pin){if(!recordOK(r))throw Error('Invalid locked snapshot.');try{let k=await key(pin,unb64(r.salt),'decrypt'),buf=await crypto.subtle.decrypt({name:'AES-GCM',iv:unb64(r.iv)},k,unb64(r.cipher));return new TextDecoder().decode(buf)}catch{throw Error('Incorrect PIN or damaged backup.')}}
function put(r){if(!recordOK(r))throw Error('Invalid locked snapshot.');localStorage.setItem(KEY,JSON.stringify(r));localStorage.removeItem('gokox-fpl-personal-snapshot-v1');localStorage.removeItem('gokox-fpl-leagues')}
function get(){try{const r=JSON.parse(localStorage.getItem(KEY)||'null');return recordOK(r)?r:null}catch{return null}}
function clear(){for(let i=localStorage.length-1;i>=0;i--){let k=localStorage.key(i);if(k?.startsWith('gokox-matchday-v1-'))localStorage.removeItem(k)}localStorage.removeItem(KEY);localStorage.removeItem('gokox-fpl-personal-snapshot-v1');localStorage.removeItem('gokox-fpl-leagues')}
const api={KEY,pinOK,recordOK,seal,open,put,get,clear};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.GokoxVault=api
})(typeof globalThis==='undefined'?this:globalThis);
