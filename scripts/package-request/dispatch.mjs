// Queue state is authoritative. A failed wake-up never loses a request.
const endpoint='https://api.github.com/repos/timofey-maykov/be7000-openwrt/actions/workflows/package-request.yml/dispatches';

export function wake(env,ctx,drain=false){
  if (!ctx || !env.GH_DISPATCH_TOKEN) return;
  ctx.waitUntil((async()=>{
    if (drain) {
      const pending=await env.DB.prepare(
        "SELECT 1 AS pending FROM store_jobs WHERE state=? UNION ALL SELECT 1 FROM builds WHERE state=? LIMIT 1"
      ).bind('queued','queued').first();
      if (!pending) return;
    }
    const res=await fetch(endpoint,{
      method:'POST',redirect:'manual',signal:AbortSignal.timeout(10000),
      headers:{Authorization:'Bearer '+env.GH_DISPATCH_TOKEN,
        'User-Agent':'Beam-WRT-Store','Content-Type':'application/json',Accept:'application/vnd.github+json'},
      body:JSON.stringify({ref:'main'})
    });
    if (!res.ok) console.warn('Queue wake-up failed',res.status);
  })().catch(e=>console.warn('Queue wake-up unavailable, scheduled retry',e.name)));
}
