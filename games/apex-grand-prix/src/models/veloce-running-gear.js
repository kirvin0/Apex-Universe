import * as THREE from '../../vendor/three.module.js';
import { region, box, chamfered } from './mesh-parts.js';

// Construction coordinates are shared with the body: metres, +Z nose, +Y up.
export function veloceHardpoints(spec) {
  const corners = {}, steering_hardpoints = {};
  for (const front of [true, false]) for (const side of [1, -1]) {
    const tag = (front ? 'f' : 'r') + (side > 0 ? 'l' : 'r');
    const z = (front ? 1 : -1) * spec.phys.wb / 2;
    const halfTrack = (front ? spec.body.track : 1.56) / 2;
    const hub = [side * halfTrack, spec.body.wheelR, z];
    const lower = [side * (halfTrack - .091), .267, z];
    const frontMount = [side * .385, .277, z + .149];
    const rearMount = [side * .385, .277, z - .149];
    const shockRatio = .60;
    const lowerPerch = [frontMount[0] + shockRatio * (lower[0] - frontMount[0]),
      frontMount[1] + shockRatio * (lower[1] - frontMount[1]), z];
    corners[tag] = {hub, ball_joint: lower, arm_front_mount: frontMount, arm_rear_mount: rearMount,
      strut_top: [side * .484, .64, z], strut_bottom: lowerPerch, shock_motion_ratio: shockRatio};
    if (front) {
      const outer = [side * (halfTrack - .016), .344, z - .147];
      const inner = [outer[0] - (lower[0] - frontMount[0]), outer[1] + frontMount[1] - lower[1], outer[2]];
      steering_hardpoints[tag] = {hub, inner, outer, length: Math.hypot(...outer.map((v, i) => v - inner[i]))};
    }
  }
  return {corners, steering_hardpoints};
}

