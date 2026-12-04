import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {onRequest} from '../functions/keys/[username].js';

const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFNuxpFhfdxpLAnGJXbsqMCcmX9trkvB8fUfOOrzmeXX ly2u';
const another = 'ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQC1 sample';
let n = 0, calls = [];
let mock;
globalThis.fetch = async (url, options) => {calls.push({url, options}); return mock(url, options);};
async function run(name, fn) {calls = []; await fn(); console.log(`PASS relay ${++n} ${name}`);}
const request = (username = 'ly2u', method = 'GET') => onRequest({request: new Request('https://ly2u.com/keys/ly2u', {method, headers:{Authorization:'secret', Cookie:'private'}}), params:{username}});
const origin = (body, status = 200, headers = {}) => new Response(body, {status, headers});
function safeHeaders(r) {assert.match(r.headers.get('cache-control'), /no-store/); assert.equal(r.headers.get('x-content-type-options'), 'nosniff'); assert.match(r.headers.get('content-type'), /^text\/plain/);}
await run('success, fixed origin, no credentials, no redirects/cache', async () => {
  mock = () => origin(key+'\r\n'+another+'\n');
  const r = await request(); assert.equal(r.status, 200); assert.equal(await r.text(), key+'\n'+another+'\n'); safeHeaders(r);
  assert.equal(calls.length, 1); assert.equal(calls[0].url, 'https://github.com/ly2u.keys');
  const o=calls[0].options; assert.equal(o.redirect,'manual'); assert.equal(o.cf.cacheTtl,0); assert.equal(o.cf.cacheEverything,false); assert.equal(o.method,'GET');
  const h=new Headers(o.headers); assert.equal(h.has('authorization'),false); assert.equal(h.has('cookie'),false);
});
await run('valid hyphenated username', async () => {mock=()=>origin(key); assert.equal((await request('Test-user')).status,200); assert.equal(calls[0].url,'https://github.com/Test-user.keys');});
await run('reject traversal, encoded path, invalid usernames', async () => {
  for (const user of ['', '../admin', 'a/b', 'https://evil.com', 'a%2fb', 'a?x', 'a--b', '-a', 'a-', 'x'.repeat(40), '中文', ['ly2u'], undefined]) {
    if(user===undefined)continue;
    const r=await request(user); assert.equal(r.status,400); safeHeaders(r);
  }
  assert.equal(calls.length,0);
});
await run('reject non-GET', async () => {const r=await request('ly2u','POST'); assert.equal(r.status,405); assert.equal(r.headers.get('allow'),'GET'); assert.equal(calls.length,0);});
await run('upstream 404', async () => {mock=()=>origin('not found',404); const r=await request(); assert.equal(r.status,404); safeHeaders(r);});
await run('upstream 429 or 500', async () => {for(const code of [429,500]) {mock=()=>origin('error',code); assert.equal((await request()).status,502);}});
await run('reject redirect', async () => {mock=()=>origin(null,302,{Location:'https://evil.example/keys'}); assert.equal((await request()).status,502); assert.equal(calls.length,1);});
await run('reject invalid body or mixed HTML', async () => {for(const body of ['<html>error</html>',key+'\n<html>error</html>', 'ssh-ed25519 bad!\n']){mock=()=>origin(body);assert.equal((await request()).status,502);}});
await run('empty keys', async () => {mock=()=>origin('\n \n');assert.equal((await request()).status,404);});
await run('reject over-limit Content-Length', async () => {mock=()=>origin(key,200,{'Content-Length':String(256*1024+1)});assert.equal((await request()).status,502);});
await run('reject streamed over-limit body', async () => {mock=()=>origin('x'.repeat(256*1024+1));assert.equal((await request()).status,502);});
await run('upstream network error', async () => {mock=()=>{throw new Error('network');};assert.equal((await request()).status,502);});
await run('route excludes homepage and SSH asset', async () => {const r=JSON.parse(await readFile(new URL('../public/_routes.json',import.meta.url),'utf8'));assert.deepEqual(r,{version:1,include:['/keys/*'],exclude:[]});});
console.log(`All ${n} relay tests passed (mocked fetch, standard Web APIs).`);
