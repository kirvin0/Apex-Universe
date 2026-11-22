import * as THREE from '../../vendor/three.module.js';
import { region, box, chamfered, link } from './mesh-parts.js';

function cushion(parent,name,sections,mat){
  const vertices=[],indices=[],ring=32;
  for(const [i,[x,y,z,w,d]] of sections.entries()){
    for(let k=0;k<ring;k++){
      const a=k*Math.PI*2/ring;
      const curve=n=>Math.sign(n)*Math.abs(n)**.52;
      vertices.push(x+w*curve(Math.cos(a)),y,z+d*curve(Math.sin(a)));
      if(i){
        const p=i*ring+k,q=i*ring+(k+1)%ring;
        indices.push(p-ring,p,q,p-ring,q,q-ring);
      }
    }
  }
  const end=vertices.length/3-ring;
  for(let k=1;k<ring-1;k++)indices.push(0,k,k+1,end,end+k+1,end+k);
  const geom=new THREE.BufferGeometry();
  geom.setAttribute('position',new THREE.Float32BufferAttribute(vertices,3));
  geom.setIndex(indices);geom.computeVertexNormals();
  const mesh=new THREE.Mesh(geom,mat);mesh.name=name;mesh.castShadow=true;parent.add(mesh);
}

function bolt(parent,x,y,z,size,m){
  const p=[[.19,.50],[-.40,-.05],[-.07,-.05],[-.20,-.50],[.40,.12],[.08,.12]];
  const shape=new THREE.Shape(p.map(([a,b])=>new THREE.Vector2(a*size,b*size)));
  const emblem=new THREE.Mesh(new THREE.ShapeGeometry(shape),m.emblem);
  emblem.name='Volt-lightning-inlay';emblem.position.set(x,y,z);parent.add(emblem);
  return emblem;
}

export function voltSeat(parent,x,y,z,rear,m){
  const w=rear?.180:.202;
  cushion(parent,'upholstered-seat-pan',[[x,y-.051,z,w*.9,.191],[x,y-.025,z,w,.217],[x,y+.049,z,w,.212],[x,y+.061,z,w*.81,.182]],m.fabric);
  const backZ=z-.174;
  cushion(parent,'sculpted-seat-back',[[x,y+.028,backZ,w,.057],[x,y+.200,backZ-.036,w*.91,.061],[x,y+.375,backZ-.067,w*.96,.065],[x,y+.447,backZ-.084,w*.83,.047]],m.fabric);
  cushion(parent,'embroidered-headrest',[[x,y+.407,backZ-.082,w*.51,.046],[x,y+.448,backZ-.085,w*.57,.058],[x,y+(rear?.530:.608),backZ-.101,w*.55,.052],[x,y+(rear?.550:.630),backZ-.104,w*.43,.042]],m.arch);
  if(!rear)bolt(parent,x,y+.541,backZ-.043,.043,m);
  link(parent,'central-seat-band',[x,y+.063,z+.168],[x,y+.064,z-.147],.031,m.mint,.003);
  link(parent,'backrest-band',[x,y+.076,backZ+.054],[x,y+.391,backZ-.010],.029,m.mint,.004);
  for(const sign of [-1,1]){
    const ex=x+sign*w*.82;
    cushion(parent,'side-bolster',[[ex,y+.031,z,.034,.167],[ex,y+.069,z,.036,.179],[ex,y+.087,z-.026,.025,.139]],m.fabric);
    link(parent,'turquoise-seat-piping',[ex,y+.095,backZ+.042],[ex-sign*.018,y+.387,backZ-.018],.003,m.mint);
    if(!rear)link(parent,'headrest-trim',[x+sign*w*.50,y+.443,backZ-.037],[x+sign*w*.46,y+.592,backZ-.049],.003,m.mint);
  }
  const buckle=chamfered(parent,'belt-receiver',.025,.052,.031,.004,[x-Math.sign(x)*w,y+.071,z-.106],m.black);
  box(parent,'belt-release',[.017,.006,.019],[buckle.position.x,y+.099,z-.106],m.red);
}

