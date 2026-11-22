import * as THREE from '../../vendor/three.module.js';
import { region, box, link, chamfered, drawTexture } from './mesh-parts.js';

export function buildPinnacleCabinTrim(cabin, m) {
  const trim = region(cabin, 'pinnacle-V12-hand-finished-trim');
  const plate = (name,w,h,d,x,y,z,mat) =>
    chamfered(trim,name,w,h,d,Math.min(.012,h*.19),[x,y,z],mat);
  function actuator(role,position,size) {
    const pivot = region(trim,role);
    pivot.position.fromArray(position);
    pivot.userData.native_cockpit_role=role;
    if(size) pivot.userData.interaction_size=size;
    return pivot;
  }
  function ball(parent,name,position,radius,mat) {
    const part=new THREE.Mesh(new THREE.SphereGeometry(radius,20,12),mat);
    part.name=name;part.position.fromArray(position);parent.add(part);
    return part;
  }
  function badge(text,x,y,z,w,h) {
    const {texture}=drawTexture(256,64,(ctx,width,height)=>{
      ctx.fillStyle='#e8e8e7';ctx.font='italic bold 47px Arial';ctx.textAlign='center';
      ctx.fillText(text,width*.5,height*.80,width*.95);
    });
    const face=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({map:texture,transparent:true,depthWrite:false}));
    face.name='embroidered-'+text;face.position.set(x,y,z);face.rotation.y=Math.PI;trim.add(face);
  }
  function duct(x,y,z,w,h) {
    const b=h*.32;
    const outline=[[-w/2+b,-h/2],[w/2-b,-h/2],[w/2,0],[w/2-b,h/2],[-w/2+b,h/2],[-w/2,0]];
    plate('vent-recess',w,h,.018,x,y,z,m.void);
    outline.forEach(([a,b],i)=>{
      const [c,d]=outline[(i+1)%outline.length];
      link(trim,'satin-vent-bezel',[x+a,y+b,z-.011],[x+c,y+d,z-.011],.003,m.titanium);
    });
    for(const dy of [-.012,0,.012])box(trim,'vent-vane',[w*.76,.003,.010],[x,y+dy,z-.012],m.graphite);
    plate('vane-adjuster',.023,.006,.008,x,y,z-.018,m.titanium);
  }
  duct(-.067,.667,.292,.174,.058);
  duct(-.449,.642,.338,.118,.053);
  duct(.455,.675,.326,.093,.050);
  plate('passenger-telemetry-surround',.235,.070,.018,-.299,.659,.333,m.tub);
  plate('passenger-knee-pad',.337,.129,.075,-.319,.545,.405,m.fabric);
  for (const side of [-1,1]){
    const rim=[[.49,.529,.39],[.49,.532,-.58],[.49,.495,-.66],[.49,.342,-.53],[.49,.322,.24],[.49,.361,.38]];
    for(let i=0;i<rim.length;i++){
      const world=p=>[p[0]*side,p[1],p[2]];
      link(trim,'carbon-door-card-rim',world(rim[i]),world(rim[(i+1)%rim.length]),.014,m.tub,.017);
      ball(trim,'door-card-fastener',world(rim[i]),.0045,m.titanium);
    }
  }
  plate('recessed-switch-panel',.223,.110,.045,-.008,.577,.294,m.tub);
  for(let i=0;i<7;i++) {
    const x=(i-3)*.028-.008;
    const role=['lights_switch','wipers_switch','hazard_switch','lamp_switch',null,null,null][i];
    const sw=role? actuator(role,[x,.607,.265],[.022,.033,.025]):region(trim,'auxiliary-toggle');
    sw.position.set(x,.607,.265);
    const ring=ball(sw,'toggle-collar',[0,0,0],.009,m.titanium);
    ring.scale.z=.54;
    link(sw,'toggle-lever',[0,0,-.003],[0,-.013,-.015],.005,m.titanium);
    if(i===2)chamfered(sw,'ignition-guard',.014,.029,.016,.003,[.006,.003,-.008],m.red);
  }
  for(const [i,role] of ['fan_dial','temperature_dial','distribution_dial'].entries()) {
    const d=actuator(role,[(i-1)*.063-.008,.556,.263],[.043,.043,.025]);
    for(const [radius,depth,z,mat] of [[.021,.012,0,m.titanium],[.018,.015,-.008,m.tub]]) {
      const knob=new THREE.Mesh(new THREE.CylinderGeometry(radius,radius,depth,24),mat);
      knob.name='knurled-climate-knob';knob.rotation.x=Math.PI/2;knob.position.z=z;d.add(knob);
    }
    box(d,'dial-witness-mark',[.002,.006,.003],[0,.013,-.016],m.accent);
  }
  // The H-pattern slots are cut through a single brushed plate.
  const gate=new THREE.Shape();
  gate.moveTo(-.056,-.080);gate.lineTo(.056,-.080);gate.lineTo(.056,.080);gate.lineTo(-.056,.080);gate.closePath();
  const slot=new THREE.Path();
  const h=[[-.042,-.057],[-.029,-.057],[-.029,-.008],[-.006,-.008],[-.006,-.057],[.006,-.057],[.006,-.008],[.028,-.008],[.028,-.056],[.041,-.056],[.041,.057],[.028,.057],[.028,.009],[.006,.009],[.006,.057],[-.006,.057],[-.006,.009],[-.029,.009],[-.029,.057],[-.042,.057]];
  h.slice().reverse().forEach(([x,y],i)=>i?slot.lineTo(x,y):slot.moveTo(x,y));slot.closePath();gate.holes.push(slot);
  const surround=new THREE.Mesh(new THREE.ExtrudeGeometry(gate,{depth:.003,bevelEnabled:false}),m.titanium);
  surround.name='machined-open-H-gate';surround.rotation.x=-Math.PI/2;surround.position.set(0,.472,.087);trim.add(surround);
  plate('gearbox-opening',.116,.030,.166,0,.453,.087,m.void);
  const selector=actuator('shifter',[0,.447,.087]);
  link(selector,'selector-shaft',[0,0,0],[0,.118,0],.012,m.titanium);
  ball(selector,'polished-selector-ball',[0,.125,0],.026,m.titanium);
  for(const x of [-.049,.049])for(const z of [.017,.157])ball(trim,'gate-screw',[x,.476,z],.003,m.graphite);
  for(const [role,x,w,h] of [['pedal_clutch',.350,.043,.053],['pedal_brake',.274,.057,.052],['pedal_throttle',.198,.034,.087],['rest',.423,.053,.108]]) {
    const arm=role==='rest'?region(trim,'dead-pedal'):actuator(role,[x,.390,.566]);arm.position.set(x,.390,.566);
    link(arm,'hanging-pedal-arm',[0,0,0],[0,-.099,-.069],.012,m.graphite);
    chamfered(arm,'machined-pedal-pad',w,h,.012,.006,[0,-.118,-.074],m.titanium);
    for(const dx of [-1,1])for(let row=-1;row<=1;row++)
      ball(arm,'pedal-grip',[dx*w*.22,-.118+row*h*.25,-.081],.003,m.void);
  }
  // Upholstery sections, stitched on both shoulders; smooth normals across rings.
  function upholstery(name,rows,mat) {
    const vertices=[],indices=[],steps=28;
    rows.forEach(([x,y,z,rx,ry],i)=>{
      for(let k=0;k<steps;k++){
        const a=k*Math.PI*2/steps;
        const shape=n=>Math.sign(n)*Math.pow(Math.abs(n),.68);
        vertices.push(x+rx*shape(Math.cos(a)),y+ry*shape(Math.sin(a)),z);
        if(i){
          const b=i*steps+k,c=i*steps+(k+1)%steps;
          indices.push(b-steps,c-steps,c,b-steps,c,b);
        }
      }
    });
    for(let k=1;k<steps-1;k++)indices.push(0,k+1,k,vertices.length/3-steps,vertices.length/3-steps+k,vertices.length/3-steps+k+1);
    const geo=new THREE.BufferGeometry();geo.setAttribute('position',new THREE.Float32BufferAttribute(vertices,3));geo.setIndex(indices);geo.computeVertexNormals();
    const part=new THREE.Mesh(geo,mat);part.name=name;trim.add(part);
  }
  upholstery('suede-instrument-eyebrow',[
    [.282,.795,.205,.154,.016],[.282,.805,.238,.166,.022],[.282,.796,.307,.169,.028],
    [.282,.766,.382,.162,.025],[.282,.755,.435,.143,.021]],m.fabric);
  for(const side of [-1,1]) {
    const x=side*.281;
    upholstery('seat-centre-cushion',[[x,.303,-.116,.128,.025],[x,.318,-.152,.141,.028],[x,.307,-.36,.133,.024],[x,.310,-.51,.124,.021]],m.fabric);
    for(const edge of [-1,1]){
      upholstery('sculpted-thigh-bolster',[[x+edge*.148,.314,-.113,.024,.026],[x+edge*.163,.329,-.17,.038,.048],[x+edge*.163,.343,-.408,.044,.056],[x+edge*.14,.356,-.55,.038,.047]],m.fabric);
      link(trim,'seat-bolster-welt',[x+edge*.145,.357,-.148],[x+edge*.153,.398,-.411],.0025,m.accent);
    }
  }
  for(const side of [-1,1]) {
    const x=side*.281;
    link(trim,'suede-seat-stripe',[x,.343,-.142],[x,.335,-.505],.033,m.accent,.004);
    link(trim,'backrest-stripe',[x,.326,-.529],[x,.675,-.637],.032,m.accent,.004);
    badge('APEX',x,.746,-.638,.098,.023);
    const latch=side*.496;
    link(trim,'fabric-door-loop',[latch,.559,.084],[latch-side*.018,.498,.096],.014,m.accent,.006);
    link(trim,'fabric-door-loop',[latch-side*.018,.498,.096],[latch,.546,.125],.014,m.accent,.006);
    plate('carpet-mat',.36,.008,.41,x,.207,.259,m.fabric);
    for(const e of [-1,1])link(trim,'footwell-binding',[x+e*.174,.212,.060],[x+e*.174,.212,.455],.003,m.accent);
  }
  badge('APEX',-.322,.637,.325,.092,.024);
  return trim;
}
