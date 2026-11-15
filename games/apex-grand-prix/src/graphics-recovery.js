/** Release waits as soon as their GPU context goes away; late work must not resume the scene. */
export function waitForGraphicsTask(task,signal){
  if(!signal)return Promise.resolve(task);
  if(signal.aborted)return Promise.reject(signal.reason);
  return new Promise((resolve,reject)=>{
    const abort=()=>reject(signal.reason);
    signal.addEventListener('abort',abort,{once:true});
    Promise.resolve(task).then(resolve,reject).finally(()=>signal.removeEventListener('abort',abort));
  });
}

/** Context events are distinct from a game error: stop blind input and rebuild GPU resources. */
export function watchGraphicsContext(canvas,{lost,restore,ready,failure}={}){
  const state={lost:false,restoring:false,losses:0};let generation=0,disposed=false;
  let controller=new AbortController(),restoration=Promise.resolve();
  const onLost=event=>{
    event.preventDefault();generation++;controller.abort();state.lost=true;state.restoring=false;state.losses++;
    lost?.(state);
  };
  const onRestored=()=>{
    if(disposed||!state.lost)return;
    const token=generation;controller=new AbortController();const {signal}=controller;
    state.lost=false;state.restoring=true;
    restoration=restoration.then(async()=>{
      if(disposed||signal.aborted)return;
      try{
        await restore?.({signal});
        if(disposed||token!==generation||signal.aborted)return;
        state.restoring=false;ready?.();
      }catch(error){if(!disposed&&token===generation&&!signal.aborted){state.restoring=false;failure?.(error);}}
    });
  };
  canvas.addEventListener('webglcontextlost',onLost);
  canvas.addEventListener('webglcontextrestored',onRestored);
  return {state,get signal(){return controller.signal;},dispose(){disposed=true;generation++;controller.abort();canvas.removeEventListener('webglcontextlost',onLost);canvas.removeEventListener('webglcontextrestored',onRestored);}};
}
