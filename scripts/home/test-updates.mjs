// Exercise LuCI's update transport only against in-memory RPC responses.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';

const src=readFileSync(new URL('../../overlay-files/www/luci-static/resources/view/beam-home.js',import.meta.url),'utf8');
function panel(states,{remote=false,write=true,id='job'}={}){
 const calls=[];
 const rpc={declare:({object,method})=>async()=>{
  const key=object+'.'+method;
  calls.push(key);
  switch(key){
   case 'beam-profile.status':return {fixes:[{pkg:'demo',version:'1-r2'}]};
   case 'beam-home.installManager':
   case 'beam-home.checkFixes':
   case 'beam-check-now.start':return {id};
   case 'beam-home.updateStatus':
    if(states[0] instanceof Error)throw states.shift();
   case 'beam-check-now.status':return states.shift()||{id,state:'busy'};
   default:throw Error('unexpected request '+key);
  }
 }};
 const top={};
 const api=runInNewContext(src.slice(0,src.indexOf('return view.extend('))+'\napi;',{
  window:{top,self:remote?{}:top},rpc,L:{hasViewPermission:()=>write},setTimeout:fn=>fn()
 });
 return {api,calls};
}
const {api,calls}=panel([{id:'job',state:'busy'},{id:'job',state:'ok'}]);
assert.equal((await api.updates()).fixes[0].pkg,'demo');
assert.deepEqual(calls,['beam-profile.status']);
assert.equal((await api.updates(true)).fixes[0].version,'1-r2');
assert.deepEqual(calls.slice(1),['beam-check-now.start','beam-check-now.status','beam-check-now.status','beam-profile.status']);
for(const options of [{remote:true},{write:false}]){
 const locked=panel([],options);
 await assert.rejects(locked.api.updates(true),/denied/);
 await assert.rejects(locked.api.updates(true,true),/denied/);
 assert.equal(locked.calls.length,0);
}
await assert.rejects(panel([],{id:''}).api.updates(true),/busy/);
await assert.rejects(panel([{id:'another',state:'ok'}]).api.updates(true),/busy/);
for(const state of ['error','network','signature']){
 await assert.rejects(panel([{id:'job',state}]).api.updates(true),{message:state});
}
await assert.rejects(panel([{id:'job'}]).api.updates(true),{message:'update'});
const reconnect=panel([Error('rpcd restarting'),{id:'job',state:'ok'}]);
await reconnect.api.updates(true,true);
assert.deepEqual(reconnect.calls,['beam-home.installManager','beam-home.updateStatus','beam-home.updateStatus','beam-profile.status']);
const automatic=panel([{id:'job',state:'ok'}]);
await automatic.api.updates(true,false,false);
assert.deepEqual(automatic.calls,['beam-home.checkFixes','beam-home.updateStatus','beam-profile.status']);
const timeout=panel([]);
await assert.rejects(timeout.api.updates(true),/update/);
assert.equal(timeout.calls.length,66);
console.log('PASS local update list, refresh, competing job, read-only, timeout and failed request');
