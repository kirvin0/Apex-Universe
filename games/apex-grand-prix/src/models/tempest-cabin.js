import * as THREE from '../../vendor/three.module.js';
import { region, chamfered, link, box, drawTexture } from './mesh-parts.js';

// Dimensions in metres, +Z toward the nose. The actuators keep a local hinge
// so the exported player model uses the same travel as the native cockpit rig.
export function fitTempestCabin(cabin, mats, layout) {
  const assembly = region(cabin, 'tempest-instrument-carrier');
  const moving = [];
  const trim = mats.silver, black = mats.deep;
  function plate(name, w, h, d, pos, mat) {
    return chamfered(assembly, name, w, h, d, Math.min(.012,h*.20), pos, mat);
  }
  function mark(name, text, x, y, z, width, height, color='#e2e4e6') {
    const {texture}=drawTexture(512,96,(ctx,w,h)=>{
      ctx.clearRect(0,0,w,h);
      ctx.fillStyle=color;ctx.textAlign='center';ctx.textBaseline='middle';
      ctx.font='italic bold 62px Arial';ctx.fillText(text,w/2,h/2,w-8);
    });
    const face=new THREE.Mesh(new THREE.PlaneGeometry(width,height),
      new THREE.MeshBasicMaterial({map:texture,transparent:true,depthWrite:false}));
    face.name=name;face.position.set(x,y,z);face.rotation.y=Math.PI;assembly.add(face);return face;
  }
  function vent(x,y,z,w,h) {
    const bevel=h*.32;
    const points=[[-w/2+bevel,-h/2],[w/2-bevel,-h/2],[w/2,0],[w/2-bevel,h/2],[-w/2+bevel,h/2],[-w/2,0]];
    plate('vent-airway',w,h,.016,[x,y,z],black);
    points.forEach(([a,b],i)=>{
      const [c,d]=points[(i+1)%points.length];
      link(assembly,'brushed-vent-lip',[x+a,y+b,z-.012],[x+c,y+d,z-.012],.0035,trim,.004);
    });
    for(const dy of [-.18,.18])box(assembly,'directional-vane',[w*.8,.0028,.012],[x,y+h*dy,z-.012],mats.graphite);
    plate('vent-slider',.023,.008,.008,[x,y,z-.021],trim);
  }
  plate('padded-instrument-cowl',.383,.095,.19,[.344,.794,.467],mats.fabric);
  plate('centre-radio-support',.276,.084,.078,[-.088,.728,.481],mats.carbon);
  plate('passenger-knee-panel',.408,.133,.096,[-.408,.605,.553],mats.fabric);
  plate('recessed-glovebox-latch',.071,.015,.012,[-.404,.636,.502],black);
  for(const side of [-1,1]){
    const x=side*.35;
    plate('carpet-bound-footwell',.388,.013,.469,[x,.262,.44],mats.fabric);
    for(const edge of [-1,1])
      link(assembly,'carpet-edging',[x+edge*.189,.271,.225],[x+edge*.189,.271,.649],.003,mats.welt,.003);
    plate('ceiling-map-light',.031,.008,.021,[side*.045,1.108,.099],mats.stripe);
  }
  plate('overhead-switch-housing',.151,.024,.077,[0,1.124,.105],black);
  for(const x of [-.079,.079])vent(x,.688,.415,.153,.055);
  for(const side of [-1,1]){
    vent(side*.62,.682,.515,.095,.049);
    plate('door-switch-plinth',.043,.012,.122,[side*.632,.549,.06],black);
    for(const z of [.032,.084])plate('window-rocker',.025,.008,.031,[side*.632,.558,z],mats.graphite);
    link(assembly,'door-welt',[side*.669,.598,.55],[side*.675,.592,-.72],.0025,mats.welt,.003);
    for(const dx of [-.152,.152])link(assembly,'seat-piping',[side*.347+dx,.381,-.16],[side*.347+dx,.397,-.49],.003,mats.welt,.003);
  }
  plate('climate-stack',.212,.093,.040,[0,.611,.423],mats.carbon);
  for(let i=0;i<5;i++){
    const x=(i-2)*.037;
    const key=plate('auxiliary-key',.033,.021,.013,[x,.64,.398],mats.graphite);
    const legend=mark('key-legend',['≋','▥','△','−','+'][i],x,.64,.390,.025,.014,i===2?'#fc453a':'#dddddd');
    const role=['lights_switch','lamp_switch','hazard_switch'][i];
    if(role){
      const hinge=region(assembly,role);
      hinge.position.copy(key.position);hinge.userData.native_cockpit_role=role;hinge.userData.interaction_size=[.033,.021,.016];
      hinge.attach(key);hinge.attach(legend);
    }
  }
  for(const [i,x] of [-.068,0,.068].entries()){
    const control=region(assembly,'climate-rotary');
    control.position.set(x,.598,.392);control.userData.native_cockpit_role=['fan_dial','temperature_dial','distribution_dial'][i];
    control.userData.interaction_size=[.044,.044,.025];
    for(const [name,r,z,mat] of [['dial-ring',.022,.400,trim],['knurled-dial',.019,.392,black]]){
      const dial=new THREE.Mesh(new THREE.CylinderGeometry(r,r,.011,24),mat);
      dial.name=name;dial.position.set(x,.598,z);dial.rotation.x=Math.PI/2;assembly.add(dial);control.attach(dial);
    }
    control.attach(mark('dial-legend',['+','A/C','↗'][i],x,.598,.385,.029,.014));
    control.attach(plate('dial-index',.002,.005,.004,[x,.613,.383],mats.welt));
  }
  plate('passenger-inlay',.315,.040,.007,[-.387,.693,.479],mats.graphite);
  mark('passenger-script','▰  TEMPEST X',-.387,.694,.474,.222,.026);
  const pivot=(role,pos,parent=assembly)=>{
    const group=region(parent,role);
    group.position.fromArray(pos);group.userData.native_cockpit_role=role;
    moving.push(group);return group;
  };
  const selector=pivot('shifter',[0,.552,.197]);
  selector.userData.selector_type='dct';
  chamfered(selector,'leather-gaiter',.075,.046,.085,.013,[0,.018,0],black);
  link(selector,'shift-stem',[0,.028,0],[0,.086,.007],.018,trim);
  chamfered(selector,'selector-grip',.049,.062,.045,.009,[0,.090,.008],mats.carbon);
  box(selector,'selector-yellow-inset',[.004,.043,.008],[.020,.090,-.014],mats.welt);
  for(const [role,x,w,h] of [['pedal_throttle',.240,.033,.082],['pedal_brake',.344,.072,.049],['footrest',.464,.066,.109]]){
    const group=role==='footrest'?region(assembly,role):pivot(role,[x,.437,.812]);
    if(role==='footrest')group.position.set(x,.437,.812);
    link(group,'pedal-arm',[0,0,0],[0,-.099,-.078],.012,mats.graphite);
    chamfered(group,'alloy-footplate',w,h,.013,.005,[0,-.112,-.082],trim);
    for(let j=-1;j<=1;j++)box(group,'pedal-rubber',[w*.72,.004,.004],[0,-.112+j*h*.24,-.090],black);
  }
  const [wx,wy,wz]=layout.wheel.position;
  for(const [side,role] of [[-1,'paddle_up'],[1,'paddle_down']]){
    const p=pivot(role,[wx+side*.097,wy,wz+.027]);
    chamfered(p,'alloy-shift-blade',.026,.092,.011,.009,[side*.009,.024,.002],trim);
  }
  return {assembly,moving};
}
