const {chromium}=require('playwright-core'),assert=require('node:assert/strict'),host='http://127.0.0.1:19394',pw=require('node:fs').readFileSync(0,'utf8').trim();
(async()=>{
 assert.equal(await (await fetch(host+'/guard-fixture.txt',{redirect:'error'})).text(),'beam-guard-qemu-only\n');
 assert(pw.length>20);
 const b=await chromium.launch({channel:'chrome',headless:true});
 const total=+(process.argv[2]||48);
 assert(Number.isSafeInteger(total)&&total>0);
 let pass=0;
 async function one(i) {
  const width=i%2?390:1366,colorScheme=i%4<2?'light':'dark';
  const c=await b.newContext({colorScheme,viewport:{width,height:844}}),p=await c.newPage(),events=[],errors=[];
  p.setDefaultTimeout(12000);
  const path=r=>new URL(r.url()).pathname;
  const url='/cgi-bin/luci/admin/status/overview';
  p.on('pageerror',e=>errors.push(e.message.slice(0,95)));
  p.on('response',r=>{
   const k=path(r),s=r.status();
   if(s>=400&&!(s===403&&k===url&&events.length===0))errors.push([k,s]);
   if(k===url||r.request().resourceType()==='script')events.push([s,k]);
  });
  p.on('requestfailed',r=>errors.push([path(r),r.failure().errorText]));
  try{
   const initial=await p.goto(host+url);
   assert.equal(initial.status(),403);
   const input=p.locator('input[type=password]').first();
   assert(await input.isVisible());
   await p.waitForFunction(()=>typeof L!=='undefined'&&typeof LuCI!=='undefined'&&typeof String.prototype.format==='function');
   await p.waitForLoadState("networkidle");
   await input.fill(pw);
   await Promise.all([p.waitForNavigation({waitUntil:'load'}),input.press('Enter')]);
   await p.waitForFunction(()=>document.body&&!document.querySelector('input[type=password]')&&typeof L!=='undefined'&&typeof String.prototype.format==='function'&&document.querySelectorAll('#view .cbi-section').length>=3&&document.querySelector('#view').innerText.includes('Beam WRT'));
   await p.waitForLoadState('networkidle');
   assert(events.some(([s,k])=>s===200&&k===url));
   assert(events.some(([s,k])=>s===200&&k.endsWith('/luci.js')));
   if(i<2)await p.screenshot({path:'cold-'+width+'.png'});
  }catch(e){errors.push(e.name+' '+e.message.slice(0,70))}
  if(!errors.length)pass++;
  console.log(JSON.stringify({i,width,colorScheme,events,errors}));
  await c.close()
 }
 try{
  const sequential=Math.floor(total/2);
  for(let i=0;i<sequential;i++)await one(i);
  for(let i=sequential;i<total;i+=3)await Promise.all(Array.from({length:Math.min(total-i,3)},(_,j)=>one(i+j)));
 }finally{await b.close()}
 assert.equal(pass,total);
})().catch(e=>{console.error(e);process.exitCode=1});
