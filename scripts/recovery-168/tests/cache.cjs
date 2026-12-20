const fs=require('node:fs'), assert=require('node:assert/strict');
const raw=fs.readFileSync('luci.js','utf8');
const mod=fs.readFileSync('modules','utf8').split('\n###\n');
assert.equal(mod.length,3);
const memory=new Map(), window={sessionStorage:{getItem:k=>memory.get(k)??null,setItem:(k,v)=>memory.set(k,v)}};
const session=Function('window','env','LuCI','return '+raw.split('const Session=Class.singleton(')[1].split(');const View=Class.extend')[0])(window,{sessionid:'test'},{prototype:{isObject:v=>v!==null&&typeof v==='object'}});
for(const code of mod)new Function(code);
for(const code of mod.slice(0,2)){
 session.setLocalData('other',42);
 session.setLocalData('preload',['preload.beam-check-now','preload.beam-fixes']);
 assert.equal(session.getLocalData('preload').length,2);
 new Function('session',code.split('const ')[0])(session);
 assert.equal(session.getLocalData('preload'),null);
 assert.equal(session.getLocalData('other'),42);
}
console.log('CACHE_OK');
