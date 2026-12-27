// Each connection is passed through unchanged to one QEMU listener. No replay.
const net=require('node:net');
const host='127.0.0.1';
const free=Array.from({length:48},(_,i)=>19600+i);
if (process.argv[2] === '--netdev') {
 console.log(['user','id=n0','restrict=on',...free.map(port=>'hostfwd=tcp:'+host+':'+port+'-:80')].join(','));
 process.exit(0);
}
let peak=0,accepted=0,connected=0,failed=0;
const server=net.createServer({allowHalfOpen:true,pauseOnConnect:true},front=>{
 accepted++;
 const port=free.shift();
 if(!port){failed++;console.error('pool exhausted');front.destroy();return;}
 peak=Math.max(peak,48-free.length);
 const back=net.createConnection({host,port,allowHalfOpen:true});
 const started=Date.now();
 const stamp=(event)=>console.info(JSON.stringify({event,t:Date.now(),port,elapsed:Date.now()-started,fromBrowser:front.bytesRead,toBrowser:front.bytesWritten,fromGuest:back.bytesRead,toGuest:back.bytesWritten,queueBrowser:front.writableLength,queueGuest:back.writableLength}));
 front.on('end',()=>stamp('chrome-fin'));back.on('end',()=>stamp('qemu-fin'));
 front.on('close',()=>stamp('chrome-close'));
 const abort=(who,e)=>{failed++;stamp(who+"-"+e.code);console.error(who,port,e.code);front.destroy();back.destroy();};
 back.on('connect',()=>{connected++;front.pipe(back);back.pipe(front);});
 front.on('error',e=>abort('client',e));back.on('error',e=>abort('QEMU',e));
 front.on('close',()=>back.destroy());
 back.on('close',()=>{free.push(port);front.end();});
});
server.listen({host,port:19394,backlog:128},()=>console.log('READY'));
process.once('SIGTERM',()=>{
 console.log(JSON.stringify({accepted,connected,failed,peak}));
 process.exit(accepted===connected&&failed===0?0:1);
});
