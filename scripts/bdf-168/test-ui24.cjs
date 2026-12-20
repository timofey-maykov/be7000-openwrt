const fs=require('fs'),assert=require('assert')
const src=fs.readFileSync('root/www/luci-static/resources/view/beam-bdf/profile.js','utf8')
const acl=JSON.parse(fs.readFileSync('root/usr/share/rpcd/acl.d/luci-app-beam-bdf.json'))['luci-app-beam-bdf']
const tick=()=>new Promise(setImmediate)
async function check(state,labels,op){
 let refresh,modal,ops=[],timer=0
 const E=(tag,attr,children)=>({attr,children,replaceChildren(...c){this.children=c}})
 const v=Function('view','fs','ui','poll','E','window',src)({extend:x=>x},{exec:async(path,[action])=>{
 if(!path.endsWith('24'))return {code:0,stdout:'beam'}
 assert(acl[action==='status'?'read':'write'].file[path+' '+action])
 if(action==='status')return {code:0,stdout:state+' 179'}
 ops.push(action);return {code:0}
 }},{showModal:(t,c)=>modal=c,hideModal:()=>modal=null,addNotification(){throw Error('unexpected')}},{add:(f,t)=>{if(t===5)refresh=f}},E,{setTimeout:()=>timer++})
 const [title,note,actions]=v.render().children[2].children
 await refresh()
 assert.deepEqual(actions.children.map(b=>b.children),labels)
 if(state==='trial')assert(note.textContent.includes('179'))
 if(!op)return
 const click=()=>actions.children[0].attr.click()
 click()
 if(op!=='confirm'){
 modal[2].children[0].attr.click()
 assert(!ops.length)
 click();modal[2].children[1].attr.click()
 }
 await tick();assert.deepEqual(ops,[op]);assert.equal(timer,op==='confirm'?0:1)
}
;(async()=>{
 await check('beam',['Попробовать Xiaomi'],'try')
 await check('trial',['Сохранить Xiaomi','Вернуть Beam WRT'],'confirm')
 await check('saved',['Вернуть Beam WRT'],'return')
 for(const state of ['busy','unsupported','starting','returning','booting'])await check(state,[])
 console.log('UI24 PASS')
})()
