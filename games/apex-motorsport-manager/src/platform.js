import {cloudSnapshot} from './cloud-save.js';
export {cloudSnapshot};
let sdk=null,player=null,playing=false;
export async function initSDK(onPause,onResume){

 try {
  await new Promise((resolve,reject)=>{const s=document.createElement('script');s.src='/sdk.js';s.onload=resolve;s.onerror=reject;document.head.append(s);});
  sdk=await window.YaGames.init();
  sdk.on?.('game_api_pause',onPause);sdk.on?.('game_api_resume',onResume);
  sdk.features?.LoadingAPI?.ready();
 }catch(e){console.warn('SDK unavailable',e);}
}
export function gameplay(active){if(!sdk||playing===active)return;playing=active;active?sdk.features?.GameplayAPI?.start():sdk.features?.GameplayAPI?.stop();}
async function authorizedPlayer(){
 if(!sdk)throw Error('Облачное сохранение доступно после запуска в Яндекс Играх.');
 player??=await sdk.getPlayer();
 if(!player.isAuthorized()){
   await sdk.auth.openAuthDialog();
   player=await sdk.getPlayer();
   if(!player.isAuthorized())throw Error('Вход в аккаунт отменён.');
 }
 return player;
}

export async function connectCloud(data){
 const snapshot=cloudSnapshot(data);
 const account=await authorizedPlayer();
 await account.setData({manager:snapshot},true);
}

export async function loadCloud(){
 const account=await authorizedPlayer();
 const data=await account.getData(['manager']);
 return data.manager;
}

let showingAd=false;
export function showIntermission(){
  if(!sdk?.adv?.showFullscreenAdv||showingAd||document.hidden)return;
  showingAd=true;
  gameplay(false);
  const release=()=>{showingAd=false;};
  try{sdk.adv.showFullscreenAdv({callbacks:{onClose:release,onError:release}});}
  catch{release();}
}
