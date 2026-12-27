const vm=require('vm'),fs=require('fs'),assert=require('assert');
const which='trial-dot-v3', filepath=require('node:path').resolve(__dirname,'../hmi/spotify.html');
const source=fs.readFileSync(filepath,'utf8');
const results=[];
const step=()=>new Promise(setImmediate);
async function flush(n=5){for(let i=0;i<n;i++)await step();}
function deferred(){let resolve,reject;const promise=new Promise((r,j)=>{resolve=r;reject=j});return {promise,resolve,reject}}
const response=(data=null,status=200)=>({ok:status>=200&&status<300,status,json:async()=>data,headers:{get:()=>null}});
const device=(id)=>({id,name:'Web Player (Chromium)',type:'Computer',is_active:false,is_restricted:false});
const track=(name,album=true)=>({uri:'spotify:track:'+name,name,type:'track',album:album?{uri:'spotify:album:demo'}:undefined,artists:[]});
const itemA=track('A'),itemB=track('B');
function env(opt={}){
 const calls=[],notices=[],storage=new Map([['expires','999999999'],['access','mock-access']]),locals=new Map([['spotify-refresh-mock-client','mock-refresh']]);
 const store=map=>({getItem:k=>map.get(k)??null,setItem:(k,v)=>map.set(k,String(v)),removeItem:k=>map.delete(k)});
 let clock=100000,nextTimer=1,timers=new Map(),after=0;
 function timer(f,delay){let id=nextTimer++;timers.set(id,{at:clock+delay,f});return id}
 function clear(id){timers.delete(id)}
 async function advance(ms){let end=clock+ms;for(;;){await flush(2);const due=[...timers.entries()].filter(([id,x])=>x.at<=end).sort((a,b)=>a[1].at-b[1].at)[0];if(!due)break;clock=due[1].at;timers.delete(due[0]);due[1].f()}clock=end;await flush(4)}
 const make=(tag='div')=>({tag,children:[],dataset:{},value:'',hidden:false,disabled:false,classList:{toggle(){},add(){},remove(){}},style:{setProperty(){}},append(...x){this.children.push(...x)},prepend(...x){this.children.unshift(...x)},replaceChildren(...x){this.children=x},setAttribute(){},close(){},showModal(){},click(){return this.onclick?.({preventDefault(){}})}});
 const elmap=new Map();
 const select=make('select'); select.value=opt.selected||''; select.add=(o,i)=>select.children.splice(i,0,o); select.replaceChildren=(...x)=>{select.children=x;select.value=x[0]?.value||''};Object.defineProperty(select,'selectedOptions',{get:()=>select.children.filter(o=>o.value===select.value)});elmap.set('devices',select);
 function el(id){if(!elmap.has(id))elmap.set(id,make());return elmap.get(id)}
 const doc={createElement:make,body:make('body')};
 const state={item:itemA,device:{id:'pi'},progress_ms:123,is_playing:false};
 function waitAbort(signal){return new Promise((resolve,reject)=>{if(signal?.aborted)reject(new DOMException('aborted','AbortError'));else signal?.addEventListener('abort',()=>reject(new DOMException('aborted','AbortError')),{once:true})})}
 const ctx={window:{hmiBlocked:false,hmiTrack:{playing:false}},document:doc,el,location:{reload(){}},navigator:{userAgent:'QtWebEngine'},localStorage:store(locals),session:store(storage),sessionStorage:store(storage),client:'mock-client',
  carDevice:opt.saved??'pi',supportsPi:true,localDevice:'',focusRevision:0,player:null,refreshing:null,loginStore:store(locals),refreshKey:()=> 'spotify-refresh-mock-client',
  URLSearchParams,AbortController,DOMException,Date:{now:()=>clock},setTimeout:timer,clearTimeout:clear,encodeURIComponent,decodeURIComponent,console,
  say:x=>notices.push(x),afterCommand:()=>after++,showVolume(){},readVolume(){},notifyTrack(){},cancelSeek(){},renderPlayer(){},stamp:()=>'',closeKeyboard(){},keyboard:{hidden:true},
  displayTrack:null,picks:[itemA,itemB],preview:null,pickIndex:0,saved:[],savedMode:false,searchVersion:0,showingResults:false,queueFor:null,backoffUntil:0,playbackKey:'',seek:{disabled:false},setSaved(x){ctx.savedMode=x},showList(){},fetch:async(url,opts={})=>{
   const path=url.replace('https://api.spotify.com/v1/','');
   calls.push({path,method:opts.method||'GET',body:opts.body,signal:opts.signal,time:clock});
   let r=opt.route?.(path,opts,{state,clock,waitAbort,calls,response});
   if(r!==undefined)return r;
   if(path==='https://accounts.spotify.com/api/token')return response({access_token:'new-mock-token',expires_in:3600});
   if(path==='/open-player')return response({launched:false});if(path==='/car-device')return response({});
   if(path==='me/player/devices')return response({devices:opt.deviceList?.(clock)||[device('pi'),device('remote')]});
   if(path==='me/player')return response({...state,item:state.item});
   if(path.startsWith('search?'))return response({tracks:{items:[itemA,itemB]}});
   if(path.startsWith('tracks/'))return response({album:{uri:'spotify:album:demo'}});
   if(path.startsWith('me/player/play?')){state.is_playing=true;state.item=track(JSON.parse(opts.body||'{}').offset?.uri?.split(':').pop()||'A');return response(null,204)}
   if(path.startsWith('me/player/pause?')){state.is_playing=false;return response(null,204)}
   if(/^me\/player\/(next|previous|queue)\?/.test(path))return response(null,204);
   throw Error('Unexpected mock URL '+path)
  }};
 ctx.Option=function(text,value){this.text=text;this.value=value};
 vm.createContext(ctx);
 function part(a,b){const i=source.indexOf(a),j=source.indexOf(b,i+1);assert(i>=0&&j>i,'bad extraction '+a+' '+b);return source.slice(i,j)}
 // Include helper declarations newly inserted above token if any via actual preceding refreshKey.
 vm.runInContext(part('async function token(','el(\'unlink\').onclick='),ctx);
 vm.runInContext(part('let lastDevices=0,localDiscovery=null,deviceRequest=null;','let searchVersion=0,'),ctx);
 vm.runInContext(part('async function trackContext(','let picks=null,preview=null,pickIndex=0;'),ctx);
 vm.runInContext(part("el('search').onsubmit=",'window.onSpotifyWebPlaybackSDKReady='),ctx);
 const api=()=>ctx.api, writes=()=>calls.filter(c=>c.method!=='GET'&&/^me\/player\//.test(c.path));
 const exec=x=>vm.runInContext(x,ctx);
 function rows(){ctx.renderTracks([itemA,itemB],'Search results','');return el('songs').children.map(x=>x.children[0])}
 return {ctx,el,state,calls,notices,locals,storage,advance,exec,writes,rows,api,after:()=>after,now:()=>clock}
}
async function test(name,fn){try{await fn();results.push('PASS '+name);console.log('PASS '+name)}catch(e){results.push('FAIL '+name+' '+e.message);console.log('FAIL '+name+'\n  '+e.stack)}}
const rel=x=>x.methods;
(async()=>{
 await test('normal search, real row Play, toggle Pause/Resume, next/previous/queue target saved Pi',async()=>{
  const e=env();e.el('term').value='demo';await e.el('search').onsubmit();assert.equal(e.el('songs').children.length,2);
  const [r1,r2]=e.el('songs').children;await r2.children[0].onclick();assert.equal(e.state.item.name,'B');assert(e.state.is_playing);
  await e.el('toggle').onclick();assert(!e.state.is_playing);await e.el('toggle').onclick();assert(e.state.is_playing);await e.el('next').onclick();await e.el('prev').onclick();await r1.children[1].onclick();
  assert(e.writes().every(x=>x.path.includes('device_id=pi')));assert.deepEqual(e.writes().map(x=>x.path.split('?')[0]),['me/player/play','me/player/pause','me/player/play','me/player/next','me/player/previous','me/player/queue']);assert.equal(e.notices.filter(n=>!/Added/.test(n)).length,0)
 });
 await test('slow saved receiver returns after 14 s, no automatic remote adoption',async()=>{
  const e=env({deviceList:clock=>clock>=114000?[device('pi'),device('remote')]:[device('remote')]});
  const p=e.ctx.dest();await flush();await e.advance(14200);assert.equal(await p,'?device_id=pi');assert.equal(e.calls.filter(c=>c.path==='/car-device').length,0)
 });
 await test('rotated ID rejects safely and allows manual recovery',async()=>{
  const e=env({deviceList:()=>[device('pi-new'),device('remote')]});const p=e.ctx.dest().then(v=>({v}),err=>({err}));await e.advance(17700);assert.match((await p).err.message,/Choose this Pi/);
  e.el('devices').value='pi-new';await e.ctx.savePiDevice('pi-new');assert.equal(await e.ctx.dest(),'?device_id=pi-new');assert.equal(e.calls.filter(c=>c.path==='/car-device').length,1)
 });
 await test('manual Pause A inflight before explicit song B, B must wait and finally play',async()=>{
  const gate=deferred();let held=0;
  const e=env({route:(p,o,{state})=>{if(p==='me/player/pause?device_id=pi'&&++held===1){return gate.promise.then(()=>{state.is_playing=false;return response(null,204)})}}});
  e.state.is_playing=true;const pa=e.el('toggle').onclick();await flush();assert.equal(e.writes().length,1);
  const [,b]=e.rows(),pb=b.onclick();await flush();const early=e.writes().some(x=>x.path.startsWith('me/player/play'));
  gate.resolve();await Promise.all([pa,pb]);assert(!early,'song B sent before delayed pause finished');assert(e.state.is_playing);assert.equal(e.state.item.name,'B')
 });
 await test('manual Pause intent A with delayed state GET cannot pause new explicit B',async()=>{
  const gate=deferred();let hold=true;
  const e=env({route:(p,o,{state})=>{if(p==='me/player'&&hold){hold=false;const snapshot={...state};return gate.promise.then(()=>response(snapshot))}}});
  e.state.is_playing=true;const pa=e.el('toggle').onclick();await flush();const [,b]=e.rows();const pb=b.onclick();await pb;assert(e.state.is_playing);assert.equal(e.state.item.name,'B');
  gate.resolve();await pa;assert(e.state.is_playing,'stale pause after new B');assert.equal(e.writes().filter(x=>x.path.includes('/pause')).length,0)
 });
 await test('stale A metadata lookup must not start A after user explicitly chose B',async()=>{
  const g=deferred(); const e=env({route:p=>p==='tracks/A'?g.promise.then(()=>response({album:{uri:'spotify:album:mock'}})):undefined});
  e.ctx.renderTracks([track('A',false),itemB],'Search results','');const [a,b]=e.el('songs').children.map(x=>x.children[0]);
  const pa=a.onclick();await flush();await b.onclick();assert.equal(e.state.item.name,'B');g.resolve();await pa;assert.equal(e.state.item.name,'B','older A started after B');assert.equal(e.writes().filter(x=>x.path.includes('/play?')).length,1)
 });
 await test('token fetch hang aborts both shared refresh waiters and subsequent retry succeeds',async()=>{
  let attempt=0;const e=env({route:(p,o,{waitAbort})=>p==='https://accounts.spotify.com/api/token'?(++attempt===1?waitAbort(o.signal):response({access_token:'fresh',expires_in:3600})):undefined});
  e.storage.set('expires','0');
  let settled=0;const a=e.ctx.access().then(x=>({x}),err=>({err})).finally(()=>settled++),b=e.ctx.access().then(x=>({x}),err=>({err})).finally(()=>settled++);
  await flush();assert.equal(attempt,1);await e.advance(12001);assert.equal(settled,2,'both refresh waiters still hung');assert((await a).err);assert((await b).err);assert.equal(await e.ctx.access(),'fresh');assert.equal(attempt,2)
 });
 await test('token response body hang aborts and allows retry',async()=>{
  let attempt=0;const e=env({route:(p,o,{waitAbort})=>p==='https://accounts.spotify.com/api/token'?(++attempt===1?{ok:true,status:200,json:()=>waitAbort(o.signal)}:response({access_token:'fresh-body',expires_in:3600})):undefined});
  e.storage.set('expires','0');let done=false;const p=e.ctx.access().then(x=>({x}),err=>({err})).finally(()=>done=true);await flush();await e.advance(12001);assert(done,'token body still hung');assert((await p).err);assert.equal(await e.ctx.access(),'fresh-body')
 });
 await test('invalid_grant clears account controls and auth storage',async()=>{
  const e=env({route:p=>p==='https://accounts.spotify.com/api/token'?response({error:'invalid_grant'},400):undefined});
  e.storage.set('expires','0');await assert.rejects(e.ctx.access(),/access expired/i);assert(!e.locals.has('spotify-refresh-mock-client'));assert(!e.storage.has('access'));assert(e.el('music').hidden);assert(!e.el('connect').hidden)
 });
 await test('transient token HTTP failure retains login and next request retries',async()=>{
  let attempt=0;const e=env({route:p=>p==='https://accounts.spotify.com/api/token'?(++attempt===1?response({error:'server_error'},503):response({access_token:'fresh',expires_in:3600})):undefined});
  e.storage.set('expires','0');await assert.rejects(e.ctx.access(),/reach Spotify|renew access/i);assert(e.locals.has('spotify-refresh-mock-client'));assert.equal(await e.ctx.access(),'fresh');assert.equal(attempt,2)
 });
 await test('focus revocation during refresh blocks manual play write',async()=>{
  const g=deferred();let attempt=0;
  const e=env({route:p=>p==='https://accounts.spotify.com/api/token'?(attempt++,g.promise.then(()=>response({access_token:'fresh',expires_in:3600}))):undefined});
  e.storage.set('expires','0');const [,b]=e.rows();const pb=b.onclick();await flush();e.ctx.window.hmiSetBlocked(true);await flush();g.resolve();await pb;await flush();assert.equal(attempt,1);assert.equal(e.writes().filter(x=>x.path.includes('/play?')).length,0);assert(!e.state.is_playing)
 });
 await test('late PLAY A revoked by call, then user B waits for stop compensation',async()=>{
  const gate=deferred(),stop=deferred();let heldPlay=0,heldPause=0;
  const e=env({route:(p,o,{state})=>{if(p==='me/player/play?device_id=pi'&&++heldPlay===1)return gate.promise.then(()=>{state.is_playing=true;state.item=itemA;return response(null,204)});if(p==='me/player/pause?device_id=pi'&&++heldPause===1)return stop.promise.then(()=>{state.is_playing=false;return response(null,204)})}});
  const [a,b]=e.rows();const pa=a.onclick();await flush();assert.equal(e.writes().length,1);
  e.ctx.window.hmiSetBlocked(true);await flush();e.ctx.window.hmiSetBlocked(false);const pb=b.onclick();await flush();gate.resolve();await flush();
  const early=e.writes().filter(x=>x.path.includes('/play?')).length>1;stop.resolve();await Promise.all([pa,pb]);assert(!early,'B issued before compensation stop');assert(e.state.is_playing);assert.equal(e.state.item.name,'B')
 });
 await test('write failure releases lane and queued B can play, no retry/replay of failed pause',async()=>{
  const gate=deferred();let pauses=0;
  const e=env({route:p=>p==='me/player/pause?device_id=pi'&&++pauses===1?gate.promise.then(()=>response({error:{message:'not confirmed'}},503)):undefined});
  e.state.is_playing=true;const pa=e.el('toggle').onclick();await flush();const [,b]=e.rows(),pb=b.onclick();await flush();gate.resolve();await Promise.all([pa,pb]);assert.equal(pauses,1);assert.equal(e.state.item.name,'B');assert(e.state.is_playing);assert(e.notices.includes('not confirmed'))
 });
 await test('write timeout releases lane and next/previous continue (client-side abort), no replay',async()=>{
  let nexts=0;const e=env({route:(p,o,{waitAbort})=>p==='me/player/next?device_id=pi'&&++nexts===1?waitAbort(o.signal):undefined});
  const n=e.el('next').onclick();await flush();const p=e.el('prev').onclick();await flush();assert.equal(e.writes().length,1);await e.advance(12001);await Promise.all([n,p]);assert.equal(nexts,1);assert.deepEqual(e.writes().map(x=>x.path),['me/player/next?device_id=pi','me/player/previous?device_id=pi']);assert(e.notices.some(x=>/did not confirm/.test(x)))
 });
 await test('token non-2xx error body hang also releases lock, keeps existing login',async()=>{
  let attempt=0;const e=env({route:(p,o,{waitAbort})=>p==='https://accounts.spotify.com/api/token'?(++attempt===1?{ok:false,status:503,json:()=>waitAbort(o.signal)}:response({access_token:'fresh-error-body',expires_in:3600})):undefined});
  e.storage.set('expires','0');let done=false;const p=e.ctx.access().then(x=>({x}),err=>({err})).finally(()=>done=true);await flush();await e.advance(12001);assert(done,'error body still hung');assert((await p).err);assert(e.locals.has('spotify-refresh-mock-client'));assert.equal(await e.ctx.access(),'fresh-error-body')
 });
 await test('focus emergency pause bypasses blocked ordinary write lane, but B waits until it completes',async()=>{
  const gate=deferred();let stops=0;
  const e=env({route:(p,o,{state})=>p==='me/player/pause?device_id=pi'&&++stops===1?gate.promise.then(()=>{state.is_playing=false;return response(null,204)}):undefined});
  e.state.is_playing=true;e.ctx.window.hmiSetBlocked(true);await flush();assert.equal(e.writes().length,1);
  e.ctx.window.hmiSetBlocked(false);const [,b]=e.rows(),pb=b.onclick();await flush();assert.equal(e.writes().filter(x=>x.path.includes('/play?')).length,0);gate.resolve();await pb;assert(e.state.is_playing);assert.equal(e.state.item.name,'B')
 });
 await test('server uncertainty caveat: client abort cannot guarantee rejected late commit, observable mock',async()=>{
  let commit=null;const e=env({route:(p,o,{state,waitAbort})=>{if(p==='me/player/play?device_id=pi'&&JSON.parse(o.body).offset.uri.endsWith(':A')){commit=()=>{state.is_playing=true;state.item=itemA};return waitAbort(o.signal)}}});
  const [a,b]=e.rows();const pa=a.onclick();await flush();const pb=b.onclick();await flush();await e.advance(12001);await Promise.all([pa,pb]);assert.equal(e.state.item.name,'B');commit();assert.equal(e.state.item.name,'A');assert(e.notices.some(x=>/did not confirm/.test(x)));assert.equal(e.writes().length,2)
 });
  console.log('SUMMARY '+which+': '+results.filter(x=>x.startsWith('PASS')).length+'/'+results.length+' passed');
 if(results.some(x=>x.startsWith('FAIL')))process.exitCode=1
})().catch(err=>{console.log(err.stack);process.exitCode=1});
