import * as THREE from '../../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay } from '../carart.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { buildSideMirror } from './side-mirror.js';
import { buildSteeringWheel } from './steering-wheel.js';
import { buildInteriorMirror } from './interior-mirror.js';

// Aurora's own three-door hatch topology, in metres. Nose +Z, driver +X, tyre contact Y=0.
// No generic body loft, FORMS or sedan builder is used here.
export function buildAuroraS1(spec,mats,options={}) {
  const reduced=options.detail==='reduced',layout=getCockpitLayout(spec);
  const root=new THREE.Group();root.name='aurora-s1-independent-hatch';
  const shell=new THREE.Group();shell.name='aurora-hatch-body';root.add(shell);
  const cabin=new THREE.Group();cabin.name='aurora-complete-cabin';shell.add(cabin);
  const greenhouse=new THREE.Group();greenhouse.name='aurora-separate-glazing';shell.add(greenhouse);
  const material=(color,roughness=.6,metalness=0)=>new THREE.MeshStandardMaterial({color,roughness,metalness,flatShading:true,side:THREE.DoubleSide});
  const paint=material(spec.color,.64,.03),white=material(0xf4f5f7,.53),trim=material(0x20252d,.76),rubber=material(0x10151c,.9),satin=material(0x424b57,.71),silver=material(0xaeb5c0,.36,.48),fabric=material(0x303844,.94),blueTrim=material(0x72b6ed,.60);
  mats.paint=paint;
  // A small baked ambient term keeps dark cloth/trim legible inside the closed cabin without
  // adding a light or another render pass to every car.
  fabric.color.set(0x485361);fabric.emissive.set(0x1e2730);fabric.emissiveIntensity=.30;
  satin.emissive.set(0x101823);satin.emissiveIntensity=.20;
  trim.emissive.set(0x080d13);trim.emissiveIntensity=.25;
  const glass=new THREE.MeshStandardMaterial({color:0x273440,transparent:true,opacity:.69,roughness:.23,metalness:.05,side:THREE.DoubleSide,depthWrite:false,forceSinglePass:true});
  const exteriorGlass=new THREE.Group();exteriorGlass.name='aurora-exterior-window-panes';greenhouse.add(exteriorGlass);
  const innerGlass=new THREE.Group();innerGlass.name='aurora-inner-windscreen';greenhouse.add(innerGlass);
  greenhouse.userData.exteriorCanopy=exteriorGlass;greenhouse.userData.frontGlass=innerGlass;
  const fine=new THREE.Group();fine.name='aurora-interior-fine-detail';
  const lod=new THREE.LOD();lod.name='aurora-detail-lod';lod.addLevel(fine,0);lod.addLevel(new THREE.Group(),26);cabin.add(lod);
  const poly=(name,points,mat,parent=shell)=>{
    const g=new THREE.BufferGeometry();g.setAttribute('position',new THREE.Float32BufferAttribute(points.flat(),3));
    const indices=[];for(let i=1;i<points.length-1;i++)indices.push(0,i,i+1);g.setIndex(indices);g.computeVertexNormals();
    const m=new THREE.Mesh(g,mat);m.name=name;m.castShadow=!mat.transparent&&!/white|stripe|graphic|livery/.test(name);m.receiveShadow=true;parent.add(m);return m;
  };
  const box=(name,w,h,d,mat,x,y,z,parent=shell,bevel=0)=>{
    let g;
    if(bevel&&!reduced){const s=new THREE.Shape();s.moveTo(-w/2+bevel,-h/2+bevel);s.lineTo(w/2-bevel,-h/2+bevel);s.lineTo(w/2-bevel,h/2-bevel);s.lineTo(-w/2+bevel,h/2-bevel);s.closePath();g=new THREE.ExtrudeGeometry(s,{depth:Math.max(.005,d-2*bevel),bevelEnabled:true,bevelSize:bevel,bevelThickness:bevel,bevelSegments:1,steps:1});g.translate(0,0,-d/2+bevel);}
    else g=new THREE.BoxGeometry(w,h,d);
    const m=new THREE.Mesh(g,mat);m.name=name;m.position.set(x,y,z);m.castShadow=true;m.receiveShadow=true;parent.add(m);return m;
  };
  const beam=(name,a,b,w,mat,parent=shell)=>{const delta=new THREE.Vector3(...b).sub(new THREE.Vector3(...a));const m=box(name,w,delta.length(),w,mat,(a[0]+b[0])/2,(a[1]+b[1])/2,(a[2]+b[2])/2,parent);m.quaternion.setFromUnitVectors(new THREE.Vector3(0,1,0),delta.normalize());return m;};
  const front=2.03,rear=-2.085,axles=[-spec.phys.wb/2,spec.phys.wb/2],archR=.395;
  const sections=[[-2.085,.79,.79],[-1.88,.85,.88],[-1.35,.86,.89],[-.55,.86,.875],[.55,.85,.875],[1.25,.86,.85],[1.87,.81,.77],[2.03,.75,.68]];
  const section=z=>{for(let i=0;i<sections.length-1;i++){const a=sections[i],b=sections[i+1];if(z>=a[0]&&z<=b[0]){const t=(z-a[0])/(b[0]-a[0]);return {w:a[1]+(b[1]-a[1])*t,y:a[2]+(b[2]-a[2])*t};}}return {w:.80,y:.80};};
  const cutY=z=>{let y=.18;for(const axle of axles){const d=Math.abs(z-axle);if(d<=archR+.000001)y=Math.max(y,.33+Math.sqrt(Math.max(0,archR*archR-d*d)));}return y;};
  const sideX=(y,z)=>{const s=section(z),low=cutY(z),crease=s.y-.07;if(y<=crease)return s.w*(.968+.032*Math.min(1,Math.max(0,(y-low)/Math.max(.01,crease-low))));return s.w*(1-.028*Math.min(1,(y-crease)/.07));};
  const stations=new Set(sections.map(s=>s[0]));
  for(const axle of axles){stations.add(axle-archR-.006);stations.add(axle+archR+.006);for(let i=0;i<=(reduced?8:12);i++)stations.add(axle+archR*Math.cos(i*Math.PI/(reduced?8:12)));}
  const zs=[...stations].sort((a,b)=>a-b);
  const clipFace=(points,distance)=>{const result=[];for(let i=0;i<points.length;i++){const a=points[i],b=points[(i+1)%points.length],da=distance(a),db=distance(b);if(da>=0)result.push(a);if((da>=0)!==(db>=0)){const t=da/(da-db);result.push(a.map((v,j)=>v+(b[j]-v)*t));}}return result;};
  // Three formed side bands, with actual open arch boundaries and a bevelled shoulder.
  for(const side of [-1,1]){
    poly('dark-apex-livery-panel',[[side*.876,.46,-.24],[side*.876,.60,-.31],[side*.876,.64,-.73],[side*.876,.50,-.73]],trim);
    for(let j=0;j<zs.length-1;j++){
      const a=zs[j],b=zs[j+1],sa=section(a),sb=section(b),ya=[cutY(a),sa.y-.07,sa.y],yb=[cutY(b),sb.y-.07,sb.y];
      const stripe=z=>{const t=(front-z)/(front-rear);return [.31+t*.36,.49+t*.40];};
      for(let band=0;band<2;band++){
        const face=[[side*sideX(ya[band],a),ya[band],a],[side*sideX(yb[band],b),yb[band],b],[side*sideX(yb[band+1],b),yb[band+1],b],[side*sideX(ya[band+1],a),ya[band+1],a]];
        poly('formed-hatch-flank',face,paint);
        // Clip the print on each real body triangle, not across a convex shoulder crease.
        // Every new point is interpolated on that plane, avoiding the old intersecting/chord decal.
        for(const triangle of [[face[0],face[1],face[2]],[face[0],face[2],face[3]]]){
          let clipped=clipFace(triangle,p=>p[1]-stripe(p[2])[0]);clipped=clipFace(clipped,p=>stripe(p[2])[1]-p[1]);
          if(clipped.length>=3)poly('factory-white-side-sweep',clipped.map(p=>[p[0]+side*.004,p[1],p[2]]),white);
        }
      }
    }
    for(const axle of axles){
      const steps=reduced?6:8;
      for(let i=0;i<steps;i++){
        const a=i*Math.PI/steps,b=(i+1)*Math.PI/steps;
        const pt=(angle,r,x)=>[side*x,.33+r*Math.sin(angle),axle+r*Math.cos(angle)];
        poly('sculpted-wheel-arch-lip',[pt(a,.371,.895),pt(b,.371,.895),pt(b,.430,.895),pt(a,.430,.895)],paint);
        poly('fender-shoulder-bevel',[pt(a,.430,.895),pt(b,.430,.895),pt(b,.477,.852),pt(a,.477,.852)],paint);
        poly('dark-wheel-well-return',[pt(a,.371,.895),pt(a,.382,.72),pt(b,.382,.72),pt(b,.371,.895)],rubber);
      }
      for(const dir of [-1,1])poly('arch-lower-return',[[side*.895,.33,axle+dir*.371],[side*.895,.18,axle+dir*.371],[side*.852,.18,axle+dir*.477],[side*.852,.33,axle+dir*.477]],paint);
    }
    box('short-rocker-skirt',.06,.075,1.69,trim,side*.838,.20,0);
    // Front door perimeter/handle, with a separate rear quarter window rather than sedan doors.
    beam('door-leading-shutline',[side*.846,.24,.74],[side*.848,.86,.74],.006,trim);
    beam('door-trailing-shutline',[side*.859,.24,-.73],[side*.846,.88,-.73],.006,trim);
    box('flush-door-handle',.018,.025,.13,satin,side*.862,.81,-.51);
  }
  // Faceted short bonnet, independently authored crown and shoulder surfaces.
  const hood=[[.91,.865,.775],[1.33,.835,.815],[1.79,.765,.795],[2.03,.682,.742]];
  const hoodPt=(s,u,raise=0)=>[s[2]*u,s[1]+(1-Math.abs(u))*.025+raise,s[0]];
  for(let j=0;j<hood.length-1;j++)for(const pair of [[-1,-.60],[-.60,0],[0,.60],[.60,1]])poly('separate-short-bonnet',[hoodPt(hood[j],pair[0]),hoodPt(hood[j+1],pair[0]),hoodPt(hood[j+1],pair[1]),hoodPt(hood[j],pair[1])],paint);
  for(let j=0;j<hood.length-1;j++)for(const side of [-1,1]){
    const a=hood[j],b=hood[j+1];poly('white-bonnet-stripe',[hoodPt(a,side*.045,.003),hoodPt(b,side*.045,.003),hoodPt(b,side*.20,.003),hoodPt(a,side*.20,.003)],white);
    poly('bonnet-side-fold',[[side*a[2],a[1],a[0]],[side*b[2],b[1],b[0]],[side*section(b[0]).w,section(b[0]).y,b[0]],[side*section(a[0]).w,section(a[0]).y,a[0]]],paint);
  }
  // Nose: recessed intake, black headlight mask and three-dimensional blue bumper cheeks.
  poly('black-front-mask',[[-.76,.62,2.037],[.76,.62,2.037],[.72,.755,2.037],[-.72,.755,2.037]],trim);
  poly('recessed-centre-intake',[[-.51,.25,1.99],[.51,.25,1.99],[.45,.50,1.99],[-.45,.50,1.99]],rubber);
  poly('blue-bumper-crossbar',[[-.76,.51,2.05],[.76,.51,2.05],[.76,.615,2.05],[-.76,.615,2.05]],paint);
  for(const side of [-1,1]){
    poly('front-bumper-cheek',[[side*.52,.22,2.075],[side*.84,.22,1.98],[side*.81,.59,2.02],[side*.69,.51,2.056]],paint);
    poly('outer-bumper-intake',[[side*.55,.28,2.08],[side*.75,.27,2.023],[side*.69,.49,2.061],[side*.61,.49,2.061]],trim);
    poly('intake-recess-sidewall',[[side*.51,.25,1.99],[side*.52,.22,2.075],[side*.60,.48,2.057],[side*.45,.50,1.99]],rubber);
    poly('headlight-angular-housing',[[side*.29,.644,2.046],[side*.70,.658,2.046],[side*.734,.749,2.046],[side*.31,.719,2.046]],rubber);
    beam('white-led-signature',[side*.34,.672,2.052],[side*.68,.692,2.052],.022,mats.headlightEmitter);
    beam('white-led-hook',[side*.68,.692,2.052],[side*.70,.728,2.052],.022,mats.headlightEmitter);
  }
  poly('front-splitter-upper',[[-.89,.18,2.035],[-.81,.18,1.94],[.81,.18,1.94],[.89,.18,2.035],[.59,.18,2.085],[-.59,.18,2.085]],trim);
  beam('splitter-front-edge',[-.59,.16,2.085],[.59,.16,2.085],.025,trim);
  box('front-number-plate',.48,.13,.018,trim,0,.43,2.064);
  poly('triangle-nose-badge',[[-.049,.651,2.055],[.049,.651,2.055],[0,.731,2.055]],silver);
  poly('triangle-badge-inset',[[-.024,.662,2.057],[.024,.662,2.057],[0,.704,2.057]],rubber);
  // Wide hatch greenhouse; roof stays high to the rear, with a steep rear window and tailgate.
  const FL=[.775,.89,.91],FT=[.645,1.355,.20],RT=[.65,1.365,-1.22],RL=[.80,.94,-1.78];
  const windshieldPoints=[[-FL[0],FL[1],FL[2]],[FL[0],FL[1],FL[2]],[FT[0],FT[1],FT[2]],[-FT[0],FT[1],FT[2]]];
  poly('front-windscreen',windshieldPoints,glass,exteriorGlass);
  poly('faint-inner-windscreen',windshieldPoints,new THREE.MeshBasicMaterial({color:0x99b7c9,transparent:true,opacity:.025,side:THREE.DoubleSide,depthWrite:false}),innerGlass);
  poly('rear-hatch-glass',[[-RT[0],RT[1],RT[2]],[RT[0],RT[1],RT[2]],[RL[0],RL[1],RL[2]],[-RL[0],RL[1],RL[2]]],glass,exteriorGlass);
  poly('hatch-roof-centre',[[-.645,1.39,.20],[.645,1.39,.20],[.65,1.39,-1.22],[-.65,1.39,-1.22]],paint);
  poly('roof-white-factory-stripe',[[-.15,1.393,.19],[.15,1.393,.19],[.15,1.393,-1.21],[-.15,1.393,-1.21]],white);
  poly('closed-roof-headlining',[[-.635,1.355,.18],[.635,1.355,.18],[.64,1.355,-1.21],[-.64,1.355,-1.21]],fabric,cabin);
  for(const side of [-1,1]){
    const flip=p=>[p[0]*side,p[1],p[2]],B0=[.782,.90,-.69],B1=[.65,1.36,-.69];
    poly('long-front-door-window',[flip(FL),flip(FT),flip(B1),flip(B0)],glass,exteriorGlass);
    poly('rear-quarter-window',[flip([.78,.91,-.75]),flip([.65,1.36,-.75]),flip([.65,1.365,-1.13]),flip([.792,.965,-1.60])],glass,exteriorGlass);
    beam('slim-black-a-pillar',flip(FL),flip(FT),.043,trim);
    beam('black-b-pillar',flip(B0),flip(B1),.045,trim);
    beam('blue-roof-side-rail',flip(FT),flip(RT),.046,paint);
    beam('lower-window-seal',flip(FL),flip(RL),.024,trim);
    poly('white-sculpted-c-pillar',[flip([.65,1.37,-1.13]),flip(RT),flip(RL),flip([.792,.965,-1.60])],white);
    poly('shoulder-to-window-sill',[[side*section(.91).w,.875,.91],flip(FL),flip(RL),[side*.85,.88,-1.88]],paint);
    poly('inner-quarter-pillar-lining',[flip([.632,1.35,-1.14]),flip([.633,1.35,-1.22]),flip([.773,.94,-1.77]),flip([.773,.955,-1.60])],trim,cabin);
    beam('side-mirror-stem',[side*.79,.90,.70],[side*.985,.973,.65],.022,trim);
  }
  const mirrorSurfaces=[];
  for(const side of [-1,1]){const part=buildSideMirror({side,position:layout.mirrors[side>0?'left':'right'],material:trim,frameMaterial:rubber});shell.add(part.group);mirrorSurfaces.push({mesh:part.surface,region:side>0?'left':'right'});}
  // Tailgate is a hatch panel above a separate bumper, not a sedan boot.
  poly('blue-hatch-tailgate',[[-.80,.80,-2.087],[.80,.80,-2.087],[.80,.94,-1.78],[-.80,.94,-1.78]],paint);
  box('rear-bumper-upper',1.65,.21,.12,paint,0,.51,-2.035);
  box('rear-lamp-black-band',1.59,.145,.026,trim,0,.756,-2.098);
  for(const side of [-1,1]){
    box('rear-led-horizontal',.37,.028,.012,mats.tailEmitter,side*.55,.795,-2.117);
    box('rear-led-downturn',.037,.091,.012,mats.tailEmitter,side*.72,.761,-2.117);
  }
  poly('rear-bumper-faceted-apron',[[-.79,.24,-2.095],[.79,.24,-2.095],[.75,.42,-2.095],[-.75,.42,-2.095]],trim);
  box('rear-diffuser-tray',1.45,.08,.22,trim,0,.19,-1.995);
  for(const x of [-.48,-.24,0,.24,.48])box('rear-diffuser-vane',.024,.12,.23,rubber,x,.23,-2.00);
  const exhaust=new THREE.Mesh(new THREE.TorusGeometry(.047,.007,6,reduced?12:20),silver);exhaust.name='single-round-exhaust-tip';exhaust.position.set(-.57,.31,-2.109);shell.add(exhaust);
  const exhaustDark=new THREE.Mesh(new THREE.CircleGeometry(.041,16),new THREE.MeshBasicMaterial({color:0x090c10,side:THREE.DoubleSide}));exhaustDark.position.set(-.57,.31,-2.108);shell.add(exhaustDark);
  poly('red-triangle-tow-eye',[[-.065,.32,-2.108],[.065,.32,-2.108],[0,.23,-2.108]],mats.tailEmitter);
  for(const side of [-1,1])beam('roof-spoiler-support',[side*.47,1.37,-1.24],[side*.47,1.46,-1.52],.036,trim);
  poly('roof-spoiler-upper',[[-.79,1.455,-1.52],[.79,1.455,-1.52],[.79,1.48,-1.83],[-.79,1.48,-1.83]],trim);
  poly('roof-spoiler-thickness',[[-.79,1.455,-1.52],[-.79,1.42,-1.54],[.79,1.42,-1.54],[.79,1.455,-1.52]],trim);
  for(const side of [-1,1])poly('spoiler-end-cap',[[side*.79,1.455,-1.52],[side*.79,1.48,-1.83],[side*.79,1.39,-1.83],[side*.79,1.42,-1.54]],trim);
  box('underbody-floor',1.49,.045,3.77,rubber,0,.17,-.03);
  // Complete cabin tub, including rear hatch trim, roof and closed front footwells.
  box('aurora-cabin-floor',1.51,.055,3.00,rubber,0,.28,-.51,cabin);
  box('front-footwell-firewall',1.51,.39,.06,trim,0,.48,.89,cabin);
  for(let i=0;i<3;i++){
    const x=.20+i*.12;
    beam('pedal-arm',[x,.51,.85],[x,.38,.76],.014,satin,cabin);
    const pedal=box(i===2?'accelerator-pedal':'clutch-brake-pedal',i===2?.044:.065,.065,.018,rubber,x,.38,.745,cabin);pedal.rotation.x=-.25;
  }
  box('rear-hatch-inner-trim',1.49,.56,.05,trim,0,.56,-1.93,cabin);
  box('boot-parcel-shelf',1.47,.045,.50,satin,0,.80,-1.62,cabin);
  for(const side of [-1,1]){
    box('door-inner-panel',.035,.38,2.34,fabric,side*.752,.66,-.36,cabin,.012);
    box('door-armrest',.09,.06,.58,trim,side*.711,.67,-.18,cabin,.012);
    box('door-handle-inner',.014,.030,.12,silver,side*.706,.79,.10,cabin);
    box('door-blue-inlay',.012,.026,1.52,blueTrim,side*.730,.82,-.32,cabin);
    box('rear-wheelhouse-inner-cap',.16,.32,.78,trim,side*.68,.43,-1.25,cabin);
  }
  for(const x of [-.35,.35]){
    box('front-seat-mount',.38,.06,.45,trim,x,.34,-.37,cabin);
    box('front-seat-pan',.48,.12,.50,fabric,x,.43,-.37,cabin,.022);
    const seatOutline=new THREE.Shape([[-.19,0],[-.235,.14],[-.235,.37],[-.155,.53],[.155,.53],[.235,.37],[.235,.14],[.19,0]].map(p=>new THREE.Vector2(...p)));
    const seatGeometry=new THREE.ExtrudeGeometry(seatOutline,{depth:.12,bevelEnabled:!reduced,bevelSize:.010,bevelThickness:.010,bevelSegments:1,steps:1});seatGeometry.translate(0,0,-.06);
    const back=new THREE.Mesh(seatGeometry,fabric);back.name='front-seat-back';back.position.set(x,.48,-.62);back.rotation.x=-.12;back.castShadow=true;back.receiveShadow=true;cabin.add(back);
    box('front-seat-headrest',.23,.18,.11,trim,x,1.055,-.65,cabin,.017);
    for(const side of [-1,1])box('seat-side-bolster',.065,.38,.16,trim,x+side*.20,.69,-.56,cabin,.012);
    if(!reduced){box('seat-blue-centre-inlay',.055,.35,.008,blueTrim,x,.72,-.548,fine);for(const side of [-1,1])box('seat-stitch',.009,.28,.008,satin,x+side*.135,.72,-.547,fine);}
  }
  box('rear-bench-base',1.18,.09,.40,trim,0,.35,-1.26,cabin);
  box('rear-bench-cushion',1.18,.12,.42,fabric,0,.46,-1.26,cabin,.02);
  box('rear-bench-back',1.18,.42,.11,fabric,0,.73,-1.48,cabin,.02);
  for(const x of [-.44,0,.44])box('rear-headrest',.22,.14,.10,trim,x,.99,-1.50,cabin,.012);
  // Aurora has a continuous, simple road-car dashboard, not Nord's separate display blocks.
  box('dashboard-full-width',1.44,.21,.31,satin,0,.84,.70,cabin,.025);
  box('dashboard-lower-valance',1.40,.25,.16,trim,0,.68,.67,cabin,.018);
  box('glovebox-seam',.52,.005,.008,rubber,-.39,.77,.510,cabin);
  box('centre-console',.22,.23,.85,trim,0,.49,.09,cabin,.018);
  box('gear-gaiter',.12,.025,.16,rubber,0,.62,.14,cabin,.008);
  beam('manual-gearstick',[0,.63,.14],[0,.74,.13],.023,silver,cabin);
  box('gear-knob',.052,.048,.052,trim,0,.752,.13,cabin,.010);
  for(let i=0;i<3;i++){const knob=new THREE.Mesh(new THREE.CylinderGeometry(.022,.022,.018,12),silver);knob.rotation.x=Math.PI/2;knob.position.set((i-1)*.065,.79,.505);cabin.add(knob);}
  const display=(name,w,h,pos,text,parent=cabin)=>{
    const canvas=document.createElement('canvas');canvas.width=384;canvas.height=96;const context=canvas.getContext('2d');context.fillStyle='#0c141a';context.fillRect(0,0,384,96);context.fillStyle='#dbe8f0';context.font='bold 45px sans-serif';context.textAlign='center';context.fillText(text,192,64);
    const texture=new THREE.CanvasTexture(canvas);texture.colorSpace=THREE.SRGBColorSpace;
    const m=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({map:texture}));m.name=name;m.rotation.y=Math.PI;m.position.fromArray(pos);parent.add(m);return {canvas,context,texture,lastUpdate:-Infinity,label:'AURORA S1',accent:'#75b9ee'};
  };
  box('aurora-instrument-hood',.345,.15,.16,trim,...layout.cluster.binnacle,cabin,.018);
  cabin.userData.cockpitDisplay=display('cockpit-instrument-display',.285,.083,layout.cluster.position,'0');updateCockpitDisplay(cabin.userData.cockpitDisplay,{speed:0,gear:1,revFrac:0},performance.now());
  box('centre-screen-bezel',.29,.15,.034,trim,-.10,.982,.65,cabin,.008);display('infotainment-display',.258,.106,[-.10,.982,.629],'APEX');
  for(const x of [-.57,.56]){box('dashboard-air-vent',.16,.063,.012,rubber,x,.87,.534,cabin);if(!reduced)for(let i=0;i<4;i++)box('vent-louvre',.135,.004,.012,satin,x,.845+i*.014,.527,fine);}
  const steering=buildSteeringWheel(layout.wheel,{reduced,badge:'triangle'});steering.name='aurora-round-steering';steering.getObjectByName('round-steering-rim').name='aurora-steering-rim';cabin.add(steering);
  const [wx,wy,wz]=layout.wheel.position;beam('steering-column-short',[wx,wy,wz+.024],[wx,wy-.04,wz+.12],.032,trim,cabin);beam('steering-column-under-dash',[wx,wy-.04,wz+.12],[wx,wy-.23,wz+.33],.032,trim,cabin);
  cabin.userData.steering=steering;cabin.userData.eye={...layout.eye};
  const interiorMirror=buildInteriorMirror({position:layout.mirrors.centre,mount:layout.mirrorMount});cabin.add(interiorMirror.group);mirrorSurfaces.push({mesh:interiorMirror.surface,region:'centre'});
  // The small seated pilot supplies a readable helmet through the exterior glass; hidden in cockpit.
  const pilot=new THREE.Group();pilot.name='aurora-driver-figure';cabin.add(pilot);
  box('pilot-torso',.29,.37,.20,trim,.35,.77,-.42,pilot,.02);
  const helmet=new THREE.Mesh(new THREE.IcosahedronGeometry(.105,reduced?0:1),trim);helmet.name='pilot-helmet';helmet.position.set(.35,1.15,-.40);pilot.add(helmet);
  box('pilot-neck',.075,.11,.075,fabric,.35,1.00,-.40,pilot);
  box('helmet-visor',.145,.044,.035,rubber,.35,1.16,-.303,pilot,.005);
  for(const side of [-1,1]){beam('pilot-arm',[.35+side*.14,.88,-.37],[wx+side*.15,wy,wz-.02],.065,fabric,pilot);}
  cabin.userData.driver=pilot;cabin.userData.driverBody=pilot;
  // Five-spoke silver alloys, live brake discs, suspension and steering pivots retain the game contract.
  const wheels=[];
  for(const z of [spec.phys.wb/2,-spec.phys.wb/2])for(const side of [-1,1]){
    const hub=new THREE.Group();hub.name=`wheel-${z>0?'front':'rear'}-${side}`;hub.position.set(side*spec.body.track/2,spec.body.wheelR,z);
    const assembly=wheelAssembly({r:spec.body.wheelR,width:.22,style:'spoke',spokes:5,caliper:0x4a515d,hubColor:0x717985,dir:side,detail:reduced?'reduced':'full',surfaceDetail:false});hub.add(assembly);hub.userData={front:z>0,spin:assembly.userData.spin,discMat:assembly.userData.discMat,hx:side*spec.body.track/2,hz:z};root.add(hub);wheels.push(hub);
  }
  // Factory typography stays a texture; silhouette, white sweeps, arches and body form are geometry.
  const label=(name,text,w,h,x,y,z,rotation=0,parent=shell)=>{
    const c=document.createElement('canvas');c.width=256;c.height=64;const ctx=c.getContext('2d');ctx.clearRect(0,0,256,64);ctx.fillStyle='#eef2f5';ctx.font='italic bold 45px sans-serif';ctx.textAlign='center';ctx.fillText(text,128,49);const map=new THREE.CanvasTexture(c);map.colorSpace=THREE.SRGBColorSpace;
    const m=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({map,transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}));m.name=name;m.rotation.y=rotation;m.position.set(x,y,z);parent.add(m);return m;
  };
  label('front-apex-plate','APEX',.36,.085,0,.43,2.075);label('tailgate-apex','A P E X',.62,.065,0,.765,-2.115,Math.PI);label('rear-s1-script','S1',.14,.058,.58,.63,-2.103,Math.PI);
  const number=options.number||1,c=document.createElement('canvas');c.width=192;c.height=256;const ctx=c.getContext('2d');ctx.fillStyle='#10151c';ctx.fillRect(0,0,192,256);ctx.strokeStyle='#eef2f5';ctx.lineWidth=5;ctx.strokeRect(3,3,186,250);ctx.fillStyle='white';ctx.textAlign='center';ctx.font='bold 23px sans-serif';ctx.fillText('GRAND PRIX',96,32);ctx.font='bold 160px sans-serif';ctx.fillText(String(number),96,189);ctx.font='bold 15px sans-serif';ctx.fillText('FACTORY STUDIO',96,231);
  const numberMap=new THREE.CanvasTexture(c);numberMap.colorSpace=THREE.SRGBColorSpace;const numberMat=new THREE.MeshBasicMaterial({map:numberMap,side:THREE.DoubleSide});
  for(const side of [-1,1]){
    // Conform the print to the door's shoulder crease instead of floating a flat sign outside it.
    const positions=[],uv=[],indices=[],levels=[.35,.80,.86];
    for(const y of levels)for(const z of [.30,-.12]){positions.push(side*(sideX(y,z)+.016),y,z);uv.push(side>0?(z===.30?0:1):(z===.30?1:0),(y-.35)/.51);}
    for(let i=0;i<2;i++){const a=i*2;indices.push(a,a+1,a+3,a,a+3,a+2);}
    const geo=new THREE.BufferGeometry();geo.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));geo.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));geo.setIndex(indices);geo.computeVertexNormals();const badge=new THREE.Mesh(geo,numberMat);badge.name='conformal-factory-door-number';shell.add(badge);
    label('side-apex-wordmark','APEX',.40,.105,side*.881,.554,-.49,side*Math.PI/2);
  }
  return {group:root,shell,cabin,greenhouse,wheels,shellY:0,visualLOD:lod,mirrorSurfaces,roofPanel:null,exteriorMirrors:[],handlesNumberDecals:true};
}
