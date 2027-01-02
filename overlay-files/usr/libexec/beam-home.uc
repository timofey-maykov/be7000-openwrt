'use strict';
import * as fs from 'fs';
import { record } from 'beamhome';
import { cursor } from 'uci';
import { connect } from 'ubus';
import { sha256, sha256_file } from 'digest';

let request;
const op=ARGV[0], bus=connect(), live=cursor();
const stage='/tmp/beam-home-stage', guard='/usr/libexec/beam-home-guard ';
const names=['network','dhcp','firewall','wireless','system','hybrid-failover'];
const read = (path) => trim(fs.readfile(path) ?? '');
const online = (dev) => bus.call('network.interface.'+dev,'status',{}) ?? {};
const command = (s) => { let p=fs.popen(s,'r'); let v=p?.read('all'); p?.close(); return trim(v ?? ''); };
function supportsInstaller(){
 return read('/tmp/sysinfo/board_name')=='xiaomi,be7000' &&
  !!match(read('/etc/be7000-release'),/(^|\n)VERSION=v?1[.]6[.]8(\n|$)/);
}
const first=!!fs.stat('/etc/beam-home.first') && !fs.stat('/etc/beam-home.done');
const preparing=first && (!fs.stat('/etc/.be7000_secure_defaults') || !!fs.stat('/etc/be7000-stock-wifi.pending'));
const locked=!!match(read('/etc/shadow'),/(^|\n)root::/);
const random=()=>read('/proc/sys/kernel/random/uuid');
const need=(ok,msg)=>{if(!ok) die(msg ?? 'invalid');};
function revision(){
 let raw=read('/tmp/beam-home.salt');
 if(!raw){
  let fd=fs.open('/tmp/beam-home.salt','wx',0600);
  if(fd){fd.write(random());fd.close();}
  raw=read('/tmp/beam-home.salt');
 }
 need(length(raw)>16,'retry');
 for(let file in names) raw+='|'+(sha256_file('/etc/config/'+file) ?? '-');
 return sha256(raw);
}
function pending(){
 let parts=split(read('/etc/beam-home.revert/pending'),' ');
 if(!parts[0])return null;
 let remaining=max(0,int(parts[1])-int(split(read('/proc/uptime'),'.')[0]));
 return {id:parts[0],remaining,wait:max(0,remaining-114)};
}
function wifi(){
 let nets=[], blocked=false, bands={}, radios={}, home=[];
 live.foreach('wireless','wifi-device',function(d){radios[d['.name']]=d;});
 live.foreach('wireless','wifi-iface',function(a){
  if(a.mode!='ap'||a.disabled=='1'||join(' ',type(a.network)=='array'?a.network:[a.network])!='lan')return;
  let r=radios[a.device];
  if(!r||r.disabled=='1')return;
  let b=r.band;
  if(bands[b]||!a.ssid||a.mld||a.mlo=='1'||a.be7000_mlo=='1'||a.wpa_psk_file||a.sae_password||
    index(['2g','5g'],b)<0||index(['psk2','sae','sae-mixed'],a.encryption)<0||type(a.key)!='string'||length(a.key)<8)blocked=true;
  bands[b]=a; push(home,a);
  push(nets,{ssid:a.ssid,band:b,channel:r.channel,country:r.country,width:r.htmode,security:a.encryption,mlo:!!(a.mld||a.mlo=='1'||a.be7000_mlo=='1')});
 });
 return {nets,home,bands,simple:!blocked&&length(home)>0,same:length(home)==2 && home[0].key==home[1].key};
}
function str(v,lo,hi){
 need(type(v)=='string' && length(v)>=lo && length(v)<=hi && !match(v,/[[:cntrl:]]/));
 return v;
}
function ip(v){
 need(match(str(v,7,15),/^[0-9]{1,3}(\.[0-9]{1,3}){3}$/));
 let n=0;
 for(let p in split(v,'.')){need(+p<=255 && (length(p)==1 || substr(p,0,1)!='0'));n=n*256+(+p);}
 return n;
}
function prefix(v){
 let n=ip(v), b=4294967295-n;
 need(n>0&&(b&(b+1))==0);return n;
}
function overlaps(a,mask,b,other){return ((a^b)&mask&other)==0;}
function hostAddress(a,m){
 let host=a&(~m&4294967295);
 return a>=16777216 && a<3758096384 && (a>>24)!=127 && host!=0 && host!=(~m&4294967295);
}
function firewallReady(){
 return !!fs.stat('/sbin/fw4') && system('/etc/init.d/firewall enabled >/dev/null 2>&1 && /usr/sbin/nft list chain inet fw4 input >/dev/null 2>&1')==0;
}
// Daily access windows are expressed in the router's local firewall time.
// Only sections created by this panel can be replaced or deleted.
function deviceId(mac){
 need(match(mac ?? '',/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/) && mac!='00:00:00:00:00:00' && match(mac,/^.[02468ace]/));
 return 'bh_'+join('',split(mac,':'));
}
function localAddress(addr){
 try {
  let a=ip(addr), b=ip(live.get('network','lan','ipaddr')), m=prefix(live.get('network','lan','netmask') ?? '255.255.255.0');
  return a!=b && hostAddress(a,m) && overlaps(a,m,b,m);
 }catch(e){return false;}
}
function networkRole(){
 let lan=false,wan=false;
 live.foreach('firewall','zone',function(z){
  let nets=type(z.network)=='array'?z.network:split(z.network ?? '',' ');
  if(z.name=='lan' && index(nets,'lan')>=0)lan=true;
  if(z.name=='wan' && index(nets,'wan')>=0)wan=true;
 });
 return lan&&wan&&live.get('network','lan','beam_home_ap')!='1';
}
const weekdays=['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
function weekMask(days,offset){
 if(days==null || days=='1111111')return null;
 need(type(days)=='string' && match(days,/^[01]{7}$/) && days!='0000000');
 let list=[];
 for(let i=0;i<7;i++)if(substr(days,i,1)=='1')push(list,weekdays[(i+offset)%7]);
 return join(' ',list);
}
function accessRule(mac,start,end,days,offset){
 let when=weekMask(days,offset ?? 0);
 let cfg={name:'Beam Home '+mac,src:'lan',dest:'wan',src_mac:[mac],proto:'all',target:'REJECT'};
 if(when)cfg.weekdays=when;
 if(start)cfg.start_time=start+':00';
 if(end)cfg.stop_time=end+':00';
 return cfg;
}
function sameOptions(row,kind,expected){
 if(!row||row['.type']!=kind)return false;
 for(let k,v in expected)if(sprintf('%J',row[k])!=sprintf('%J',v))return false;
 for(let k in keys(row))if(substr(k,0,1)!='.' && expected[k]==null)return false;
 return true;
}
function readAccess(mac,id){
 let a=live.get_all('firewall',id), b=live.get_all('firewall',id+'_night');
 if(!a&&!b)return {mode:'allow'};
 let start=substr(a?.start_time ?? '',0,5),end=substr((b ?? a)?.stop_time ?? '',0,5);
 let days='';
 if(a?.weekdays){
  if(!start||type(a.weekdays)!='string')return {mode:'custom'};
  for(let day in weekdays)days+=(index(split(a.weekdays,' '),day)>=0?'1':'0');
  if(days=='0000000')return {mode:'custom'};
 }else days='1111111';
 if(!sameOptions(a,'rule',accessRule(mac,start,b?null:end,days)) ||
    (b&&!sameOptions(b,'rule',accessRule(mac,null,end,days,1))) || (!!start!=!!end))return {mode:'custom'};
 return start?{mode:'schedule',start,end,days}:{mode:'pause'};
}
function bindOptions(mac,addr){return {mac:[mac],ip:addr};}
// Hybrid Failover owns the engine. Expose section IDs only, never credentials.
function routeInfo(){
 let hf='hybrid-failover', installed=!!fs.stat('/etc/config/'+hf), sections=[], legacy=false;
 if(installed){
  live.foreach(hf,null,function(s){
   for(let k in ['include_source_ips','exclude_source_ips','fully_routed_ips'])
    if(length(s[k] ?? ''))legacy=true;
   if(s['.type']=='section' && s.connection_type=='vpn' && s.enabled=='1' && !s['.anonymous'] &&
      match(s['.name'],/^[A-Za-z0-9_]{1,64}$/))push(sections,s['.name']);
  });
 }
 return {installed,sections,legacy,enabled:installed && live.get(hf,'settings','enabled')=='1' && !!fs.stat('/etc/init.d/hybrid-failover')};
}
function routeOptions(addr,mode,section){
 let rule={ip:addr,mode};
 if(mode=='full_route')rule.section=section;
 return rule;
}
function matchSource(rule,addr){
 if(type(rule)!='string'||!addr)return true;
 if(rule==addr)return true;
 try{
  let pair=split(rule,'/'),a=ip(pair[0]),b=ip(addr);
  if(length(pair)==1)return a==b;
  if(length(pair)!=2||!match(pair[1],/^[0-9]{1,2}$/)||int(pair[1])>32)return true;
  let bits=32-int(pair[1]);
  return (a>>bits)==(b>>bits);
 }catch(e){return true;}
}
function routeState(mac,addr,rules){
 let id=deviceId(mac),own=null;
 for(let s in rules){
  if(s['.name']==id)own=s;
  else if(matchSource(s.ip,addr))return {mode:'custom'};
 }
 if(!own)return {mode:'default'};
 if(!addr||(own.mode=='full_route'&&!own.section)||index(['full_route','exclude'],own.mode)<0 ||
    !sameOptions(own,'client_rule',routeOptions(addr,own.mode,own.section)))return {mode:'custom'};
 return {mode:own.mode,section:own.section};
}
function topology(){
 let installed=!!fs.stat('/usr/share/luci/menu.d/luci-app-roamd.json');
 if(index(bus.list() ?? [],'roamd')<0)return {installed,nodes:[],links:{}};
 let s=bus.call('roamd','mesh_status',{}),nodes=[],links={},owners={},hosts={};
 if(!s)return {installed,nodes,links};
 for(let a in (s.self_aps ?? []))if(a.bssid)owners[a.bssid]='controller';
 for(let m in (s.members ?? []))
  for(let a in (m.aps ?? []))if(a.bssid)owners[a.bssid]=m.id;
 for(let m in (s.members ?? [])){
  if(!m.id||length(nodes)>=64)continue;
  push(nodes,{id:m.id,name:m.name||m.hostname||m.id,online:!!m.online,count:m.client_count,
    parent:m.online && m.via?(m.via=='controller'?'controller':owners[m.via]):null});
 }
 for(let d in (bus.call('roamd','mesh_clients',{})?.clients ?? [])){
  if(d.state=='online' && d.mac && match(d.mac,/^([a-f0-9]{2}:){5}[a-f0-9]{2}$/i)){links[lc(d.mac)]=d.node||'controller';hosts[lc(d.mac)]=d.host||d.mac;}
 }
 return {installed,active:true,nodes,links,hosts,name:s.controller_name};
}


function clientPolicy(rows){
 let rules=[];
 if(fs.stat('/etc/config/hybrid-failover'))live.foreach('hybrid-failover','client_rule',function(s){push(rules,s);});
 // Retain offline clients which have rules, so the owner can undo them.
 for(let kind in ['firewall','dhcp']){
  live.foreach(kind,kind=='firewall'?'rule':'host',function(s){
   if(!match(s['.name'],/^bh_[0-9a-f]{12}$/))return;
   let mac=(kind=='firewall'?s.src_mac:s.mac)?.[0];
   if(!match(mac ?? '',/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/)||!match(mac,/^.[02468ace]/)||mac=='00:00:00:00:00:00'||deviceId(mac)!=s['.name'])return;
   rows[mac] ??= {mac,name:mac,state:'saved'};
   if(kind=='dhcp')rows[mac].ip ??= s.ip;
  });
 }
 for(let mac,row in rows){
  if(!match(mac,/^.[02468ace]/)||mac=='00:00:00:00:00:00'||!match(mac,/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/))continue;
  let id=deviceId(mac), bind=live.get_all('dhcp',id);
  row.access=readAccess(mac,id);
  row.bound=sameOptions(bind,'host',bindOptions(mac,bind?.ip));
  row.local=localAddress(row.ip);
  row.route=routeState(mac,row.ip,rules);
  if(row.bound && row.ip!=bind.ip)row.bound=false;
  if(bind&&!row.bound)row.bindingConflict=true;
 }
}
// Display labels are local metadata. Never write DHCP, roamd or policy options.
function deviceNames(){
 let result={};
 for(let cfg in ['roamd','beam_names']){
  if(!fs.stat('/etc/config/'+cfg))continue;
  live.foreach(cfg,'device',function(s){
   let mac=lc(s.mac ?? '');
   if(!match(mac,/^([a-f0-9]{2}:){5}[a-f0-9]{2}$/)||!s.alias)return;
   result[mac] ??= {};
   result[mac][cfg=='roamd'?'fallback':'alias']=s.alias;
  });
 }
 return result;
}
function renameDevice(d){
 need(!first&&!locked&&!preparing&&!pending(),'busy');
 need(type(d.mac)=='string' && type(d.name)=='string');
 let mac=lc(d.mac), id=deviceId(mac), label=trim(d.name);
 need(length(label)<=192 && !match(d.name,/[[:cntrl:]<>]/));
 let chars=0;
 for(let i=0;i<length(label);i++)if((ord(label,i)&192)!=128)chars++;
 need(chars<=48);
 let cfg='beam_names', path='/etc/config/'+cfg, c=cursor();
 if(!fs.stat(path))need(fs.writefile(path,'\n'),'space');
 need(c.load(cfg),'space');
 let current=c.get_all(cfg,id);
 need(!current||current.mac==mac,'invalid');
 if(d.previous!=null)need(d.previous==(current?.alias ?? ''),'stale');
 if(!length(label)){
  if(!current)return {ok:true};
  need(c.delete(cfg,id),'space');
 }else{
  if(current?.alias==label)return {ok:true};
  if(!current){
   let count=0;
   c.foreach(cfg,'device',function(){count++;});
   need(count<512,'space');
   need(c.set(cfg,id,'device') && c.set(cfg,id,'mac',mac),'space');
  }
  need(c.set(cfg,id,'alias',label),'space');
 }
 need(c.commit(cfg),'space');
 return {ok:true};
}
function clients(mesh,display){
 let rows={};
 for(let line in split(read('/tmp/dhcp.leases'),'\n')){
  let f=split(line,' ');
  if(length(f)<4||!match(f[1],/^([a-f0-9]{2}:){5}[a-f0-9]{2}$/i))continue;
  rows[lc(f[1])]={mac:lc(f[1]),ip:f[2],name:f[3]=='*'?f[2]:f[3],state:'lease'};
 }
 for(let line in split(command('ip neigh show dev br-lan 2>/dev/null'),'\n')){
  let m=match(line,/^([0-9.]+).*lladdr ([a-f0-9:]+).*(REACHABLE|DELAY|PROBE)$/i);
  if(!m)continue;
  let mac=lc(m[2]);rows[mac] ??= {mac,ip:m[1],name:m[1]}; rows[mac].state='lan';
 }
 for(let name in (bus.list() ?? [])){
  if(!match(name,/^hostapd\.[a-zA-Z0-9_-]+$/))continue;
  let stations=bus.call(name,'get_clients',{})?.clients ?? {};
  let extra=match(name,/^hostapd\.ap-mld[0-9]{1,3}$/)?bus.call('be7000-wifi5g','clients',{ifname:substr(name,8)})?.clients:null;
  for(let addr,sta in stations){
   if(!sta.assoc && !sta.authorized)continue;
   let mac=lc(addr);rows[mac] ??= {mac,name:mac};
   rows[mac].state='wifi'; rows[mac].signal=sta.signal;rows[mac].down=sta.bytes?.tx;rows[mac].up=sta.bytes?.rx;rows[mac].mhz=sta.freq;
   let caps=extra?.[mac];
   if(caps?.state=='mlo'){
    rows[mac].mlo=true;rows[mac].links=caps.links?length(caps.links):null;rows[mac].maxLinks=caps.max_links;
   }
  }
 }
 if(mesh?.active)for(let mac,node in mesh.links){
  rows[mac] ??= {mac,name:mesh.hosts[mac]||mac};
  rows[mac].state='wifi';
 }
 let labels=display?deviceNames():{};
 for(let mac,entry in labels)if(entry.alias)rows[mac] ??= {mac,name:mac,state:'saved'};
 clientPolicy(rows);
 if(display)for(let mac,row in rows){
  row.original=row.name;
  row.alias=labels[mac]?.alias ?? '';
  row.name=row.alias||labels[mac]?.fallback||row.original;
 }
 let result=[];for(let mac,row in rows)push(result,row);return result;
}
function setClient(c,p,rows,ready){
 let mac=p.mac, id=deviceId(mac), found=null;
 for(let row in rows)if(row.mac==mac)found=row;
 need(found,'stale');
 if(p.mode=='bind'||p.mode=='release'){
  if(p.mode=='release'){
   need(found.route.mode=='default','custom');
   need(found.bound && c.delete('dhcp',id),'custom');return;
  }
  need(found.local && p.ip==found.ip && !found.bound && !c.get('dhcp',id),'stale');
  need(live.get('dhcp','lan') && live.get('dhcp','lan','ignore')!='1' && live.get('network','lan','beam_home_ap')!='1','custom');
  c.foreach('dhcp','host',function(s){
   let list=type(s.mac)=='array'?s.mac:split(s.mac ?? '',' ');
   for(let v in list)need(lc(v)!=mac,'occupied');
   need(s.ip!=p.ip,'occupied');
  });
  for(let other in rows)need(other.ip!=p.ip || other.mac==mac,'occupied');
  need(c.set('dhcp',id,'host'));
  for(let k,v in bindOptions(mac,p.ip))need(c.set('dhcp',id,k,v));
  return;
 }
 need(index(['pause','schedule','allow'],p.mode)>=0);
 need(found.access.mode!='custom','custom');
 if(p.mode!='allow'){
  need((found.local||found.access.mode!='allow')&&networkRole(),'custom');
  need(ready,'firewall');
 }
 if(found.access.mode!='allow'){
  need(c.delete('firewall',id));
  if(c.get('firewall',id+'_night'))need(c.delete('firewall',id+'_night'));
 }
 if(p.mode=='allow')return;
 let rules=[accessRule(mac,null,null)];
 if(p.mode=='schedule'){
  for(let v in [p.start,p.end])need(match(str(v,5,5),/^([01][0-9]|2[0-3]):[0-5][0-9]$/));
  need(p.start!=p.end);
  if(p.start<p.end)rules=[accessRule(mac,p.start,p.end,p.days)];
  else rules=[accessRule(mac,p.start,null,p.days),accessRule(mac,null,p.end,p.days,1)];
 }
 for(let n=0;n<length(rules);n++){
  let section=id+(n?'_night':'');
  need(c.set('firewall',section,'rule'));
  for(let k,v in rules[n])need(c.set('firewall',section,k,v));
 }
}
function changeClients(c,p){
 need(type(p)=='object');
 let group=p.macs!=null;
 let targets=group?p.macs:[p.mac];
 need(type(targets)=='array' && length(targets)>0 && length(targets)<=32);
 if(group)need(p.mac==null && index(['pause','schedule','allow'],p.mode)>=0);
 // One snapshot and one UCI transaction, even when applying a family rule.
 let rows=clients(), seen={}, ready=index(['pause','schedule'],p.mode)>=0 && firewallReady();
 for(let mac in targets){
  need(type(mac)=='string');
  let id=deviceId(mac);
  need(!seen[id]); seen[id]=true;
  setClient(c,{mac,mode:p.mode,start:p.start,end:p.end,days:p.days,ip:p.ip},rows,ready);
 }
}
function setResolvers(c,d){
 need(c.get('network','lan','beam_home_ap')!='1' && index(['dhcp','pppoe','static'],c.get('network','wan','proto'))>=0,'custom');
 need(type(d.servers)=='array' && length(d.servers)<=2);
 let old=c.get('network','wan','dns');
 if(old){
  for(let addr in (type(old)=='array'?old:[old]))need(match(addr,/^[0-9.]+$/),'custom');
 }
 if(!length(d.servers)){
  need(c.get('network','wan','proto')!='static');
  c.delete('network','wan','peerdns');c.delete('network','wan','dns');
  return;
 }
 let seen={};
 for(let addr in d.servers){
  let n=ip(addr);
  need(n>=16777216 && n<3758096384 && (n>>24)!=127 && !seen[addr] && addr!=c.get('network','lan','ipaddr'));
  seen[addr]=true;
 }
 need(c.set('network','wan','dns',d.servers));
 need(c.set('network','wan','peerdns','0'));
}

function changeRoute(c,p){
 let hf='hybrid-failover',info=routeInfo(),id=deviceId(p.mac),target=null;
 need(info.enabled&&!info.legacy&&networkRole(),'custom');
 need(index(['full_route','exclude','default'],p.mode)>=0);
 for(let d in clients()){
  if(d.mac==p.mac)target=d;
  else need(d.ip!=p.ip,'occupied');
 }
 need(target?.bound && target.local && target.ip==p.ip && c.get('dhcp',id,'ip')==p.ip,'stale');
 need(target.route && target.route.mode!='custom','custom');
 if(c.get(hf,id))need(c.get(hf,id)=='client_rule' && c.delete(hf,id),'custom');
 if(p.mode=='default')return;
 if(p.mode=='full_route')need(type(p.section)=='string'&&index(info.sections,p.section)>=0,'custom');
 need(c.set(hf,id,'client_rule'));
 for(let key,val in routeOptions(p.ip,p.mode,p.section))need(c.set(hf,id,key,val));
}
// The collector runs under procd, never as a user-supplied RPC method.
const counters='/tmp/beam-home-metrics/state',ledger='/etc/beam-home.usage';
function metrics(){
 for(let path in [counters,ledger]){
  try{
   let state=json(read(path));
   if(type(state)=='object' && type(state.days)=='array' && type(state.hours)=='array')return state;
  }catch(e){}
 }
 return {};
}
function saveMetrics(path,data){
 let output=sprintf('%J',data);
 let file=fs.open(path+'.new','wx',0600);
 if(!file)return false;
 let n=file.write(output);
 file.close();
 if(n==length(output) && fs.rename(path+'.new',path))return true;
 fs.unlink(path+'.new');
 return false;
}
function collect(){
 let now=time();
 if(now<1672531200)return;
 let dir='/tmp/beam-home-metrics';
 if(!fs.lstat(dir))need(fs.mkdir(dir,0700));
 need(fs.lstat(dir)?.type=='directory' && fs.stat(dir).uid==0 && (fs.stat(dir).mode&077)==0);
 let own=live.get('network','lan','beam_home_ap')!='1';
 let dev=own?online('wan').l3_device:null;
 let stats=dev && match(dev,/^[a-zA-Z0-9_.-]+$/)?bus.call('network.device','status',{name:dev})?.statistics:null;
 let stamp=command('date +%Y-%m-%d');
 let entry=record(metrics(),{ts:now,day:stamp,dev,rx:stats?.rx_bytes,tx:stats?.tx_bytes,devices:clients(topology())});
 if(stats?.rx_bytes!=null && now-entry.checkpoint>=21600 && length(entry.days)){
  fs.unlink(ledger+'.new');
  if(saveMetrics(ledger,{hours:entry.hours,days:entry.days,checkpoint:now}))entry.checkpoint=now;
 }
 fs.unlink(counters+'.new');
 need(saveMetrics(counters,entry));
}

function resources(){
 let mem=read('/proc/meminfo'),load=split(read('/proc/loadavg'),' ')[0];
 let total=match(mem,/MemTotal:\s+([0-9]+)/)?.[1],avail=match(mem,/MemAvailable:\s+([0-9]+)/)?.[1];
 let space=split(command("df -kP /overlay 2>/dev/null | tail -n 1"),/\s+/);
 return {memory:total?int(total):null,available:avail?int(avail):null,load,
  total:length(space)>=6?int(space[1]):null,free:length(space)>=6?int(space[3]):null};
}
function snapshot(){
 let history=metrics(), mesh=topology();
 let w=wifi(), wan=online('wan'),lan=online('lan'),mode=live.get('network','lan','beam_home_ap')=='1'?'ap':live.get('network','wan','proto');
 let uplink=mode=='ap'?lan:wan;
 let dev=uplink.l3_device,stats=dev && match(dev,/^[a-zA-Z0-9_.-]+$/)?bus.call('network.device','status',{name:dev})?.statistics:null;
 let board=bus.call('system','board',{}), info=bus.call('system','info',{});
 let guest=live.get_all('wireless','bwguest');
 let stamp=read('/etc/.be7000_stock_imported'),version=match(read('/etc/be7000-release'),/(^|\n)VERSION=v?([a-zA-Z0-9.-]+)/);
 let f='/tmp/beam-fixes/status',fixes=null;
 try {let v=json(read(f));if(type(v)=='array')fixes=length(v);}catch(e){}
 let actual=bus.call('network.wireless','status',{}),active=0;
 if(actual)for(let r,obj in actual)if(obj.up)active++;
 let admin=bus.call('session','get',{ubus_rpc_session:request.ubus_rpc_session ?? ''})?.values?.username=='root';
 let factory=false;
 for(let a in w.home)if(a.ssid=='OpenWrt-BE7000' && index(read('/etc/init.d/be7000-wifi-defaults'),'\nKEY='+a.key+'\n')>=0)factory=true;
 let host=split(read('/tmp/hosts/beam-home'),' ')[1] ?? '';
 let linked=!!fs.stat('/etc/beam-profile-key') && read('/tmp/beam-profile-state')=='linked';
 let legacy=!!fs.stat('/etc/beam-home-tls/server');
 let enabled=!!fs.stat('/etc/beam-home-tls/enabled');
 let tlsState=read('/tmp/beam-home-tls.state');
 if(!legacy && (!enabled || tlsState!='ready'))host='';
 return {api:1,homeHost:match(host,/^bh-([0-9a-f]{12}|[0-9a-f]{32}\.home)\.beamwrt\.cc$/)?host:null,
  homeTLS:admin&&!legacy?{linked,enabled,state:enabled?(tlsState||'preparing'):'off'}:null,admin,first,preparing,needsPassword:locked,imported:!!length(stamp),
  importedBands:filter(['2g','5g'],b=>index(stamp,'wifi_'+b+'=yes')>=0),
  wanProto:live.get('network','wan','proto'),remoteInstalled:!!fs.stat('/usr/share/luci/menu.d/luci-app-beam-remote.json'),factory,revision:revision(),pending:pending(),
  usage:{hours:history.hours??[],days:history.days??[],ts:history.ts},events:history.events??[],
  mesh,vpn:routeInfo(),resources:resources(),accessControl:networkRole()&&firewallReady(),reserve:mode!='ap'&&!!live.get('dhcp','lan')&&live.get('dhcp','lan','ignore')!='1',
  resolvers:live.get('network','wan','dns'),dnsAuto:live.get('network','wan','peerdns')!='0',effectiveDNS:uplink['dns-server'],
  zone:read('/etc/TZ'),clock:command('date +%H:%M'),
  services:{storage:!!fs.stat('/usr/share/luci/menu.d/luci-app-be7000-storage.json'),docker:!!fs.stat('/usr/share/luci/menu.d/luci-app-be7000-docker.json'),
  ppe:!!fs.stat('/usr/share/luci/menu.d/luci-app-be7000-ppe.json'),addons:!!fs.stat('/usr/share/luci/menu.d/luci-app-be7000-addons.json')},
  model:board?.model ?? read('/tmp/sysinfo/board_name'), version:version?.[2], uptime:info?.uptime,
  mode, ip:lan['ipv4-address']?.[0]?.address ?? live.get('network','lan','ipaddr'),
  wan:uplink['ipv4-address']?.[0]?.address, up:!!uplink.up,dns:length(uplink['dns-server'] ?? [])>0,
  rx:stats?.rx_bytes,tx:stats?.tx_bytes,clients:clients(mesh,true),radios:actual?active:null,
  networks:w.nets, editable:w.simple,sameKey:w.same,guest:guest?.beam_guest=='1'?guest.ssid:null,
  guestAvailable:!!w.bands['2g'] && mode!='ap' && (!guest || guest.beam_guest=='1') && firewallReady(),
  fixBootstrap:supportsInstaller(),manualFixes:!!fs.stat('/usr/share/rpcd/ucode/beam-check-now'),
  fixManager:!!fs.stat('/usr/sbin/beam-fixes'), rescue:!!fs.stat('/usr/share/luci/menu.d/luci-app-beam-rescue.json'),
  fixReboot:!!fs.stat('/tmp/beam-fixes/reboot'),
  fixes, fixError:!!fs.stat('/tmp/beam-fixes/error'),
  store:!!fs.stat('/etc/beam-store-url'), profile:!!fs.stat('/usr/share/luci/menu.d/luci-app-beam-profile.json'),
  quick:!!fs.stat('/usr/share/luci/menu.d/luci-app-beam-quick.json')};
}
function setWan(c,d){
 let wan=c.get_all('network','wan'),lan=c.get_all('network','lan'), dev=wan?.device;
 need(lan?.proto=='static'&&lan.beam_home_ap!='1'&&type(lan.ipaddr)=='string'&&index(['dhcp','pppoe','static'],wan?.proto)>=0,'custom');
 let base=wan.beam_home_base ?? dev;
 need(type(base)=='string' && match(base,/^(wan|eth[0-9]+)$/) && (dev==base||match(dev,/^(wan|eth[0-9]+)\.[0-9]+$/)),'custom');
 let mode=d.mode;
 need(index(['dhcp','pppoe','static','ap'],mode)>=0);
 if(mode=='ap'){
  need(!c.get('wireless','bwguest') && c.get('dhcp','lan') && lan.device=='br-lan','custom');
  let address=ip(d.ip),mask=prefix(d.mask),gw=ip(d.gateway);
  need(match(d.ip,/^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)/) && address!=gw && overlaps(address,mask,gw,mask) && hostAddress(address,mask) && hostAddress(gw,mask));
  // LAN to LAN only. The uplink port is deliberately not bridged.
  for(let k in ['ip6assign','ip6hint','ip6class'])c.delete('network','lan',k);
  for(let k,v in {ipaddr:d.ip,netmask:d.mask,gateway:d.gateway,dns:[d.gateway],beam_home_ap:'1'})need(c.set('network','lan',k,v));
  for(let k,v in {ignore:'1',ra:'disabled',dhcpv6:'disabled',ndp:'disabled'})need(c.set('dhcp','lan',k,v));
  for(let n in ['wan','wan6'])if(c.get('network',n))need(c.set('network',n,'auto','0'));
  return;
 }
 let vlan=d.vlan ?? '';
 if(vlan!='')need(type(vlan)=='string' && match(vlan,/^[1-9][0-9]{0,3}$/) && +vlan<=4094);
 let link=vlan==''?base:base+'.'+vlan;
 if(dev!=link){
  need(!wan.device || wan.beam_home_base || dev==base,'custom');
  c.foreach('network','device',function(r){need(r.name!=link && r.type!='bridge-vlan','custom');});
  c.foreach('network','interface',function(r){need(r['.name']=='wan'||r.device!=link,'custom');});
  need(c.set('network','wan','device',link));
  need(c.set('network','wan','beam_home_base',base));
  if(c.get('network','wan6','device')==dev)need(c.set('network','wan6','device',link));
 }
 for(let key in ['username','password','ipaddr','gateway','netmask','dns','peerdns','auto'])c.delete('network','wan',key);
 need(c.set('network','wan','proto',mode));
 if(mode=='pppoe'){
  need(c.set('network','wan','username',str(d.username,1,128)));
  need(c.set('network','wan','password',str(d.password,1,128)));
 }
 if(mode=='static'){
  let a=ip(d.ip),m=prefix(d.mask),g=ip(d.gateway);
  need(a!=g&&hostAddress(a,m)&&hostAddress(g,m)&&overlaps(a,m,g,m)&&!overlaps(a,m,ip(lan.ipaddr),prefix(lan.netmask ?? '255.255.255.0')),'subnet');
  ip(d.dns);
  for(let k,v in {ipaddr:d.ip,netmask:d.mask,gateway:d.gateway,dns:[d.dns]})need(c.set('network','wan',k,v));
 }
}
function setWifi(c,d){
 let w=wifi();need(w.simple,'complex');
 let name=str(d.name,1,32);need(length(trim(name))>0);
 if(d.split)need(w.bands['2g']&&w.bands['5g'] && str(d.second,1,32)!=name && length(trim(d.second))>0);
 if(!d.split && length(w.home)>1 && !w.same && !d.key)die('password');
 if(d.key)str(d.key,8,63);
 for(let ap in w.home){
  let five=ap.device==w.bands['5g']?.device;
  let next=d.split && five ? d.second:name;
  let security=five ? d.security5:d.security2;
  if(security!=null){
   need(d.split && index(['psk2','sae-mixed','sae'],security)>=0);
   if(security!=ap.encryption){
    need(length(d.key || ap.key)<=63,'password');
    need(c.set('wireless',ap['.name'],'encryption',security));
    // Use the corresponding hostapd PMF default when switching WPA modes.
    c.delete('wireless',ap['.name'],'ieee80211w');
   }
  }
  need(c.set('wireless',ap['.name'],'ssid',next));
  if(d.key)need(c.set('wireless',ap['.name'],'key',d.key));
 }
}

