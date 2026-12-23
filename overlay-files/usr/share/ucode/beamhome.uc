'use strict';
// Bounded traffic counters. Only aggregate byte totals can leave tmpfs.
export function record(old, reading) {
 let h=int(reading.ts/3600),day=reading.day;
 let days=[], previous=old.last, rx=0, tx=0;
 for(let row in (old.days ?? []))
  if(row.ts>reading.ts-30*86400 && row.ts<=reading.ts && row.key<=day)push(days,row);
 let valid=reading.rx!=null && reading.tx!=null && !!reading.dev;
 if(valid && previous && previous.dev==reading.dev && reading.ts>previous.ts &&
    reading.ts-previous.ts<=180 && reading.rx>=previous.rx && reading.tx>=previous.tx){
  rx=reading.rx-previous.rx;
  tx=reading.tx-previous.tx;
 }
 let hours=[];
 for(let row in (old.hours ?? []))if(row.key>h-24 && row.key<=h)push(hours,row);
 if(valid){
  if(!length(hours)||hours[-1].key!=h)push(hours,{key:h,rx:0,tx:0});
  if(!length(days)||day>days[-1].key)push(days,{key:day,rx:0,tx:0});
  while(length(days)>30)shift(days);
  hours[-1].rx+=rx; hours[-1].tx+=tx;
  if(days[-1].key==day){days[-1].ts=reading.ts;days[-1].rx+=rx;days[-1].tx+=tx;}
 }
 let seen=old.seen ?? {},events=old.events ?? [];
 for(let d in reading.devices){
  if(!d.mac || (d.state!='wifi' && d.state!='lan'))continue;
  if(old.started && !seen[d.mac]){
   push(events,{mac:d.mac,name:substr(d.name||d.mac,0,64),ts:reading.ts});
   while(length(events)>32)shift(events);
  }
  seen[d.mac]=reading.ts;
 }
 for(let mac,ts in seen)if(ts<reading.ts-30*86400)delete seen[mac];
 let ids=keys(seen);
 if(length(ids)>512){
  sort(ids,(a,b)=>seen[a]-seen[b]);
  for(let i=0;i<length(ids)-512;i++)delete seen[ids[i]];
 }
 return {started:true,seen,events,hours,days,ts:reading.ts,checkpoint:old.checkpoint ?? 0,
  last:valid?{ts:reading.ts,dev:reading.dev,rx:reading.rx,tx:reading.tx}:null};
}
