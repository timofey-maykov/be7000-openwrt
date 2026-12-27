// Offline fixture for Arrakis navigation. Run with the same browser as test-arrakis-overview.
const {chromium}=require('playwright-core');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const root=process.argv[2]||'extra-packages/luci-theme-arrakis/root/www/luci-static';
const menu=fs.readFileSync(root+'/resources/menu-arrakis.js','utf8');
const css=fs.readFileSync(root+'/arrakis/cascade.css','utf8');

(async()=>{
 const browser=await chromium.launch({channel:'chrome'});
 try {
  const page=await browser.newPage({reducedMotion:'reduce'});
  const errors=[];
  page.on('pageerror',err=>errors.push(err.message));
  for(const [lang,name,label] of [['ru','Восстановление / Обновление','Разделы'],['en','Backup and firmware upgrade','All pages'],['zh','备份与固件更新','全部页面']]){
   await page.goto('about:blank');
   await page.setContent('<html lang="'+lang+'" data-darkmode="true"><body><nav id="topmenu"></nav><div id="ar-tools"></div><main id="maincontent"><div id="tabmenu"></div><div id="view"><ul class="cbi-tabmenu"></ul></div></main></body></html>');
   await page.addStyleTag({content:css});
   await page.evaluate(async({menu,name})=>{
    window.arrakisMotion=()=>document.createElement('button');
    const entries=n=>Object.fromEntries(Array.from({length:n},(_,i)=>['p'+i,{name:'p'+i,title:i===1?'WiFi'.repeat(25):name+' '+i}]));
    const pages=entries(17);
    pages.p15.children=entries(6);
    const tree={children:{admin:{children:{system:{title:'System',name:'system',children:pages}}}}};
    const ui={menu:{load:async()=>tree,getChildren:node=>Object.values(node.children||{})}};
    const L={env:{dispatchpath:['admin','system','p15','p2']},url:(...parts)=>'/'+parts.join('/')};
    const theme=new Function('baseclass','rpc','ui','L','_',menu)({extend:x=>x},{declare:()=>()=>{}},ui,L,x=>x);
    const ready=new Promise(resolve=>document.addEventListener('arrakis-ready',resolve,{once:true}));
    theme.__init__();
    await ready;
    document.querySelector('.cbi-tabmenu').append(...[...document.querySelectorAll('.tabs li')].map(el=>el.cloneNode(true)));
   },{menu,name});
   for(const width of [1440,1200,1024,761,760,390,320]){
    await page.setViewportSize({width,height:850});
    const toggle=page.locator('.ar-atlas-toggle');
    assert.equal(await toggle.isVisible(),width<=760);
    if(width<=760){
     assert.equal(await toggle.locator('.ar-atlas-label').textContent(),label);
     assert.equal(await toggle.locator('span').first().textContent(),name+' 15');
     await toggle.press('Enter');
     assert.equal(await toggle.getAttribute('aria-expanded'),'true');
    }
    for(const group of ['.ar-nearby','.tabs','.cbi-tabmenu']){
     const node=page.locator(group);
     assert(await node.isVisible());
     await node.evaluate(el=>el.scrollLeft=100);
     const clipped=await node.evaluate(el=>{
      const rect=el.getBoundingClientRect();
      return el.scrollLeft!==0||el.scrollWidth>el.clientWidth+1||[...el.querySelectorAll('a')].some(a=>{
       const r=a.getBoundingClientRect();
       return r.left<Math.max(0,rect.left)-1||r.right>Math.min(innerWidth,rect.right)+1||a.scrollWidth>a.clientWidth+1;
      });
     });
     assert(!clipped,[lang,width,group].join(' '));
    }
    if(width<=760){
     await page.locator('.ar-nearby a').first().press('Escape');
     assert(await toggle.evaluate(el=>document.activeElement===el));
     assert(!await page.locator('.ar-nearby').isVisible());
    }
   }
  }
  assert.deepEqual(errors,[]);
  console.log('PASS Arrakis navigation, 3 languages, 7 widths, keyboard and long labels');
 } finally {await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});
