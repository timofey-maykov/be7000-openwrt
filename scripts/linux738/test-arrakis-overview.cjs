const {chromium}=require('playwright-core');
const assert=require('node:assert/strict');
const source=require('node:fs').readFileSync(process.argv[2]||'extra-packages/luci-theme-arrakis/root/www/luci-static/resources/menu-arrakis.js','utf8');
(async()=>{
 const browser=await chromium.launch({channel:'chrome'});
 try {
  const page=await browser.newPage();
  const errors=[];
  page.on('pageerror',err=>errors.push(err.message));
  await page.setContent('<html lang="en"><div id="ar-home" data-firmware="test"></div></html>');
  await page.evaluate(code=>{
   window.arrakisMotion=()=>document.createElement('button');
   window.flushes=0;
   const network={
    flushCache(){++window.flushes},
    getWANNetworks:()=>[{isUp:()=>true,getL3Device:()=>({getName:()=>'wan'})}],
    getWAN6Networks:()=>[],getWifiNetworks:()=>new Promise(resolve=>window.finishWifi=()=>resolve([])),
    getHostHints:()=>({})
   };
   const rpc={declare:({method})=>method==='info'?()=>new Promise(resolve=>window.finishSystem=()=>resolve({uptime:99})):()=>[[1,0,0,0],[2,1e6,0,1e6]]};
   const theme=new Function('baseclass','rpc','network','poll','L','_',code+'\nreturn ()=>dashboard(null,loadOverview(false));');
   const dashboard=theme({extend:()=>undefined},rpc,network,{add:fn=>window.refresh=fn},{url:()=>''},x=>x);
   dashboard();
  },source.replace('return baseclass.extend','baseclass.extend'));
  await page.waitForSelector('.ar-down b:not(:empty)',{timeout:1500});
  assert.equal(await page.textContent('.ar-state'),'WAN connected');
  assert.equal(await page.textContent('.ar-down b'),'8');
  assert.equal(await page.evaluate(()=>flushes),0);
  await page.evaluate(()=>{finishWifi();finishSystem()});
  await page.waitForSelector('.ar-refresh:enabled',{timeout:1500});
  await page.evaluate(()=>{refresh();refresh()});
  assert.equal(await page.evaluate(()=>flushes),1);
  await page.evaluate(()=>{finishWifi();finishSystem()});
  await page.waitForSelector('.ar-refresh:enabled',{timeout:1500});
  assert.deepEqual(errors,[]);
  console.log('PASS Arrakis independent traffic and refresh');
 } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
