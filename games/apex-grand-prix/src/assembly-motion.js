import * as THREE from '../vendor/three.module.js';

const TAU = Math.PI * 2;
const clamp = (value, min, max) => Math.max(min, Math.min(max, value));
const finite = (value, fallback = 0) => Number.isFinite(value) ? value : fallback;
const axes = { x: new THREE.Vector3(1, 0, 0), y: new THREE.Vector3(0, 1, 0), z: new THREE.Vector3(0, 0, 1) };
const rotation = new THREE.Quaternion(), direction = new THREE.Vector3(), linkStart = new THREE.Vector3(), linkEnd = new THREE.Vector3();

/** Cache immutable local anchors when hardware is built or installed, never during animation. */
export function prepareAssemblyMotion(assembly) {
  for (const node of assembly.userData.moving) {
    node.userData.motionRest ||= { position: node.position.clone(), quaternion: node.quaternion.clone(), scale: node.scale.clone() };
  }
  assembly.userData.cutaway = [];
  assembly.traverse(node => {
    if (!Number.isFinite(node.userData.cutawayOpacity)) return;
    node.userData.closedMaterial ||= { opacity: node.material.opacity, transparent: node.material.transparent,
      depthWrite: node.material.depthWrite, castShadow: node.castShadow };
    assembly.userData.cutaway.push(node);
  });
  assembly.userData.motionState ||= { phase: 0, gearPhase: 0, turboPhase: 0, clutchPhase: 0, differentialPhase: 0,
    wheelPhase: 0, rollerPhase: 0, fanPhase: 0, roadPhase: 0,
    gear: 1, throttle: 0, brake: 0, slip: 0, roadLoad: 0, speedKmh: 0, rpm: 0, advanced: false };
}

function spin(node, axis, angle) {
  rotation.setFromAxisAngle(axes[axis], angle);
  node.quaternion.copy(node.userData.motionRest.quaternion).premultiply(rotation);
}

function restore(node, explosion) {
  const data = node.userData, rest = data.motionRest;
  node.position.copy(data.rest || rest.position);
  if (data.explosion) node.position.addScaledVector(data.explosion, explosion);
  node.quaternion.copy(rest.quaternion);
  node.scale.copy(rest.scale);
}

function linkEndpoints(motion, a, b, travel) {
  linkStart.fromArray(a); linkEnd.fromArray(b); linkEnd.y -= travel;
  if (motion.inboard) { linkStart.y -= travel; linkStart.x += motion.side * travel * .35; }
  direction.copy(linkEnd).sub(linkStart);
}

function cutaway(assembly, working) {
  const changed = assembly.userData.working !== working;
  assembly.userData.working = working;
  const explosion = assembly.userData.explosion || 0;
  for (const node of assembly.userData.explodable) {
    if (Number.isFinite(node.userData.revealAt)) node.visible = working || explosion > node.userData.revealAt;
  }
  // Reapply after component replacement too. This changes materials, never installed geometry.
  for (const node of assembly.userData.cutaway) {
    const saved = node.userData.closedMaterial, material = node.material;
    const transparent = working || saved.transparent;
    if (changed || material.transparent !== transparent) material.needsUpdate = true;
    material.transparent = transparent;
    material.opacity = working ? node.userData.cutawayOpacity : saved.opacity;
    material.depthWrite = working ? false : saved.depthWrite;
    node.castShadow = working ? false : saved.castShadow;
  }
}

/**
 * Slowed schematic mechanism motion, not a physical RPM renderer. Full bench telemetry is
 * sampled only while running; a paused/reduced-motion frame restores the same cached pose.
 * All scratch objects and anchors are reused; no geometries or frame-local vectors are made.
 */
