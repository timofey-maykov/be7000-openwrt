// Frontend-only check of recovery state changes, no requests leave Playwright.
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const {chromium}=require('playwright-core');
const html=fs.readFileSync(path.resolve(__dirname,'../../../../scripts/guard/files/usr/share/beam-guard/recover.html'),'utf8');
(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true});
 try {
  for(const [width,locale] of [[390,'ru'],[1366,'en'],[390,'zh-CN']]){
   const page=await browser.newPage({locale,viewport:{width,height:850},offline:true,serviceWorkers:'block'});
   page.setDefaultTimeout(4500);
   let state='safe',writes=0;
   const errors=[];
   page.on('pageerror',e=>errors.push(e.message));
   await page.route('**/*',async route=>{
    const req=route.request(),url=req.url();
    if(url==='https://guard.invalid/cgi-bin/beam-guard')return route.fulfill({contentType:'text/html;charset=utf-8',body:html});
    if(url!=='https://guard.invalid/ubus')return route.abort();
    const [,object,method,args]=req.postDataJSON().params;
    let data;
    if(object==='session'&&method==='login')data={ubus_rpc_session:'a'.repeat(32)};
    else if(object==='beam-guard'&&method==='status')
     data={state,reason:state==='safe'?'missing-storage':'none',active:'current',previous:'old',can_rollback:state==='confirmed'};
    else if(object==='beam-guard'&&method==='rollback'){
     writes++;
     assert.deepEqual(args,{active:'current',previous:'old'});
     data={ok:state==='confirmed'};
    }else throw Error('Unexpected method');
    return route.fulfill({json:{jsonrpc:'2.0',id:1,result:[0,data]}});
   });
   await page.goto('https://guard.invalid/cgi-bin/beam-guard');
   const apply=page.locator('#apply');
   async function submit(selector){
    await page.locator('#password').fill('fixture');
    await page.locator(selector).click();
    await page.waitForFunction(()=>!document.querySelector('#check').disabled);
    assert.equal(await page.locator('#password').inputValue(),'');
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
   }
   const labels=new Set();
   for(state of ['safe','queued','testing','confirmed']){
    await submit('#check');
    assert(await page.locator('#info').isVisible());
    assert.equal(await apply.isVisible(),state==='confirmed');
    labels.add(await page.locator('#status').innerText());
   }
   assert.equal(labels.size,4);
   state='safe';
   await submit('#apply');
   assert(await apply.isHidden());
   assert((await page.locator('#message').innerText()).length>0);
   await submit('#check');
   assert(await apply.isHidden());
   assert.equal(writes,1);
   assert.deepEqual(errors,[]);
   await page.close();
   console.log('PASS',width,locale,'safe queued testing confirmed stale safe');
  }
 }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
