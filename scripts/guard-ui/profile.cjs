const {chromium}=require('playwright-core'), assert=require('node:assert/strict');
const site='http://127.0.0.1:19394';
(async()=>{
 assert.equal(await (await fetch(site+'/guard-fixture.txt',{redirect:'error'})).text(),'beam-guard-qemu-only\n');
 const b=await chromium.launch({channel:'chrome',headless:true});
 const secret=require('node:fs').readFileSync(0,'utf8').trim();
 try{
  for(const width of [1366,390]){
   const p=await b.newPage({viewport:{width,height:850},reducedMotion:'reduce'});
   p.setDefaultTimeout(6500);
   const errors=[],pending=new Set();
   let completed=0;
   p.on('request',r=>pending.add(r));
   p.on('requestfinished',r=>{pending.delete(r);completed++});
   async function ready(){
    await p.waitForLoadState('networkidle');
    await p.evaluate(()=>document.fonts.ready.then(()=>true));
    assert.equal(pending.size,0);
    assert.deepEqual(errors,[]);
   }
   p.on('requestfailed',r=>errors.push([new URL(r.url()).pathname,r.failure().errorText]));
   p.on('response',r=>{if(r.status()>399&&!(r.status()===403&&r.request().resourceType()==='document'))errors.push([new URL(r.url()).pathname,r.status()]);});
   p.on('pageerror',e=>errors.push(e.stack||e.message));
   try {
    await p.goto(site+'/cgi-bin/luci/admin/system/beam-profile');
    await p.waitForLoadState("networkidle");
    const pass=p.locator('input[type=password]').first();
    assert(secret.length>20);
    await pass.fill(secret);
    await Promise.all([p.waitForNavigation({waitUntil:'load'}),pass.press('Enter')]);
    const msg=p.getByText(/Исправление подготовлено/).first();
    await msg.waitFor();await msg.scrollIntoViewIfNeeded();
    await p.screenshot({path:'fixes'+width+'.png'});
    assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    assert.equal(await p.getByText(/Не удалось подтвердить установку/).count(),0);
    await ready();await p.goto(site+'/cgi-bin/luci/admin/system/package-manager');
    await p.waitForLoadState('networkidle');
    await p.locator('input[name=install]').waitFor();
    await p.screenshot({path:'package-manager'+width+'.png'});
    assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    await ready();
    console.log('PASS fixes pending + package-manager render', width,completed,'responses');
   }catch(e){console.error(errors);throw e;}
   finally{await p.close();}
  }
 }finally{await b.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
