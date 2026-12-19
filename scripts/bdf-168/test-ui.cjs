const fs=require('fs'), assert=require('assert');
const src=fs.readFileSync('root/www/luci-static/resources/view/beam-bdf/profile.js','utf8');
const acl=JSON.parse(fs.readFileSync('root/usr/share/rpcd/acl.d/luci-app-beam-bdf.json'))['luci-app-beam-bdf'];
let refresh, s='beam', ops=[];
const v=Function('view','fs','ui','poll','E','window',src)({extend:x=>x},{exec:async(path,[op])=>{
if(path.endsWith('24'))return {code:0,stdout:'beam'};assert(acl[op==='status'?'read':'write'].file[path+' '+op]);if(op==='status')return {code:0,stdout:s+' 90'};
ops.push(op);return {code:0};
}},{showModal:(t,c)=>c[1].children[1].attr.click(),hideModal:()=>{},addNotification(){throw Error('unexpected notification')}},{add:f=>refresh=f},(tag,attr,children)=>({attr,children,replaceChildren(...c){this.children=c}}),{confirm:()=>true});
const actions=v.render().children[1].children[2];
(async()=>{for(const [state,n] of [['busy',0],['split',0],['mlo',0],['split_saved',1],['mlo_saved',1],['beam',1],['starting',0],['trial',2],['xiaomi',1],['returning',0],['unsupported',0],['reverted',1],['error',1]]){
s=state;await refresh();assert.equal(actions.children.length,n);
if(['beam','trial','xiaomi'].includes(s)){actions.children[0].attr.click();await new Promise(setImmediate)}
}assert.deepEqual(ops,['try','confirm','return']);console.log('UI PASS')})();
