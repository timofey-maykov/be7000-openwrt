'use strict';
'require view';
'require rpc';
const issue=rpc.declare({object:'beam-recovery',method:'issue',reject:true});
return view.extend({
 handleSave:null,handleSaveApply:null,handleReset:null,
 render:function(){
  const lang=document.documentElement.lang || navigator.language;
  const t=(ru,en,zh)=>lang.startsWith('ru')?ru:lang.startsWith('zh')?zh:en;
  const box=E('div',{'class':'cbi-section'},[
   E('h2',{},'Beam Recovery'),
   E('p',{},t('Восстановление работает, если вы заранее разрешили его для этого устройства в разделе Роутеры на beamwrt.cc.','Enable recovery in advance for this router on beamwrt.cc under Routers.','请先在 beamwrt.cc 的路由器页面为此设备启用恢复。')),
   E('p',{},t('На beamwrt.cc нажмите Войти → Восстановить через роутер. Код открывает доступ к профилю. Никому его не сообщайте.','On beamwrt.cc choose Sign in → Recover via router. This code grants account access. Never share it.','在 beamwrt.cc 上选择登录 → 通过路由器恢复。验证码可访问账户，请勿分享。'))
  ]);
  const out=E('p',{role:'status',style:'overflow-wrap:anywhere'});
  let timer;
  const button=E('button',{type:'button','class':'cbi-button cbi-button-action'},t('Получить одноразовый код','Get one-time code','获取一次性验证码'));
  button.disabled=!L.hasViewPermission();
  button.onclick=async()=>{
   if(!confirm(t('Вы сами восстанавливаете доступ на beamwrt.cc? Старый код перестанет работать.','Are you recovering your own account on beamwrt.cc? The previous code will expire.','确认在 beamwrt.cc 恢复自己的账户？旧验证码将失效。')))return;
   button.disabled=true;clearTimeout(timer);out.textContent='';
   try{
    const result=await issue();
    if(!/^[a-f0-9]{32}$/.test(result.code))throw Error();
    out.append(E('strong',{style:'user-select:all;font-family:monospace'},result.code), E('p',{},t('Срок действия 3 минуты','Valid for 3 minutes','有效期 3 分钟')));
    timer=setTimeout(()=>out.textContent='',180000);
   }catch{out.textContent=t('Проверьте доступ к сайту, привязку и разрешение на восстановление.','Check connectivity, router linking and recovery permission.','请检查网络、设备绑定和恢复权限。')}
   finally{button.disabled=false}
  };
  box.append(button,out);return box;
 }
});