// Match the Quick Settings guest layout. Only delete a verified, managed set.
function setGuest(c,d){
 let key='bwguest', device='br-bwguest', radio=wifi().bands['2g'];
 need(c.get('network','lan','beam_home_ap')!='1' && !!fs.stat('/sbin/fw4'),'custom');
 let rules=[
  ['network','device','bwguest_br',{type:'bridge',name:device,bridge_empty:'1',ipv6:'0'}],
  ['network','interface',key,{proto:'static',device,ipaddr:'192.168.73.1',netmask:'255.255.255.0',delegate:'0'}],
  ['dhcp','dhcp',key,{interface:key,start:'100',limit:'100',leasetime:'4h',ra:'disabled',dhcpv6:'disabled'}],
  ['firewall','zone',key,{name:key,network:[key],device:[device],input:'REJECT',output:'ACCEPT',forward:'REJECT'}],
  ['firewall','rule','bwguest_dns',{name:'Guest-DNS',src:key,proto:['tcp','udp'],dest_port:'53',target:'ACCEPT',family:'ipv4'}],
  ['firewall','rule','bwguest_dhcp',{name:'Guest-DHCP',src:key,proto:'udp',dest_port:'67',target:'ACCEPT',family:'ipv4'}],
  ['firewall','rule','bwguest_private',{name:'Guest-Block-Private',src:key,dest:'*',proto:'all',family:'ipv4',
    dest_ip:['10.0.0.0/8','172.16.0.0/12','192.168.0.0/16','100.64.0.0/10','169.254.0.0/16'],target:'REJECT'}],
  ['firewall','rule','bwguest_web',{name:'Guest-Internet',src:key,dest:'wan',proto:'all',family:'ipv4',target:'ACCEPT'}]
 ];
 let existing=c.get_all('wireless',key);
 if(d.remove)need(existing?.beam_guest=='1'&&existing.network==key&&existing.mode=='ap','custom');
 else{
  need(firewallReady(),'firewall');
  for(let iface in ['wan','lan']){
   for(let addr in (online(iface)['ipv4-address'] ?? [])){
    need(addr.mask>=0&&addr.mask<=32,'custom');
    let other=(4294967295<<(32-addr.mask))&4294967295;
    need(!overlaps(ip(addr.address),other,ip('192.168.73.1'),4294967040),'subnet');
   }
  }
  need(!existing&&radio && !radio.mld && radio.be7000_mlo!='1' && radio.mlo!='1','custom');
  need(length(trim(str(d.name,1,32)))>0);str(d.key,8,63);
  let wan=false;
  c.foreach('firewall','zone',function(z){
   if(z.name=='wan')wan=true;
   need(z.name!=key && index(''+z.network,key)<0 && index(''+z.device,device)<0,'custom');
  });
  need(wan,'custom');
  c.foreach('network','device',function(r){need(r.name!=device,'custom');});
  c.foreach('network','interface',function(n){
   if(n.ipaddr)need(!overlaps(ip(n.ipaddr),prefix(n.netmask ?? '255.255.255.0'),ip('192.168.73.1'),4294967040),'subnet');
  });
  c.foreach('wireless','wifi-iface',function(a){need(a.ssid!=d.name && index(''+a.network,key)<0,'custom');});
 }
 for(let rule in rules){
  let file=rule[0],kind=rule[1],id=rule[2],options=rule[3],row=c.get_all(file,id);
  if(d.remove){
   need(row && row['.type']==kind,'custom');
   for(let k,v in options)need(sprintf('%J',row[k])==sprintf('%J',v),'custom');
   need(c.delete(file,id));
  }else{
   need(!row,'custom');need(c.set(file,id,kind));
   for(let k,v in options)need(c.set(file,id,k,v));
  }
 }
 if(d.remove)need(c.delete('wireless',key));
 else{
  need(c.set('wireless',key,'wifi-iface'));
  for(let k,v in {device:radio.device,mode:'ap',network:key,isolate:'1',beam_guest:'1',disabled:'0',ssid:d.name,key:d.key,encryption:'psk2'})
   need(c.set('wireless',key,k,v));
 }
}
function clearStage(){system('rm -rf /tmp/beam-home-stage');}
function dirty(){
 if(fs.stat('/tmp/be7000-5g-split.running')||fs.stat('/tmp/beam-quick.lock')||fs.stat('/var/run/uci-apply')||fs.stat('/tmp/.uci-apply'))return true;
 for(let pattern in ['/var/run/rpcd/uci-*/','/tmp/.uci/','/var/run/uci-*/']){
  for(let file in fs.glob(pattern+'*'))if((fs.stat(file)?.size ?? 0)>0)return true;
 }
 return false;
}
function plan(d){
 need(!pending()&&!preparing,'busy');
 need(d.revision==revision(),'stale');
 need(!dirty(),'dirty');
 clearStage();
 need(system('mkdir -p /tmp/beam-home-stage/new /tmp/beam-home-stage/delta /tmp/beam-home-stage/changed')==0,'space');
 for(let n in names){
  if(!fs.stat('/etc/config/'+n))continue;
  need(fs.lstat('/etc/config/'+n)?.type=='file' && system('cp /etc/config/'+n+' /tmp/beam-home-stage/new/')==0,'custom');
 }
 let c=cursor(stage+'/new',stage+'/delta');
 if(d.route){
  need(!d.guest&&!d.client&&!d.resolver&&!d.wan&&!d.wifi&&!d.region);
  changeRoute(c,d.route);
 }else if(d.client||d.resolver){
  need(!d.guest&&!d.wan&&!d.wifi&&!d.region&&!(d.client&&d.resolver));
  if(d.client)changeClients(c,d.client);
  else setResolvers(c,d.resolver);
 }else if(d.guest){
  need(!d.wan&&!d.wifi&&!d.region && type(d.guest)=='object');
  setGuest(c,d.guest);
 }
 else{
  if(d.wan)setWan(c,d.wan);
  if(d.wifi)setWifi(c,d.wifi);
  if(d.region){
   let locales={RU:['Europe/Moscow','MSK-3'],KZ:['Asia/Almaty','<+05>-5'],CN:['Asia/Shanghai','CST-8'],DE:['Europe/Berlin','CET-1CEST,M3.5.0,M10.5.0/3'],US:['America/New_York','EST5EDT,M3.2.0,M11.1.0']};
   let tz=locales[d.region];need(index(['RU','KZ','CN','DE','US'],d.region)>=0 && wifi().simple,'custom');
   c.foreach('system','system',function(r){need(c.set('system',r['.name'],'zonename',tz[0]));need(c.set('system',r['.name'],'timezone',tz[1]));});
   c.foreach('wireless','wifi-device',function(r){need(c.set('wireless',r['.name'],'country',d.region));});
  }
 }
 let changed=[];
 for(let file in names){
  if(length(c.changes(file)?.[file] ?? [])){
   need(c.commit(file),'space');push(changed,file);
   need(fs.writefile(stage+'/changed/'+file,'1')==1,'space');
  }
 }
 need(!dirty()&&d.revision==revision(),'stale');
 if(op=='apply' && length(changed)){
  need(!locked,'password');
  need(system(guard+'activate')==0,'apply');
 }
 return {ok:true,changed,pending:pending()};
}
function run(){
 if(op=='startPage')return {
  home:fs.readfile('/etc/beam-home.done')=='home',
  vantage:!!fs.stat('/www/luci-static/resources/view/vantage/overview.js') &&
          !!fs.stat('/usr/share/luci/menu.d/zz-luci-app-vantage.json')
 };
 if(op=='status')return snapshot();
 if(op=='deviceNames')return {names:deviceNames()};
 if(op=='diagnose'){
  let wan=online(live.get('network','lan','beam_home_ap')=='1'?'lan':'wan');
  return {up:!!wan.up,ip:wan['ipv4-address']?.[0]?.address,dns:system('timeout 4 nslookup example.org >/dev/null 2>&1')==0};
 }
 let session=request.ubus_rpc_session;
 need(type(session)=='string' && match(session,/^[0-9a-f]{32}$/) && bus.call('session','get',{ubus_rpc_session:session})?.values?.username=='root','denied');
 let d=json(request.data ?? '{}');
 need(type(d)=='object');
 if(op=='renameDevice')return renameDevice(d);
 if(op=='updateStatus'){
  let job=split(read('/tmp/beam-home-updates/status'),' ');
  return {id:job[0],state:job[1]};
 }
 if(op=='installManager'||op=='checkFixes'){
  need(!first&&!locked&&!preparing&&!pending(),'busy');
  if(op=='installManager')need(supportsInstaller(),'denied');
  let id=command('/usr/libexec/beam-home-updates '+(op=='installManager'?'install':'check')+' 9>&-');
  need(match(id,/^[0-9a-f-]{36}$/),'busy');
  return {id};
 }
 if(op=='homeTLS'){
  need(d.enable===true||d.enable===false,'invalid');
  need(!fs.stat('/etc/beam-home-tls/server')&&!preparing&&!pending(),'busy');
  if(d.enable){
   need(!locked,'password');
   need(!fs.stat('/etc/beam-home-tls/enabled'),'busy');
   need(system('/usr/libexec/beam-home-enroll enable >/dev/null 2>&1')==0,'retry');
  }else need(system('/usr/libexec/beam-home-enroll disable >/dev/null 2>&1')==0,'retry');
  return {ok:true};
 }
 if(op=='guestKey'){
  let guest=live.get_all('wireless','bwguest');
  need(!locked&&guest?.beam_guest=='1'&&guest.network=='bwguest'&&guest.mode=='ap','custom');
  need(firewallReady(),'firewall');
  return {ssid:guest.ssid,key:guest.key,encryption:guest.encryption};
 }
 if(op=='apply'||op=='preview')return plan(d);
 if(op=='finish'){
  need(!pending()&&!locked&&!preparing,'busy');
  if(first){
   need(!snapshot().factory,'password');
   need(fs.writefile('/etc/beam-home.done','home')==4,'space');
  }
  fs.unlink('/etc/beam-home.first');
  return {ok:true};
 }
 if(op=='cancel'||op=='confirm'){
  let p=pending();need(p&&p.id==d.id,'expired');
  if(op=='confirm')need(!p.wait && fs.stat('/etc/beam-home.revert/ready.'+p.id),'busy');
  need(system(guard+op)==0,'expired');
  return {ok:true};
 }
 return {error:'invalid'};
}
if(op=='sample'){collect();exit(0);}
try {
 request=json(fs.stdin.read('line') ?? '{}');
 print(sprintf('%J\n',run()));
}catch(e){
 let msg=''+e;
 let known=match(msg,/\b(invalid|occupied|firewall|custom|space|apply|denied|stale|busy|dirty|password|expired|retry|complex|subnet)\b/);
 print(sprintf('%J\n',{error:known?known[1]:'invalid'}));
}
if(op=='preview'||op=='apply')clearStage();