export function voltConsole(parent,m){
  const root=region(parent,'volt-console-and-controls');
  const plate=(name,w,h,d,x,y,z,mat)=>chamfered(root,name,w,h,d,Math.min(.01,h*.18),[x,y,z],mat);
  function control(role,x,y,z,size){
    const node=region(root,role);node.position.set(x,y,z);node.userData.native_cockpit_role=role;
    if(size)node.userData.interaction_size=size;
    return node;
  }
  function rotary(node,r,axis){
    for(const [radius,d,offset,mat] of [[r,.009,0,m.alloy],[r*.87,.013,.006,m.black]]){
      const part=new THREE.Mesh(new THREE.CylinderGeometry(radius,radius,d,28),mat);
      part.name='machined-rotary';part.rotation.x=axis==='front'?Math.PI/2:0;
      if(axis==='front')part.position.z=-offset;else part.position.y=offset;
      node.add(part);
    }
  }
  function vent(x,y,z,w){
    const h=.052;
    plate('vent-airway',w,h,.019,x,y,z,m.black);
    const outline=[[-w/2+.015,-h/2],[w/2-.015,-h/2],[w/2,0],[w/2-.015,h/2],[-w/2+.015,h/2],[-w/2,0]];
    outline.forEach(([a,b],i)=>{
      const [c,d]=outline[(i+1)%6];link(root,'satin-vent-bezel',[x+a,y+b,z-.012],[x+c,y+d,z-.012],.0035,m.alloy);
    });
    for(const dy of [-.010,.010])box(root,'air-direction-vane',[w-.033,.0025,.012],[x,y+dy,z-.012],m.graphite);
    box(root,'adjuster-tab',[.022,.006,.008],[x,y,z-.020],m.alloy);
  }
  vent(-.059,1.030,.276,.263);vent(-.606,1.021,.343,.107);vent(.612,1.021,.343,.107);
  const hazard=control('hazard_switch',-.059,1.032,.252,[.028,.033,.020]);
  chamfered(hazard,'hazard-key',.025,.032,.016,.003,[0,0,0],m.black);
  for(const [a,b] of [[[-.006,-.004],[.006,-.004]],[[.006,-.004],[0,.006]],[[0,.006],[-.006,-.004]]])
    link(hazard,'hazard-symbol',[...a,-.009],[...b,-.009],.0016,m.red);
  plate('climate-switchbank',.259,.100,.047,-.052,.918,.314,m.arch);
  for(let i=0;i<5;i++){
    const sw=control(['lights_switch','lamp_switch','wipers_switch','fan_dial','distribution_dial'][i],-.149+i*.049,.958,.282,[.043,.020,.015]);
    chamfered(sw,'alloy-piano-key',.042,.018,.020,.004,[0,0,0],m.graphite);
    box(sw,'button-legend',[.009,.002,.002],[0,0,-.011],m.emblem);
  }
  for(const x of [-.145,.042]){
    const knob=x>0?control('temperature_dial',x,.908,.280,[.038,.038,.023]):region(root,'passenger-temperature-knob');
    knob.position.set(x,.908,.280);rotary(knob,.021,'front');
    box(knob,'temperature-index',[.003,.005,.002],[0,.014,-.014],m.mint);
  }
  plate('gear-select-surround',.149,.024,.186,0,.734,.097,m.alloy);
  plate('selector-recess',.132,.012,.169,0,.751,.097,m.black);
  const selector=control('shifter',.018,.757,.108);selector.userData.selector_type='dct';
  cushion(selector,'electronic-drive-selector',[[0,0,0,.022,.027],[0,.043,.002,.025,.032],[0,.084,-.014,.027,.032],[0,.095,-.016,.022,.026]],m.arch);
  const logo=bolt(selector,0,.064,-.042,.031,m);logo.rotation.y=Math.PI;
  for(const z of [.050,.135]){
    const knob=region(root,'console-encoder');knob.position.set(-.043,.766,z);rotary(knob,.019,'top');
  }
  for(const [role,x,w,h] of [['pedal_throttle',.246,.039,.090],['pedal_brake',.355,.084,.050],['footrest',.468,.063,.115]]){
    const pivot=role==='footrest'?region(root,'left-foot-rest'):control(role,x,.550,.637);
    pivot.position.set(x,.550,.637);
    link(pivot,'pedal-arm',[0,0,0],[0,-.115,-.075],.013,m.black);
    chamfered(pivot,'aluminium-pad',w,h,.013,.006,[0,-.139,-.085],m.alloy);
    for(const dx of [-.23,0,.23])for(let i=-1;i<=1;i++)box(pivot,'pedal-grip',[.006,.004,.002],[dx*w,-.139+i*h*.26,-.093],m.black);
  }
  for(const side of [-1,1]){
    plate('door-switch-plinth',.042,.012,.133,side*.614,.658,.160,m.black);
    for(const z of [.123,.152,.181,.210])plate('window-key',.027,.007,.019,side*.615,.666,z,m.graphite);
  }
  // The wagon has a continuous three-place rear bench with a centre shoulder belt.
  cushion(root,'rear-centre-cushion',[[0,.415,-1.347,.182,.185],[0,.50,-1.347,.184,.201]],m.fabric);
  cushion(root,'rear-centre-backrest',[[0,.464,-1.53,.181,.057],[0,.888,-1.598,.173,.052]],m.fabric);
  cushion(root,'rear-centre-headrest',[[0,.869,-1.603,.092,.050],[0,.986,-1.615,.087,.042]],m.arch);
  link(root,'centre-shoulder-belt',[-.131,.889,-1.54],[.087,.521,-1.476],.027,m.black,.005);
  return root;
}
