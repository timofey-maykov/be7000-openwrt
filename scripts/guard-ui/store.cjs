// Disposable 1.6.11 guest with an offline tree feed. Temporary guest password on stdin.
const assert=require('node:assert/strict');
const {chromium}=require('playwright-core');
const site='http://127.0.0.1:19394';
(async()=>{
 assert.equal(await (await fetch(site+'/guard-fixture.txt',{redirect:'error'})).text(),'beam-guard-qemu-only\n');
 const secret=require('node:fs').readFileSync(0,'utf8').trim();
 const mode=process.argv[2]||'install';
 assert(['install','rejected'].includes(mode));
 const b=await chromium.launch({channel:'chrome',headless:true});
 try{
  for(const width of [1366,390]){
   const p=await b.newPage({viewport:{width,height:850},reducedMotion:'reduce'});
   const calls=[],errors=[];
   p.setDefaultTimeout(9000);
   p.on('pageerror',e=>errors.push(e.stack||e.message));
   p.on('response',r=>{
    if(r.status()>=400&&r.request().resourceType()==='script')console.info('Script HTTP error',r.status(),new URL(r.url()).pathname);
   });
   p.on('request',r=>{
    if(!new URL(r.url()).pathname.startsWith('/ubus'))return;
    const data=r.postDataJSON();
    for(const item of Array.isArray(data)?data:[data]){
     if(item.params?.[1]==='beam-store')calls.push([item.params[2],item.params[3]]);
    }
   });
   const button=name=>p.getByRole('button',{name,exact:true});
   try{
    await p.goto(site+'/cgi-bin/luci/admin/services/beam-store');
    const pass=p.locator('input[type=password]').first();
    await pass.fill(secret);
    await pass.press('Enter');
    await p.getByRole('button',{name:/План установки|Показать план/}).click();
    await button('Установить с откатом').waitFor();
    assert.equal(await button('Установить').count(),0);
    await p.getByText(/неподдерживаемыми сценариями/).waitFor();
    assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    await button('Установить с откатом').click({trial:true});
    if(process.env.SCREENSHOTS){
     await p.evaluate(()=>Promise.allSettled(document.getAnimations().filter(a=>Number.isFinite(a.effect.getComputedTiming().endTime)).map(a=>a.finished)));
     await p.screenshot({path:'store'+width+'.png'});
    }
    if(width===1366){
     await button('Отмена').last().click();
     assert.equal(calls.filter(([k])=>k.endsWith('install')).length,0);
    }else{
     await button('Установить с откатом').click();
     await p.getByText(mode==='rejected'?/Обычная установка не запускалась/:/Пакет подготовлен/).waitFor();
     const writes=calls.filter(([k])=>k.endsWith('install'));
     assert.equal(writes.length,1);
     assert.equal(writes[0][0],'install');
     assert.equal(writes[0][1].name,'tree');
     assert.match(writes[0][1].hash,/^[a-f0-9]{64}$/);
     if(process.env.SCREENSHOTS)await p.screenshot({path:'store-'+mode+'.png'});
    }
    assert.deepEqual(errors,[]);
    console.log('PASS',width,width===1366?'cancel':mode);
   }catch(e){console.error(errors,calls.map(([k])=>k),(await p.locator('body').innerText()).slice(-600));throw e;}
   finally{await p.close();}
  }
 }finally{await b.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