export function updateAssemblyMotion(assembly, telemetry = {}, dt = 0,
  { running = true, reducedMotion = false, working = false } = {}) {
  if (!assembly || assembly.userData.disposed) return;
  const data = assembly.userData, state = data.motionState;
  if (!state) return;
  cutaway(assembly, Boolean(working));
  telemetry ||= {};
  const step = clamp(finite(dt), 0, .05);
  if (running && !reducedMotion && step > 0) {
    state.rpm = clamp(finite(telemetry.rpm), 0, 24000);
    state.gear = clamp(Math.round(finite(telemetry.gear, 1)), 1, data.profile.transmission.gears);
    state.throttle = clamp(finite(telemetry.throttle), 0, 1);
    state.brake = clamp(finite(telemetry.brake), 0, 1);
    state.slip = clamp(finite(telemetry.slip), -2, 2);
    state.roadLoad = clamp(finite(telemetry.roadLoad), 0, 2);
    state.speedKmh = clamp(Math.abs(finite(telemetry.speedKmh)), 0, 450);
    const advance = step * (state.rpm > 0 ? clamp(state.rpm / 950, .7, 9) : 0);
    state.phase = (state.phase + advance) % (TAU * 2);
    state.gearPhase = (state.gearPhase + advance * (.38 + state.gear * .085)) % TAU;
    state.turboPhase = (state.turboPhase + advance * (1.4 + state.throttle)) % TAU;
    state.clutchPhase = (state.clutchPhase + advance * (1 - Math.abs(state.slip) * .12)) % TAU;
    state.differentialPhase = (state.differentialPhase + advance * .35) % TAU;
    const wheelAdvance = step * clamp(state.speedKmh / 18, 0, 9) * (1 + Math.abs(state.slip) * .15);
    state.wheelPhase = (state.wheelPhase + wheelAdvance) % TAU;
    state.rollerPhase = (state.rollerPhase + wheelAdvance * (data.wheelRadius || .34) / .135) % TAU;
    state.fanPhase = (state.fanPhase + step * (2 + clamp((finite(telemetry.coolant, 25) - 70) / 10, 0, 5))) % TAU;
    state.roadPhase = finite(telemetry.suspensionPhase, state.roadPhase + step * (2 + state.speedKmh / 40));
    state.advanced = true;
  }
  const explosion = data.explosion || 0;
  for (const node of data.moving) restore(node, explosion);
  if (!state.advanced) return;
  for (const node of data.moving) {
    const motion = node.userData, phase = state.phase + (motion.phase || 0);
    switch (motion.motion) {
      case 'shaft': spin(node, motion.axis || 'z', phase * (motion.ratio ?? 1)); break;
      case 'fan': spin(node, 'z', state.fanPhase); break;
      case 'turbo': spin(node, 'z', state.turboPhase); break;
      case 'piston': {
        const lateral = Math.sin(phase) * .055;
        node.position.y += Math.cos(phase) * .055 + Math.sqrt(.23 ** 2 - lateral ** 2) - .23;
        break;
      }
      case 'connectingRod': {
        const lateral = -Math.sin(state.phase + (motion.phase || 0)) * .055;
        const height = Math.sqrt(.23 ** 2 - lateral ** 2);
        node.position.set(lateral / 2, -.02 - height / 2, motion.motionRest.position.z);
        spin(node, 'z', Math.asin(lateral / .23));
        break;
      }
      case 'valve': node.position.y -= Math.max(0, Math.sin(phase * .5)) * .035; break;
      case 'throttle': spin(node, 'y', state.throttle * Math.PI * .47); break;
      case 'gearshaft':
        spin(node, 'z', motion.direction < 0 ? -state.phase : state.gearPhase);
        break;
      case 'clutch': spin(node, 'z', -state.clutchPhase); break;
      case 'differential': spin(node, 'x', state.differentialPhase); break;
      case 'engagement': node.position.z += (state.gear - (data.profile.transmission.gears + 1) / 2) * .17; break;
      case 'selector': spin(node, 'z', (state.gear - 1) * .45); break;
      case 'suspension': {
        const front = node.parent.name === 'front-suspension';
        const offset = Math.sin(state.roadPhase + (motion.phase || 0) + (front ? 0 : .7)) * .065 * state.roadLoad
          - state.brake * (front ? .018 : -.012);
        node.position.y += offset;
        motion.travel = offset;
        break;
      }
      case 'link': {
        const travel = node.parent.userData.travel || 0, a = motion.linkStart, b = motion.linkEnd;
        linkEndpoints(motion, a, b, travel);
        const length = direction.length();
        node.quaternion.setFromUnitVectors(axes.y, direction.multiplyScalar(1 / Math.max(.001, length)));
        node.scale.y = motion.motionRest.scale.y * (motion.linkRigid ? 1 : length / motion.linkLength);
        if (motion.linkAtStart) node.position.copy(linkStart);
        else if (motion.linkRigid) node.position.copy(linkStart).addScaledVector(direction, motion.linkLength / 2);
        else node.position.copy(linkStart).add(linkEnd).multiplyScalar(.5);
        break;
      }
      case 'damperRod': {
        const travel = node.parent.userData.travel || 0, a = motion.damperLower, b = motion.damperUpper;
        linkEndpoints(motion, a, b, travel);
        const length = direction.length(), exposed = Math.max(.01, length - motion.damperInsertion);
        direction.multiplyScalar(1 / Math.max(.001, length));
        node.quaternion.setFromUnitVectors(axes.y, direction);
        node.scale.y = exposed / motion.linkLength;
        const midpoint = motion.damperInsertion + exposed / 2;
        node.position.copy(linkStart).addScaledVector(direction, midpoint);
        break;
      }
      case 'fixedMount': node.position.y -= node.parent.userData.travel || 0; break;
      case 'rocker': {
        const travel = node.parent.userData.travel || 0;
        node.position.y -= travel;
        spin(node, 'z', travel * motion.side * 3);
        break;
      }
      case 'axleBeam': {
        const left = motion.leftCorner.userData.travel || 0, right = motion.rightCorner.userData.travel || 0;
        node.position.y += (left + right) / 2;
        spin(node, 'z', Math.atan2(right - left, motion.track));
        break;
      }
      case 'bellows': {
        const travel = node.parent.userData.travel || 0;
        node.scale.y *= 1 - travel / .5;
        node.position.y -= travel * .5;
        break;
      }
      case 'bellowsFold': node.position.y -= (node.parent.userData.travel || 0) * (motion.motionRest.position.y - .18) / .30; break;
      case 'steering':
        if (motion.front) spin(node, 'y', Math.sin(state.roadPhase * .35) * (.06 + Math.abs(state.slip) * .08) * Math.min(1, state.speedKmh / 8));
        break;
      case 'wheel': spin(node, 'x', state.wheelPhase); break;
      case 'dynoRoller': spin(node, 'x', -state.rollerPhase); break;
      case 'dynoBody': spin(node, 'z', Math.sin(state.phase * 2) * Math.min(1, state.rpm / 6000) * state.throttle * .0015); break;
      case 'brake': node.position.x += motion.side * state.brake * (motion.stroke ?? .012); break;
      case 'rack': node.position.x += Math.sin(state.roadPhase * .35) * .025 * Math.min(1, state.speedKmh / 8); break;
    }
  }
}
