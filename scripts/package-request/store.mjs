import {wake} from './dispatch.mjs';
// Public metadata only. No URLs, targets or build flags come from the client.
import rows from './catalogue.json' with {type:'json'};
const feed='main-d958caf/aarch64_cortex-a73/';
import kernels from './kernels.json' with {type:'json'};
const index=new Map(rows.map(r=>[r[0],r]));
const names=rows.map(([n,t,c])=>(n+' '+t+' '+c).toLowerCase());
const json=(obj,status=200)=>Response.json(obj,{status,headers:{'Cache-Control':'no-store'}});
const error=(state,status)=>json({state},status);
const validProfile=(name,profile)=>{
  if(!profile.startsWith(feed))return false;
  const key=profile.slice(feed.length);
  if(name==='strongswan-default')return Object.hasOwn(kernels,key)&&kernels[key].recipe==='slim1611';
  return name.startsWith('kmod-')?Object.hasOwn(kernels,key):key==='userspace';
};
function search(params) {
  const q=(params.get('q')||'').trim().toLowerCase(), f=params.get('feed')||'';
  const page=Number(params.get('page')||0);
  if(q.length>80 || !Number.isInteger(page)||page<0||page>9999) return error('invalid');
  const matches=[[],[],[]];
  for(let i=0;i<rows.length;i++){
    const row=rows[i];
    if((!f||row[3]===f)&&names[i].includes(q)){
      const n=row[0].toLowerCase();
      matches[n===q?0:n.startsWith(q)?1:2].push(row);
    }
  }
  const all=matches.flat();
  return json({count:rows.length,total:all.length,items:all.slice(page*15,page*15+15)
    .map(([name,title,category,feed,version,target])=>({name,title,category,feed,version,target:!!target}))});
}
export async function store(req,env,ctx){
  const u=new URL(req.url), p=u.pathname;
  const sql=(q,...args)=>env.DB.prepare(q).bind(...args);
  const now=Math.floor(Date.now()/1000);
  if(p.startsWith('/ci/store/')){
    if(!env.QUEUE_KEY||req.method!=='POST'||req.headers.get('Authorization')!=='Bearer '+env.QUEUE_KEY)
      return error('denied',403);
    const run=Number(req.headers.get('X-Run')), op=p.slice('/ci/store/'.length);
    if(!Number.isSafeInteger(run)||run<1)return error('invalid',400);
    if(op==='claim'){
      const row=await sql(`UPDATE store_jobs SET state='preparing',started=?,changed=?,run=?,reason=NULL
        WHERE id=(SELECT id FROM store_jobs WHERE state='queued' ORDER BY created,id LIMIT 1)
        RETURNING name,profile`,now,now,run).first();
      if(!row)return json({});
      if(!index.get(row.name)?.[5]||!validProfile(row.name,row.profile))return error('invalid',400);
      return json(row);
    }
    if(!['building','signing','publishing','ready','failed'].includes(op))return error('invalid',400);
    const result=await sql(`UPDATE store_jobs SET state=?,changed=?,duration=CASE WHEN ?='ready' THEN ?-started ELSE NULL END,
      reason=CASE WHEN ?='failed' THEN state ELSE NULL END
      WHERE run=? AND state IN ('preparing','building','signing','publishing')`,op,now,op,now,op,run).run();
    if (result.meta.changes && ['ready','failed'].includes(op)) wake(env,ctx,true);
    return result.meta.changes?error(op):error('stale',409);
  }
  if(p==='/v2/search' && req.method==='GET')return search(u.searchParams);
  const name=p.split('/').pop(),profile=p.slice(4,-name.length-1);
  if(!['GET','POST'].includes(req.method)||!validProfile(name,profile)||p!=='/v2/'+profile+'/'+name)return error('profile');
  if(!index.has(name))return error('unknown');
  if(!index.get(name)[5])return error('restricted');
  const id=profile+'/'+name;
  if(req.method==='POST'){
    if(!(await env.LIMIT.limit({key:'store-'+(req.headers.get('CF-Connecting-IP')||'local')})).success)
      return error('busy');
    const accepted=await sql(`INSERT INTO store_jobs(id,name,profile,created,changed)
      SELECT ?,?,?,?,? WHERE (SELECT count(*) FROM store_jobs WHERE state='queued')<12
        AND (SELECT count(*) FROM store_jobs WHERE created>?)<48
      ON CONFLICT(id) DO UPDATE SET state='queued',created=excluded.created,changed=excluded.changed,
        started=NULL,run=NULL,reason=NULL,duration=NULL WHERE
        (state='failed' AND changed<=?) OR (state NOT IN ('queued','ready','failed') AND changed<=?)`,
      id,name,profile,now,now,now-86400,now-300,now-7200).run();
    // A duplicate may recover a missed dispatch, at most once per five minutes.
    const retry=!accepted.meta.changes && env.GH_DISPATCH_TOKEN &&
      await sql("UPDATE store_jobs SET changed=? WHERE id=? AND state='queued' AND changed<=?",now,id,now-300).run();
    if (accepted.meta.changes || retry?.meta?.changes) wake(env,ctx);
  }
  const row=await sql('SELECT * FROM store_jobs WHERE id=?',id).first();
  if(!row)return error(req.method==='POST'?'busy':'missing');
  let {state,run,reason}=row;
  if(!['queued','failed','ready'].includes(state)&&now-row.changed>=7200){state='failed';reason='timeout';}
  const info={state,run,reason,elapsed:Math.max(0,now-(row.started||row.created))};
  if(state==='queued'){
    info.position=1+(await sql("SELECT COUNT(*) AS n FROM store_jobs WHERE state='queued' AND (created,id)<(?,?)",row.created,id).first()).n;
  }else if(state==='ready'){
    const meta=await fetch('https://timofey-maykov.github.io/be7000-openwrt/feed/store/'+id+'/info.json');
    if(!meta.ok)return error('offline');
    return json({...await meta.json(),state,run});
  }else if(state!=='failed'){
    const stats=await sql("SELECT AVG(duration) AS mean,COUNT(*) AS n FROM (SELECT duration FROM store_jobs WHERE profile=? AND state='ready' ORDER BY changed DESC LIMIT 12)",profile).first();
    if(stats.n>=3)info.remaining=Math.round(stats.mean)-info.elapsed;
  }
  return json(info);
}
