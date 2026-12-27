import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {execFileSync} from 'node:child_process';
import {mkdtempSync, mkdirSync, copyFileSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {fileURLToPath} from 'node:url';
const staged=mkdtempSync(tmpdir()+'/guard-home-');
process.on('exit',()=>rmSync(staged,{recursive:true,force:true}));
for (const path of ['www/luci-static/resources/view/beam-home.js','www/luci-static/beam-home/home.js']){
 mkdirSync(staged+'/'+path.slice(0,path.lastIndexOf('/')),{recursive:true});
 copyFileSync(new URL('../../overlay-files/'+path,import.meta.url),staged+'/'+path);
}
execFileSync('bash',[fileURLToPath(new URL('apply-home',import.meta.url)),staged]);
const read=p=>readFileSync(p.startsWith('www/')?staged+'/'+p:new URL('../guard/files/'+p,import.meta.url),'utf8');
const home=read('www/luci-static/resources/view/beam-home.js');
const sample={state:'confirmed',active:'new-3',previous:'old-2',can_rollback:true,history:[]};
for(const [remote,write] of [[true,true],[false,false],[false,true]]){
 const top={},calls=[];
 const api=runInNewContext(home.slice(0,home.indexOf('return view.extend('))+'\napi;',{
  window:{top,self:remote?{}:top}, L:{hasViewPermission:()=>write},
  rpc:{declare:({object,method})=>async(...args)=>{
    calls.push([object,method,...args]);return method==='status'?sample:{ok:true};
  }}
 });
 assert.deepEqual(await api.guard(),sample);
 assert.deepEqual(calls.shift(),['beam-guard','status']);
 if(remote||!write){
  await assert.rejects(api.rollback(sample),/denied/);
  assert.equal(calls.length,0);
 }else{
  await api.rollback(sample);
  assert.deepEqual(calls,[['beam-guard','rollback','new-3','old-2']]);
 }
}
const acl=JSON.parse(read('usr/share/rpcd/acl.d/luci-app-beam-guard.json'))['luci-app-beam-guard'];
assert.deepEqual(acl.read.ubus['beam-guard'],['status']);
assert.deepEqual(acl.write.ubus['beam-guard'],['rollback']);
console.log('Guard RPC permissions passed');
const mod=read('www/luci-static/beam-home/home.js');
const code=mod.slice(mod.indexOf('export function guardInfo'),mod.indexOf('export function mount'));
const guardInfo=runInNewContext(code.replace(/^export /,'')+'\nguardInfo;');
for(const n of [0,1,2]){
 const t=(...args)=>args[n];
 assert.equal(guardInfo(t,sample).can,true);
 assert.equal(guardInfo(t,{...sample,previous:'none'}).can,false);
 assert.equal(guardInfo(t,{...sample,previous:sample.active}).can,false);
 assert.equal(guardInfo(t,{...sample,can_rollback:'true'}).can,false);
 assert.equal(guardInfo(t,{...sample,state:'testing'}).can,false);
 assert.equal(guardInfo(t).can,false);
 const lost=guardInfo(t,{...sample,state:'safe',reason:'slot-env-lost',can_rollback:false});
 assert.equal(lost.can,false);
 assert.match(lost.reason,[/Не перезагружайте/,/Do not reboot/,/请勿再次重启/][n]);
 const recovery=read('usr/share/beam-guard/recover.html');
 assert(recovery.includes(lost.reason));
 for(const event of ['idle','staging','switch','queued','testing','confirmed','restored','rollback','safe']){
  const g=guardInfo(t,{state:event,history:[{event,transaction:'fixture',reason:'health-failed',time:1798203209}]});
  assert.notEqual(g.state,event);
  assert.equal(g.history[0][0],g.state);
  assert(!g.history[0][1].includes('health-failed'));
  assert(g.history[0][1].includes('fixture'));
 }
}
console.log('Guard UI ru/en/zh and unavailable/stale states passed');