export function buildVeloceRunningGear(parent, mats, spec) {
  const {corners, steering_hardpoints} = veloceHardpoints(spec);
  const assembly = region(parent, 'Veloce-running-gear');
  assembly.userData.omit_ai_internals = true;
  const engine = region(assembly, 'V6-30TT');
  const driveline = region(assembly, 'Six-speed-DCT-and-final-drive');
  const suspension = region(assembly, 'Inboard-suspension');
  function shaft(group, name, start, end, radius, material, radiusEnd = radius, sides = 16) {
    const a = new THREE.Vector3(...start), b = new THREE.Vector3(...end);
    const axis = b.clone().sub(a);
    const mesh = new THREE.Mesh(new THREE.CylinderGeometry(radiusEnd, radius, axis.length(), sides), material);
    mesh.name = name;
    mesh.position.copy(a).lerp(b, .5);
    mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), axis.normalize());
    group.add(mesh);
    return mesh;
  }
  function pipe(group, name, points, radius, mat) {
    const curve = new THREE.CatmullRomCurve3(points.map(p => new THREE.Vector3(...p)));
    const mesh = new THREE.Mesh(new THREE.TubeGeometry(curve, points.length * 4, radius, 8, false), mat);
    mesh.name = name;
    group.add(mesh);
    return mesh;
  }
  chamfered(engine, 'Sump', .31,.105,.46,.024,[0,.32,1.36],mats.satin);
  chamfered(engine, 'Crankcase', .34,.19,.52,.028,[0,.44,1.36],mats.satin);
  for (const side of [-1,1]) {
    const bank = region(engine, 'Three-cylinder-bank-'+side);
    bank.position.set(side*.086,.48,1.36);
    bank.rotation.z = -side*Math.PI/6;
    chamfered(bank,'Cylinder-head',.18,.175,.51,.015,[0,.095,0],mats.silver);
    chamfered(bank,'Cam-cover',.176,.047,.515,.018,[0,.203,0],mats.trim);
    for (const z of [-.165,0,.165]) {
      box(bank,'Ignition-coil',[.043,.019,.057],[0,.236,z],mats.well);
      for (const x of [-.069,.069]) shaft(bank,'Cover-bolt',[x,.224,z],[x,.234,z],.008,mats.satin,.008,6);
      pipe(engine,'Exhaust-primary',[[side*.22,.56,1.36+z],[side*.29,.52,1.36+z],[side*.326,.465,1.43]],.018,mats.satin);
    }
    shaft(engine,'Turbo-bearing',[side*.297,.47,1.435],[side*.367,.47,1.435],.033,mats.trim);
    for (const x of [.29,.369]) {
      const housing = new THREE.Mesh(new THREE.TorusGeometry(.049,.021,10,24),mats.silver);
      housing.name='Turbo-scroll';
      housing.position.set(side*x,.47,1.435); housing.rotation.y=Math.PI/2; engine.add(housing);
    }
    pipe(engine,'Charge-pipe',[[side*.369,.519,1.435],[side*.39,.548,1.53],[side*.386,.49,1.79],[side*.32,.44,1.88]],.026,mats.silver);
    pipe(engine,'Downpipe',[[side*.289,.42,1.435],[side*.26,.265,1.24],[side*.20,.23,.73],[side*.16,.22,.2]],.032,mats.satin);
  }
  chamfered(engine,'Intake-plenum',.14,.077,.38,.022,[0,.642,1.37],mats.satin);
  box(engine,'Charge-cooler',[.67,.185,.068],[0,.425,1.89],mats.trim);
  for(let i=0;i<13;i++) box(engine,'Cooler-fin',[.65,.003,.012],[0,.344+i*.013,1.929],mats.satin);
  shaft(driveline,'Bell-housing',[0,.395,1.10],[0,.395,.905],.159,mats.satin,.113);
  shaft(driveline,'Dual-clutch-case',[0,.395,.906],[0,.395,.48],.113,mats.satin,.078);
  for(let i=0;i<5;i++) {
    const z=.54+i*.07, r=.086+i*.006;
    shaft(driveline,'Gearbox-case-rib',[0,.395,z-.007],[0,.395,z+.007],r,mats.silver);
  }
  shaft(driveline,'Prop-shaft',[0,.344,.485],[0,.344,-1.22],.035,mats.trim);
  chamfered(driveline,'Rear-differential',.238,.164,.268,.035,[0,.35,-1.35],mats.satin);
  for(const side of [-1,1]) {
    shaft(driveline,'Halfshaft',[side*.105,.35,-1.35],[side*.78,.35,-1.35],.017,mats.silver);
    for(const x of [.14,.68]) for(let i=0;i<4;i++)
      shaft(driveline,'CV-boot-fold',[side*(x+i*.012),.35,-1.35],[side*(x+i*.012+.009),.35,-1.35],.038-i*.003,mats.well);
    for(const front of [true,false]) {
      const z=(front?1:-1)*spec.phys.wb/2;
      const wheelX=(front?spec.body.track:1.56)*.5;
      const corner=region(suspension,(front?'Double-wishbone':'Multi-link')+'-'+side);
      const wheelTag = (front ? 'f' : 'r') + (side > 0 ? 'l' : 'r');
      const points=corners[wheelTag],lower=points.ball_joint,upper=[side*(wheelX-.118),.455,z];
      // Parallel front arms and the five rear links share the lower joint's
      // transverse-plane radius. The upright translates along this exact arc.
      const innerFor=(outer,dz)=>[outer[0]+points.arm_front_mount[0]-lower[0],
        outer[1]+points.arm_front_mount[1]-lower[1],z+dz];
      function moving(mesh, role, chassis, wheel, start = chassis, end = wheel) {
        Object.assign(mesh.userData, {native_motion:role, wheel_tag:wheelTag,
          chassis_mount:chassis, wheel_mount:wheel, rest_start:start, rest_end:end});
        return mesh;
      }
      function controlArm(name, a, b, radius, material) {
        return moving(shaft(corner,name,a,b,radius,material),'suspension_link',a,b);
      }
      for(const mount of [points.arm_front_mount,points.arm_rear_mount]) {
        controlArm('Lower-control-arm',mount,lower,.016,mats.satin);
        controlArm('Upper-link',innerFor(upper,(mount[2]-z)*.81),upper,.013,mats.silver);
      }
      if(front) {
        const tie=steering_hardpoints[wheelTag];
        controlArm('Rack-tie-rod',tie.inner,tie.outer,.012,mats.silver).userData.steer_follows=true;
      } else {
        const toe=[side*(wheelX-.105),.36,z-.081];
        controlArm('Rear-toe-link',innerFor(toe,-.19),toe,.012,mats.satin);
      }
      const low=points.strut_bottom,high=points.strut_top;
      const alongShock=t=>low.map((value,i)=>value+t*(high[i]-value));
      const joint=alongShock(.61);
      const damper=(mesh,role,a,b)=>{moving(mesh,role,high,low,a,b).userData.wheel_motion_ratio=points.shock_motion_ratio;};
      damper(shaft(corner,'Damper-tube',low,joint,.024,mats.trim),'damper_body',low,joint);
      damper(shaft(corner,'Damper-shaft',alongShock(.49),high,.011,mats.silver),'damper_rod',alongShock(.49),high);
      const coil=[];
      const axis=new THREE.Vector3(...high).sub(new THREE.Vector3(...low)).normalize();
      const radial=new THREE.Vector3(axis.y,-axis.x,0);
      for(let j=0;j<=56;j++) {
        const t=j/56, angle=t*Math.PI*12;
        const p=new THREE.Vector3(...alongShock(.15+.66*t)).addScaledVector(radial,.036*Math.cos(angle));
        p.z+=.036*Math.sin(angle);coil.push(p.toArray());
      }
      damper(pipe(corner,'Coil-spring',coil,.0055,mats.satin),'spring',low,high);
    }
  }
  const rack=shaft(suspension,'Rack-crossbar',steering_hardpoints.fr.inner,steering_hardpoints.fl.inner,.017,mats.satin);
  rack.userData.native_motion='steering_rack';
  return assembly;
}
