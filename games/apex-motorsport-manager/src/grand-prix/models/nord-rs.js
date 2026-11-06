import * as THREE from '../../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay } from '../carart.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { buildSideMirror } from './side-mirror.js';
import { buildSteeringWheel } from './steering-wheel.js';
import { buildInteriorMirror } from './interior-mirror.js';

// Nord RS, authored in metres. +Z nose, +X driver side, Y=0 tyre contact.
// This model deliberately does not use FORMS, sectionPoint, loftGeometry or buildInterior.
export function buildNordRS(spec, mats, options = {}) {
  const reduced = options.detail === 'reduced';
  const layout=getCockpitLayout(spec);
  const root = new THREE.Group(); root.name = 'nord-rs-independent';
  const shell = new THREE.Group(); shell.name = 'nord-body'; root.add(shell);
  const paint = new THREE.MeshStandardMaterial({color:spec.color,roughness:.38,metalness:.12});
  mats.paint = paint;
  const trim = new THREE.MeshStandardMaterial({color:0x1f2329,roughness:.65,flatShading:true});
  const satin = new THREE.MeshStandardMaterial({color:0x414955,roughness:.72,flatShading:true});
  const lime = new THREE.MeshStandardMaterial({color:0xc6ff63,roughness:.5});
  const silver = new THREE.MeshStandardMaterial({color:0xaeb8c3,metalness:.5,roughness:.35});
  const glass = new THREE.MeshStandardMaterial({color:0x43566a,transparent:true,opacity:.38,roughness:.16,metalness:.1,side:THREE.DoubleSide,depthWrite:false});
  const upholstery = new THREE.MeshStandardMaterial({color:0x252c35,roughness:.95});
  const black = new THREE.MeshStandardMaterial({color:0x090d12,roughness:.85});
  const mirrorSurfaces=[];
  const quad = (name, points, material, parent=shell) => {
    const g = new THREE.BufferGeometry(); g.setAttribute('position',new THREE.Float32BufferAttribute(points.flat(),3));
    g.setIndex(points.length===4?[0,1,2,0,2,3]:Array.from({length:points.length-2},(_,i)=>[0,i+1,i+2]).flat());
    g.computeVertexNormals(); const m=new THREE.Mesh(g,material); m.name=name; m.material.side=THREE.DoubleSide;m.castShadow=!material.transparent;m.receiveShadow=true;parent.add(m); return m;
  };
  const box = (name,w,h,d,material,x,y,z,parent=shell) => {
    let geometry;
    if(!reduced && /seat|bucket|headrest|dashboard|mirror-case|gear-knob|steering-hub/.test(name)) {
      const bevel=Math.min(.025,w*.12,h*.12,d*.20), shape=new THREE.Shape();
      shape.moveTo(-w/2+bevel,-h/2+bevel);shape.lineTo(w/2-bevel,-h/2+bevel);shape.lineTo(w/2-bevel,h/2-bevel);shape.lineTo(-w/2+bevel,h/2-bevel);shape.closePath();
      geometry=new THREE.ExtrudeGeometry(shape,{depth:d-2*bevel,bevelEnabled:true,bevelThickness:bevel,bevelSize:bevel,bevelSegments:1,steps:1});geometry.translate(0,0,-d/2+bevel);
    } else geometry=new THREE.BoxGeometry(w,h,d);
    const m=new THREE.Mesh(geometry,material);m.name=name;m.position.set(x,y,z);m.castShadow=true;m.receiveShadow=true;parent.add(m);return m;
  };
  const beam = (name,a,b,w,material,parent=shell) => {const d=new THREE.Vector3(...b).sub(new THREE.Vector3(...a));const m=box(name,w,d.length(),w,material,(a[0]+b[0])/2,(a[1]+b[1])/2,(a[2]+b[2])/2,parent);m.quaternion.setFromUnitVectors(new THREE.Vector3(0,1,0),d.normalize());return m;};
  const stations = [[2.32,.72,.66],[2.08,.88,.77],[1.36,.93,.86],[.62,.90,.86],[-.80,.91,.87],[-1.55,.93,.88],[-2.12,.90,.82],[-2.32,.80,.72]];
  const width = z => {for(let i=0;i<stations.length-1;i++){const a=stations[i],b=stations[i+1];if(z<=a[0]&&z>=b[0])return a[1]+(b[1]-a[1])*(a[0]-z)/(a[0]-b[0]);}return .80;};
  // Triangulated side skin with true open wheel arches cut into its silhouette.
  for(const side of [-1,1]) {
    const shape=new THREE.Shape(); shape.moveTo(stations[0][0],stations[0][2]);
    for(const [z,,y] of stations.slice(1))shape.lineTo(z,y);
    shape.lineTo(-2.32,.18);
    const radius=.40,cy=.34,theta=Math.asin((cy-.18)/radius);
    for(const axle of [-1.36,1.36]) {
      shape.lineTo(axle-radius*Math.cos(theta),.18);
      for(let i=0;i<= (reduced?14:24);i++){const a=-theta+(Math.PI+2*theta)*i/(reduced?14:24);shape.lineTo(axle-radius*Math.cos(a),cy+radius*Math.sin(a));}
    }
    shape.lineTo(2.32,.18);shape.closePath();
    const g=new THREE.ShapeGeometry(shape);const p=g.attributes.position;
    for(let i=0;i<p.count;i++){const z=p.getX(i),y=p.getY(i);p.setXYZ(i,side*(width(z)-Math.max(0,y-.66)*.12),y,z);}g.computeVertexNormals();
    const normals=g.attributes.normal;for(let i=0;i<normals.count;i++)normals.setXYZ(i,side,0,0);
    const m=new THREE.Mesh(g,paint);m.name=`body-side-${side}`;m.castShadow=true;shell.add(m);
    // Separate arch lips and inner wheelhouse surfaces.
    for(const axle of [-1.36,1.36]) {
      const verts=[];const count=reduced?12:22;
      for(let i=0;i<=count;i++){const a=-.12+(Math.PI+.24)*i/count;for(const r of [.40,.435])verts.push(side*(width(axle)+.007),.34+r*Math.sin(a),axle-r*Math.cos(a));}
      const ag=new THREE.BufferGeometry();ag.setAttribute('position',new THREE.Float32BufferAttribute(verts,3));const idx=[];for(let i=0;i<count;i++){const a=i*2;idx.push(a,a+1,a+3,a,a+3,a+2);}ag.setIndex(idx);ag.computeVertexNormals();const arch=new THREE.Mesh(ag,paint);arch.name='sculpted-wheel-arch';shell.add(arch);
    }
    // Four door shut lines and four individual handles.
    for(const z of [.64,-.36,-1.22])beam('door-shut-line',[side*.913,.28,z],[side*.913,.83,z],.008,trim);
    for(const z of [-.19,-1.03])box('door-handle',.025,.026,.14,silver,side*.926,.77,z);
    box('rocker-sill',.07,.09,2.0,trim,side*.88,.20,-.02);
    quad('apex-side-band',[[side*.937,.27,1.0],[side*.937,.39,.80],[side*.937,.39,-1.12],[side*.937,.27,-1.22]],trim);
    quad('lime-sill-graphic',[[side*.942,.285,-.60],[side*.942,.285,-1.1],[side*.942,.37,-.99],[side*.942,.37,-.49]],lime);
  }
  // Hood and trunk are separate polygon panels, with a cabin opening between them.
  for(const side of [-1,1]) {
    quad('shoulder-belt-panel',[[side*.90,.86,.64],[side*.78,.86,.64],[side*.79,.88,-1.55],[side*.93,.88,-1.55]],paint);
    quad('hood-centre',[[0,.74,2.32],[side*.58,.74,2.32],[side*.67,.86,.64],[0,.86,.64]],paint);
    quad('hood-shoulder',[[side*.58,.74,2.32],[side*.72,.66,2.32],[side*.93,.86,1.36],[side*.90,.86,.64],[side*.67,.86,.64]],paint);
    quad('boot-lid',[[0,.88,-1.54],[side*.93,.88,-1.54],[side*.80,.72,-2.32],[0,.72,-2.32]],paint);
    const vent=box('hood-heat-extractor',.16,.012,.32,trim,side*.44,.866,.98);vent.rotation.y=side*.12;
  }
  quad('front-bumper',[[ -.72,.18,2.32],[.72,.18,2.32],[.72,.66,2.32],[-.72,.66,2.32]],paint);
  quad('nose-upper-band',[[-.72,.66,2.32],[.72,.66,2.32],[.58,.74,2.32],[-.58,.74,2.32]],paint);
  quad('rear-bumper',[[ -.80,.18,-2.32],[.80,.18,-2.32],[.80,.72,-2.32],[-.80,.72,-2.32]],paint);
  box('undertray',1.55,.035,4.2,black,0,.18,0);
  // Three-box sedan greenhouse. Explicit flat glass panes and solid roof/pillars.
  const cabin = new THREE.Group();cabin.name='nord-complete-interior';shell.add(cabin);
  const greenhouse=new THREE.Group();greenhouse.name='nord-glazing';shell.add(greenhouse);
  quad('windscreen',[[-.78,.86,.64],[.78,.86,.64],[.65,1.28,-.06],[-.65,1.28,-.06]],glass,greenhouse);
  quad('rear-screen',[[-.64,1.28,-.98],[.64,1.28,-.98],[.79,.88,-1.55],[-.79,.88,-1.55]],glass,greenhouse);
  quad('solid-roof',[[-.65,1.30,-.06],[.65,1.30,-.06],[.64,1.30,-.98],[-.64,1.30,-.98]],trim);
  for(const side of [-1,1]) {
    const A=[side*.78,.86,.64],B=[side*.65,1.28,-.06],C=[side*.64,1.28,-.98],D=[side*.79,.88,-1.55];
    quad('front-door-glass',[A,B,[side*.648,1.28,-.47],[side*.79,.87,-.47]],glass,greenhouse);
    quad('rear-door-glass',[[side*.79,.87,-.51],[side*.648,1.28,-.51],C,D],glass,greenhouse);
    beam('a-pillar',A,B,.065,trim);beam('roof-rail',B,C,.055,paint);beam('b-pillar',[side*.79,.87,-.49],[side*.648,1.29,-.49],.06,trim);
    quad('solid-c-pillar',[C,D,[side*.91,.88,-1.62],[side*.72,1.26,-1.04]],paint);
    beam('window-belt',A,D,.035,trim);
    box('door-inner-panel',.04,.28,1.55,upholstery,side*.77,.68,-.40,cabin);
    box('door-armrest',.09,.05,.44,satin,side*.71,.67,-.30,cabin);
    box('inside-door-latch',.012,.035,.13,silver,side*.70,.80,-.12,cabin);
    box('door-lime-trim',.012,.012,1.2,lime,side*.743,.81,-.38,cabin);
    beam('mirror-stalk',[side*.80,.90,.49],[side*1.00,.948,.422],.022,trim);
    const mirror=buildSideMirror({side,position:layout.mirrors[side>0?'left':'right'],material:trim,frameMaterial:black});
    shell.add(mirror.group);
    mirrorSurfaces.push({mesh:mirror.surface,region:side>0?'left':'right'});
  }
  // Front/rear lighting and polygonal intake areas, not painted-on silhouettes.
  quad('trapezoid-intake',[[-.60,.23,2.335],[.60,.23,2.335],[.47,.49,2.335],[-.47,.49,2.335]],black);
  const grille=new THREE.Mesh(new THREE.PlaneGeometry(.88,.15),mats.grille);grille.name='recessed-grille-mesh';grille.position.set(0,.375,2.34);shell.add(grille);
  beam('intake-left-surround',[-.63,.22,2.35],[-.49,.51,2.35],.045,trim);
  beam('intake-right-surround',[.63,.22,2.35],[.49,.51,2.35],.045,trim);
  for(const x of [-.30,0,.30])box('front-aero-vane',.028,.075,.08,trim,x,.25,2.36);
  box('front-splitter',1.62,.045,.22,trim,0,.16,2.24);
  for(const side of [-1,1]) {
    box('headlamp-housing',.43,.075,.06,trim,side*.47,.615,2.33);
    box('headlamp-led',.35,.025,.012,mats.headlightEmitter,side*.47,.617,2.366);
    const insert=box('vertical-lime-insert',.026,.20,.02,lime,side*.665,.32,2.35);insert.rotation.z=side*.25;
    box('rear-light',.48,.055,.028,mats.tailEmitter,side*.51,.655,-2.344);
    box('exhaust-surround',.23,.12,.08,silver,side*.57,.30,-2.35);
    box('exhaust-opening',.18,.075,.015,black,side*.57,.30,-2.397);
  }
  box('rear-dark-fascia',1.62,.11,.035,trim,0,.65,-2.33);
  box('rear-diffuser',1.62,.16,.24,trim,0,.23,-2.26);
  for(const x of [-.36,-.12,.12,.36])box('diffuser-fin',.025,.16,.27,satin,x,.22,-2.3);
  for(const side of [-1,1])beam('wing-pylon',[side*.42,.82,-1.94],[side*.42,1.12,-2.02],.055,trim);
  box('rear-wing',1.63,.045,.30,trim,0,1.15,-2.03);
  for(const side of [-1,1])box('wing-endplate',.025,.13,.34,trim,side*.81,1.11,-2.03);
  // Interior: floor, four seats, dash, instrument screen, console, steering, rear bench.
  box('cabin-floor',1.60,.055,2.50,black,0,.30,-.35,cabin);
  box('footwell-firewall',1.60,.38,.06,black,0,.52,.74,cabin);
  for(const side of [-1,1])box('footwell-side-liner',.07,.25,2.45,upholstery,side*.78,.43,-.35,cabin);
  const fine=new THREE.Group();fine.name='nord-interior-detail-lod0';
  const lod=new THREE.LOD();lod.name='nord-detail-lod';lod.addLevel(fine,0);lod.addLevel(new THREE.Group(),28);cabin.add(lod);
  for(const x of [-.37,.37])for(const rear of [false,true]) {
    const z=rear?-1.15:-.35;
    box(rear?'rear-seat-cushion':'front-bucket-cushion',.49,.10,rear?.35:.47,upholstery,x,.42,z,cabin);
    const back=box(rear?'rear-seat-back':'front-bucket-back',.49,rear?.38:.53,.10,upholstery,x,rear?.65:.70,z-.23,cabin);back.rotation.x=-.12;
    box('seat-headrest',.23,.16,.095,upholstery,x,rear?.91:1.00,z-.25,cabin);
    if(!reduced){for(const s of [-1,1])box('bucket-bolster',.06,.35,.13,satin,x+s*.22,.68,z-.18,fine);box('seat-lime-seam',.014,.36,.012,lime,x,.67,z-.17,fine);}
  }
  box('dashboard-top',1.43,.12,.30,satin,0,.86,.47,cabin);
  box('dashboard-lower',1.37,.22,.16,trim,0,.72,.43,cabin);
  box('centre-tunnel',.25,.17,.85,satin,0,.46,-.03,cabin);
  box('console-switch-bezel',.16,.015,.24,trim,0,.555,-.14,cabin);
  const lever=box('gear-lever',.025,.14,.025,silver,0,.63,-.14,cabin);box('gear-knob',.06,.04,.06,trim,0,.71,-.14,cabin);
  function display(name,w,h,x,y,z,label,parent=cabin){const c=document.createElement('canvas');c.width=256;c.height=128;const ctx=c.getContext('2d');ctx.fillStyle='#10181d';ctx.fillRect(0,0,256,128);ctx.fillStyle='#c6ff63';ctx.font='bold 42px sans-serif';ctx.fillText(label,20,58);for(let i=0;i<3;i++)ctx.fillRect(20,80+i*12,170-i*35,4);const t=new THREE.CanvasTexture(c);t.colorSpace=THREE.SRGBColorSpace;const m=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({map:t}));m.name=name;m.rotation.y=Math.PI;m.position.set(x,y,z);parent.add(m);return {canvas:c,context:ctx,texture:t,lastUpdate:-Infinity,label:'NORD RS',accent:'#c6ff63'};}
  box('instrument-binnacle',.39,.17,.18,trim,...layout.cluster.binnacle,cabin);
  cabin.userData.cockpitDisplay=display('instrument-display',.32,.105,...layout.cluster.position,'0');
  updateCockpitDisplay(cabin.userData.cockpitDisplay,{speed:0,gear:1,revFrac:0},performance.now());
  box('centre-screen-frame',.33,.17,.045,trim,-.12,.94,.30,cabin);display('centre-screen',.29,.12,-.12,.94,.274,'APEX');
  for(let i=-1;i<=1;i++){const d=new THREE.Mesh(new THREE.CylinderGeometry(.027,.027,.015,12),silver);d.rotation.x=Math.PI/2;d.position.set(-.12+i*.076,.79,.33);cabin.add(d);}
  const steering=buildSteeringWheel(layout.wheel,{reduced,badge:'apex'});steering.name='nord-steering';steering.getObjectByName('round-steering-rim').name='nord-round-steering-rim';cabin.add(steering);
  const [wheelX,wheelY,wheelZ]=layout.wheel.position;
  beam('steering-column',[wheelX,wheelY-.012,wheelZ+.025],[wheelX,wheelY-.04,wheelZ+.12],.035,trim,cabin);
  beam('steering-column-lower',[wheelX,wheelY-.04,wheelZ+.12],[wheelX,wheelY-.22,wheelZ+.33],.035,trim,cabin);
  cabin.userData.steering=steering;cabin.userData.eye={...layout.eye};
  const interiorMirror=buildInteriorMirror({position:layout.mirrors.centre,mount:layout.mirrorMount});cabin.add(interiorMirror.group);
  mirrorSurfaces.push({mesh:interiorMirror.surface,region:'centre'});
  // Separate wheel pivots preserve the existing suspension, steering, spin and brake glow contract.
  const wheels=[];for(const z of [spec.phys.wb/2,-spec.phys.wb/2])for(const side of [-1,1]){const hub=new THREE.Group();hub.name=`wheel-${z>0?'front':'rear'}-${side}`;hub.position.set(side*.79,spec.body.wheelR,z);const assembly=wheelAssembly({r:spec.body.wheelR,width:.24,style:'spoke',spokes:6,caliper:0xc6ff63,hubColor:0x414955,dir:side,detail:reduced?'reduced':'full'});hub.add(assembly);hub.userData={front:z>0,spin:assembly.userData.spin,discMat:assembly.userData.discMat,hx:side*.79,hz:z};root.add(hub);wheels.push(hub);}
  // Side lettering uses a small transparent decal; all silhouette and stripes above are polygons.
  const textCanvas=document.createElement('canvas');textCanvas.width=256;textCanvas.height=64;const ctx=textCanvas.getContext('2d');ctx.font='italic bold 50px sans-serif';ctx.fillStyle='#20252b';ctx.fillText('APEX',8,52);const textMap=new THREE.CanvasTexture(textCanvas);textMap.colorSpace=THREE.SRGBColorSpace;
  for(const side of [-1,1]){const d=new THREE.Mesh(new THREE.PlaneGeometry(.54,.135),new THREE.MeshBasicMaterial({map:textMap,transparent:true,depthWrite:false}));d.name='apex-door-lettering';d.rotation.y=side*Math.PI/2;d.position.set(side*.941,.51,-.65);shell.add(d);}
  return {group:root,shell,cabin,greenhouse,wheels,shellY:0,roofPanel:null,exteriorMirrors:[],visualLOD:lod,mirrorSurfaces};
}

