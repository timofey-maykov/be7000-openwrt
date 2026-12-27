// Isolated QEMU only. Temporary test root password via stdin, certificate via BEAM_LAB_CERT.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const https=require('node:https');
const {X509Certificate,createHash}=require('node:crypto');
const {chromium}=require('playwright-core');
const cert=fs.readFileSync(process.env.BEAM_LAB_CERT);
const pin=createHash('sha256').update(new X509Certificate(cert).publicKey.export({type:'spki',format:'der'})).digest('base64');
const host='10.0.2.15', path='/cgi-bin/beam-guard';
const probe=(override={})=>new Promise((resolve,reject)=>{
 const req=https.request({hostname:'127.0.0.1',port:19395,path,ca:cert,
  checkServerIdentity:(_,peer)=>peer.raw.equals(new X509Certificate(cert).raw)?undefined:new Error('Wrong fixture'),
  headers:{Host:host},...override},res=>{
   let body='';
   res.on('data',d=>body+=d);res.on('end',()=>resolve({status:res.statusCode,body}));
 });
 req.on('error',reject);req.end();
});
(async()=>{
 const fixture=await probe({path:'/guard-fixture.txt'});
 assert.equal(fixture.body,'beam-guard-qemu-only\n');
 assert.equal((await probe({path:'/cgi-bin/luci'})).status,404);
 assert.equal((await fetch('http://127.0.0.1:19394'+path,{redirect:'manual'})).status,403);
 for(const override of [{method:'POST'},{headers:{Host:'other.invalid'}},{headers:{Host:host,Origin:'https://other.invalid'}},{path:path+'?x=1'}]){
  assert.equal((await probe(override)).status,403);
 }
 console.log('PASS HTTPS only, wrong Host, Origin, query, POST rejected, LuCI absent');
 const b=await chromium.launch({channel:'chrome',headless:true,args:['--no-proxy-server',
  '--host-resolver-rules=MAP '+host+':443 127.0.0.1:19395','--ignore-certificate-errors-spki-list='+pin]});
 const password=fs.readFileSync(0,'utf8').trim();
 assert(password.length>10);
 try{
  const expected=process.argv[2]||'confirmed';
  for(const width of [1366,390]){
   const locale=width===390?'ru':'en';
   const page=await b.newPage({viewport:{width,height:850},locale});
   page.setDefaultTimeout(6000);
   const errors=[],operations=[];
   page.on('pageerror',e=>errors.push(e.message));
   page.on('response',async response=>{
    if(new URL(response.url()).pathname!=='/ubus')return;
    const method=response.request().postDataJSON().params[2];
    const body=await response.json();
    if(method==="login"&&body.result?.[0]===0)assert.equal(body.result[1].timeout,10);
    operations.push([method,body.result?.[0]]);
   });
   const response=await page.goto('https://'+host+path);
   assert.equal(response.status(),200);
   assert.match(response.headers()['content-security-policy'],/frame-ancestors 'none'/);
   const check=page.locator('#check'),field=page.locator('#password'),apply=page.locator('#apply');
   async function call(button,secret){
    await field.fill(secret);
    await button.click();
    await page.waitForFunction(()=>!document.getElementById('check').disabled);
    assert.equal(await field.inputValue(),'');
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
   }
   await call(check,'intentionally-wrong');
   assert(await apply.isHidden()&&await page.locator('#info').isHidden());
   await call(check,password);
   console.log('RPC results',operations);
   assert(await page.locator('#info').isVisible());
   assert.equal(await apply.isVisible(),expected==='confirmed');
   if(expected==='safe')assert.match(await page.locator('#detail').textContent(),/Подключите прежний накопитель|Reconnect the original storage/);
   if(expected==='queued')assert.match(await page.locator('#status').textContent(),/Установка в очереди|Installation queued/);
   assert.deepEqual(operations.at(-1),['status',0]);
   if(process.env.SCREENSHOTS)await page.screenshot({path:'recover-'+expected+width+'.png'});
   if(width===390&&expected==='confirmed'){
    await call(apply,password);
    assert.equal(await page.locator('#status').textContent(),'Откат запланирован на следующую загрузку');
    assert(await apply.isHidden());
    assert.equal(operations.filter(([method])=>method==='rollback').length,1);
    assert.deepEqual(operations.at(-1),['status',0]);
    await page.reload();
    await call(check,password);
    assert.equal(await page.locator('#status').textContent(),'Откат запланирован на следующую загрузку');
   }
   assert.deepEqual(errors,[]);
   await page.close();
   console.log('PASS',width,locale,expected);
  }
 }finally{await b.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
