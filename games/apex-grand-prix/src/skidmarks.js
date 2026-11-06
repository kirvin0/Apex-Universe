import * as THREE from '../vendor/three.module.js';
import { skidTexture } from './textures.js';
import { tyreSlipLevels } from './tyres.js';

/** A fixed-size, one-draw ribbon pool. Old rubber survives until overwritten or a race restarts. */
export class SkidMarks {
  constructor(track, capacity) {
    this.track = track;this.capacity = capacity;this.cursor = 0;this.count = 0;
    this.trails = new WeakMap();this.surface = {};this.dirty = false;
    this.firstChanged = capacity;this.lastChanged = 0;
    this.geometry = new THREE.BufferGeometry();
    this.positions = new THREE.BufferAttribute(new Float32Array(capacity * 12), 3).setUsage(THREE.DynamicDrawUsage);
    this.colors = new THREE.BufferAttribute(new Float32Array(capacity * 16), 4).setUsage(THREE.DynamicDrawUsage);
    this.geometry.setAttribute('position', this.positions);this.geometry.setAttribute('color', this.colors);
    const uvs = new Float32Array(capacity * 8), indices = new Uint16Array(capacity * 6);
    for (let i = 0; i < capacity; i++) {
      uvs.set([0, 0, 1, 0, 0, 1, 1, 1], i * 8);
      const v = i * 4;indices.set([v, v + 2, v + 1, v + 1, v + 2, v + 3], i * 6);
    }
    this.geometry.setAttribute('uv', new THREE.BufferAttribute(uvs, 2));this.geometry.setIndex(new THREE.BufferAttribute(indices, 1));
    this.geometry.setDrawRange(0, 0);
    this.material = new THREE.MeshBasicMaterial({
      map: skidTexture(), vertexColors: true, transparent: true, opacity: .88,
      depthWrite: false, side: THREE.DoubleSide, forceSinglePass: true, toneMapped: false,
      polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2,
    });
    this.mesh = new THREE.Mesh(this.geometry, this.material);
    this.mesh.name = 'persistent-tyre-ribbons';this.mesh.frustumCulled = false;this.mesh.renderOrder = 2;
    this.mesh.onAfterRender = () => { this.firstChanged = this.capacity;this.lastChanged = 0; };
  }

  clear() {
    this.cursor = this.count = 0;this.geometry.setDrawRange(0, 0);this.trails = new WeakMap();
    this.firstChanged = this.capacity;this.lastChanged = 0;this.dirty = false;
    this.positions.clearUpdateRanges();this.colors.clearUpdateRanges();
  }

  roadHeight(x, z, hint) {
    const s = this.track.project(x, z, hint, this.surface);
    return s.y + .02 + this.track.crown * Math.max(0, 1 - (s.lateral / this.track.halfWidth) ** 2) + .012;
  }

  updateCar(car) {
    let state = this.trails.get(car);
    if (!state) {
      state = { levels: {}, wheels: Array.from({ length: 4 }, () => ({ active: false })) };
      this.trails.set(car, state);
    }
    tyreSlipLevels(car, state.levels);
    const wheels = car.mesh?.userData.wheels;
    if (!wheels) return;
    for (let i = 0; i < wheels.length; i++) {
      const wheel = wheels[i].userData, trail = state.wheels[i];
      if (!trail) continue;
      const strength = wheel.front ? state.levels.front : state.levels.rear;
      if (strength < .14) { trail.active = false;continue; }
      const x = car.pos.x - car.right.x * wheel.hx + car.forward.x * wheel.hz;
      const z = car.pos.z - car.right.z * wheel.hx + car.forward.z * wheel.hz;
      const surface = this.track.project(x, z, car.surface.index, this.surface);
      // The wheel, not merely the car centre, has to touch asphalt. Never paint grass or kerbs.
      if (Math.abs(surface.lateral) > this.track.halfWidth - .18) { trail.active = false;continue; }
      const intensity = .22 + .58 * strength;
      if (!trail.active) {
        trail.active = true;trail.x = x;trail.z = z;trail.intensity = .03;trail.joined = false;
        continue;
      }
      const dx = x - trail.x, dz = z - trail.z, distance = Math.hypot(dx, dz);
      if (distance < .65) continue;
      // Reset/teleport/network correction must not draw a stripe across the circuit.
      if (distance > 4) { trail.active = false;continue; }
      const halfWidth = (wheel.front ? .25 : .29) * (car.spec.body.W / 1.9) * .5;
      const sx = -dz / distance * halfWidth, sz = dx / distance * halfWidth;
      const leftX = x + sx, leftZ = z + sz, rightX = x - sx, rightZ = z - sz;
      const leftY = this.roadHeight(leftX, leftZ, surface.index);
      const rightY = this.roadHeight(rightX, rightZ, surface.index);
      const offset = this.cursor * 12, colour = this.cursor * 16;
      const p = this.positions.array, c = this.colors.array;
      if (trail.joined) {
        p[offset] = trail.lx;p[offset + 1] = trail.ly;p[offset + 2] = trail.lz;
        p[offset + 3] = trail.rx;p[offset + 4] = trail.ry;p[offset + 5] = trail.rz;
      } else {
        p[offset] = trail.x + sx;p[offset + 1] = this.roadHeight(trail.x + sx, trail.z + sz, surface.index);p[offset + 2] = trail.z + sz;
        p[offset + 3] = trail.x - sx;p[offset + 4] = this.roadHeight(trail.x - sx, trail.z - sz, surface.index);p[offset + 5] = trail.z - sz;
      }
      p[offset + 6] = leftX;p[offset + 7] = leftY;p[offset + 8] = leftZ;
      p[offset + 9] = rightX;p[offset + 10] = rightY;p[offset + 11] = rightZ;
      for (let vertex = 0; vertex < 4; vertex++) {
        const at = colour + vertex * 4;c[at] = .025;c[at + 1] = .023;c[at + 2] = .021;
        c[at + 3] = vertex < 2 ? trail.intensity : intensity;
      }
      this.firstChanged = Math.min(this.firstChanged, this.cursor);
      this.lastChanged = Math.max(this.lastChanged, this.cursor + 1);this.dirty = true;
      this.cursor = (this.cursor + 1) % this.capacity;this.count = Math.min(this.count + 1, this.capacity);
      trail.x = x;trail.z = z;trail.intensity = intensity;trail.joined = true;
      trail.lx = leftX;trail.ly = leftY;trail.lz = leftZ;trail.rx = rightX;trail.ry = rightY;trail.rz = rightZ;
    }
  }

  flush() {
    if (!this.dirty) return;
    // Merge updates until a render consumes them, including a hidden online host: never let a
    // per-segment upload-range list grow while the browser is not drawing frames.
    this.positions.clearUpdateRanges();this.colors.clearUpdateRanges();
    this.positions.addUpdateRange(this.firstChanged * 12, (this.lastChanged - this.firstChanged) * 12);
    this.colors.addUpdateRange(this.firstChanged * 16, (this.lastChanged - this.firstChanged) * 16);
    this.positions.needsUpdate = this.colors.needsUpdate = true;
    this.geometry.setDrawRange(0, this.count * 6);this.dirty = false;
  }

  dispose() {
    this.mesh.removeFromParent();this.geometry.dispose();this.material.map.dispose();this.material.dispose();
  }
}
