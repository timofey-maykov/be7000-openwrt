// Use only with the disposable fixture, one fresh boot per write case.
const {chromium}=require('playwright-core');
const assert=require('node:assert/strict');
const site='http://127.0.0.1:19394';
const write=process.argv[2];
const secret=require('node:fs').readFileSync(0,'utf8').trim();
assert(secret,'Disposable test password required');
(async()=>{
 assert.equal(await (await fetch(site+'/guard-fixture.txt',{redirect:'error'})).text(),'beam-guard-qemu-only\n');
 const b=await chromium.launch({channel:'chrome',headless:true});
 try{
  for(const colorScheme of ['light','dark'])for(const width of [1366,390]){
   const context=await b.newContext({colorScheme,reducedMotion:'reduce',viewport:{width,height:width===390?844:856}});
   const p=await context.newPage();
   p.setDefaultTimeout(5500);
   const errors=[];
   p.on('pageerror',e=>errors.push(e.message));
   try{
    const count=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth);
    const button=name=>p.getByRole('button',{name,exact:true});
    for(const name of ['luci','home']){
     const home=name==='home';
     const url=site+'/cgi-bin/luci/admin/'+(home?'status/beam-home':'system/beam-guard');
     await p.goto(url);
     if(await p.locator('input[type=password]').count()){
      const pass=p.locator('input[type=password]').first();
      await pass.fill(secret);
      await pass.press('Enter');
     }
     if(home){
      await button('Ещё').click();
      await p.getByRole('button',{name:/Beam Guard/}).click();
     }
     await p.getByText(/Службы не прошли проверку/).waitFor();
     await p.getByText('old-2').waitFor();
     assert(await count());
     if(process.env.SCREENSHOTS&&!home)await p.waitForLoadState('networkidle',{timeout:2500}).catch(()=>{});
     if(process.env.SCREENSHOTS)await p.screenshot({animations:"disabled",path:name+colorScheme+width+'.png'});
     await button('Вернуться к копии').click();
     await p.getByText(/весь раздел overlay/).waitFor();
     assert(await count());
     if(process.env.SCREENSHOTS)await p.screenshot({animations:"disabled",path:name+colorScheme+width+'confirm.png'});
     await button('Отмена').click();
     await button('Вернуться к копии').waitFor();
     console.log('PASS',name,width,colorScheme,'history and cancel');
     if(width===390&&name===write&&colorScheme==='dark'){
      const other=await p.context().newPage();
      other.setDefaultTimeout(5500);
      await other.goto(url);
      if(home){
       await other.getByRole('button',{name:'Ещё',exact:true}).click();
       await other.getByRole('button',{name:/Beam Guard/}).click();
      }
      await other.getByRole('button',{name:'Вернуться к копии'}).click();
      await button('Вернуться к копии').click();
      await button('Запланировать откат').click();
      await p.getByText(/при следующей перезагрузке/).first().waitFor();
      await other.getByRole('button',{name:'Запланировать откат'}).click();
      await other.getByText(/Откат не подтверждён/).waitFor();
      assert.equal(await other.getByRole('button',{name:'Запланировать откат'}).count(),0);
      await other.close();
      await p.reload();
      if(home){await button('Ещё').click();await p.getByRole('button',{name:/Beam Guard/}).click();}
      await p.getByText(/По запросу пользователя/).first().waitFor();
      assert.equal(await button('Вернуться к копии').count(),0);
      console.log('PASS',name,'queued and persisted, stale confirmation rejected, duplicate disabled');
      break;
     }
    }
    assert.deepEqual(errors,[]);
   }catch(e){
    console.error(errors,(await p.locator('body').innerText()).slice(-600), await p.locator('main').last().innerText({timeout:1000}).catch(()=>''));
    throw e;
   }finally{await context.close();}
  }
 }finally{await b.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
