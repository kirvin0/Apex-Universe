import * as THREE from '../../vendor/three.module.js';
import { buildSteeringWheel } from './steering-wheel.js';
import { chamfered } from './mesh-parts.js';

export function pinnacleWheel(layout, materials, reduced) {
  const wheel=buildSteeringWheel(layout,{reduced});
  const badge=wheel.getObjectByName('wheel-embossed-brand');
  for(const child of [...wheel.children]){
    if(child===badge)continue;
    wheel.remove(child);
    child.geometry.dispose();
  }
  const points=[[-.105,-.116],[-.066,-.131],[.066,-.131],[.104,-.116],
    [.137,-.070],[.145,.004],[.121,.082],[.083,.121],[.047,.130],
    [-.047,.130],[-.083,.121],[-.121,.082],[-.145,.004],[-.137,-.070]];
  const path=new THREE.CatmullRomCurve3(points.map(([x,y])=>new THREE.Vector3(x,y,0)),true);
  const grip=new THREE.Mesh(new THREE.TubeGeometry(path,reduced?48:96,.016,reduced?8:12,true),materials.fabric);
  grip.name='squared-suede-rim';wheel.add(grip);
  function pierced(name,points,hole){
    const shape=new THREE.Shape(points.map(([x,y])=>new THREE.Vector2(x,y)));
    shape.holes.push(new THREE.Path(hole.map(([x,y])=>new THREE.Vector2(x,y))));
    const mesh=new THREE.Mesh(new THREE.ExtrudeGeometry(shape,{depth:.009,bevelEnabled:true,bevelSegments:2,bevelSize:.0013,bevelThickness:.0015}),materials.titanium);
    mesh.position.z=-.012;mesh.name=name;wheel.add(mesh);
  }
  for(const side of [-1,1]){
    const flip=arr=>arr.map(([x,y])=>[side*x,y]);
    pierced('pierced-side-spoke',flip([[.034,.034],[.119,.018],[.129,-.013],[.040,-.022]]),
      flip([[.056,.018],[.058,-.008],[.111,-.005],[.105,.008]]));
  }
  pierced('pierced-lower-spoke',[[-.034,-.023],[.034,-.023],[.017,-.132],[-.017,-.132]],
    [[-.019,-.045],[-.009,-.117],[.009,-.117],[.019,-.045]]);
  chamfered(wheel,'bolted-hexagonal-boss',.117,.102,.026,.021,[0,-.001,-.020],materials.tub);
  for(const x of [-.042,.042])for(const y of [-.026,.026]){
    const screw=new THREE.Mesh(new THREE.CylinderGeometry(.0032,.0032,.002,8),materials.titanium);
    screw.name='boss-machine-screw';screw.rotation.x=Math.PI/2;screw.position.set(x,y,-.034);wheel.add(screw);
  }
  badge.position.set(0,0,-.036);
  const witness=new THREE.Mesh(new THREE.CylinderGeometry(.0166,.0166,.012,16),materials.accent);
  witness.rotation.z=Math.PI/2;witness.position.y=.132;witness.name='teal-wheel-index';wheel.add(witness);
  return wheel;
}
