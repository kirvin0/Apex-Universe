import * as THREE from '../vendor/three.module.js';
import { bodyTopY } from './cars.js';
import { clamp, lerp, wrapAngle } from './utils.js';

export const CAMERA_MODES = [
  { id: 'chase', label: 'Сзади (3-й вид)', hint: 'Классическая камера за машиной' },
  { id: 'cockpit', label: 'Кокпит (1-й вид)', hint: 'Из-за руля, видна приборная панель' },
  { id: 'hood', label: 'Капот (1-й вид)', hint: 'Высокая камера над капотом' },
  { id: 'tv', label: 'ТВ-камера', hint: 'Стационарная камера у трассы' },
];

const lookAt = new THREE.Vector3();
const eye = new THREE.Vector3();
const upVec = new THREE.Vector3();
const localPose = new THREE.Euler(0, 0, 0, 'YXZ');
const localEye = new THREE.Vector3();
const localForward = new THREE.Vector3();
const localUp = new THREE.Vector3();

export class CameraRig {
  constructor(camera) {
    this.cam = camera;
    this.mode = 'chase';
    this.pos = new THREE.Vector3(0, 6, -12);
    this.target = new THREE.Vector3();
    this.smoothTarget = new THREE.Vector3();
    this.shake = 0;
    this.roll = 0;
    this.fov = 64;
    this.tvAnchor = new THREE.Vector3();
    this.tvIndex = -1;
    this.initialised = false;
    this.lookYaw = 0;
    this.lookPitch = 0;
    this.lookTargetYaw = 0;
    this.lookTargetPitch = 0;
    this.lookDrag = null;
  }

  bindMouseLook(canvas, isActive) {
    this.unbindMouseLook?.();
    this.lookCanvas = canvas;
    this.lookIsActive = isActive;
    const events = [];
    const listen = (node, type, fn) => {
      node.addEventListener(type, fn);
      events.push(() => node.removeEventListener(type, fn));
    };
    listen(canvas, 'pointerdown', event => {
      if (event.pointerType !== 'mouse' || event.button !== 2 || !isActive()) return;
      event.preventDefault();
      this.endMouseLook();
      this.lookTargetYaw = this.lookYaw;
      this.lookTargetPitch = this.lookPitch;
      this.lookDrag = { id: event.pointerId, x: event.clientX, y: event.clientY, cursor: canvas.style.cursor };
      canvas.style.cursor = 'grabbing';
      try { canvas.setPointerCapture(event.pointerId); } catch { /* Window release remains available. */ }
    });
    listen(canvas, 'pointermove', event => {
      const drag = this.lookDrag;
      if (!drag || event.pointerId !== drag.id) return;
      if (!isActive()) { this.resetLook(); return; }
      if (!(event.buttons & 2)) { this.endMouseLook(); return; }
      this.lookTargetYaw += (event.clientX - drag.x) * 0.004;
      this.lookTargetPitch = clamp(this.lookTargetPitch - (event.clientY - drag.y) * 0.0035, -0.7, 1);
      drag.x = event.clientX;
      drag.y = event.clientY;
      event.preventDefault();
    });
    listen(window, 'pointerup', event => {
      if (this.lookDrag?.id === event.pointerId && !(event.buttons & 2)) this.endMouseLook();
    });
    listen(canvas, 'lostpointercapture', event => {
      if (this.lookDrag?.id === event.pointerId) this.endMouseLook();
    });
    listen(window, 'pointercancel', () => this.resetLook());
    listen(window, 'blur', () => this.resetLook());
    listen(document, 'visibilitychange', () => { if (document.hidden) this.resetLook(); });
    listen(canvas, 'contextmenu', event => { if (isActive()) event.preventDefault(); });
    this.unbindMouseLook = () => {
      this.resetLook();
      events.forEach(remove => remove());
      this.lookIsActive = null;
      this.lookCanvas = null;
    };
  }

  endMouseLook(immediate = false) {
    const drag = this.lookDrag;
    this.lookDrag = null;
    if (drag && this.lookCanvas) {
      this.lookCanvas.style.cursor = drag.cursor;
      if (this.lookCanvas.hasPointerCapture(drag.id)) this.lookCanvas.releasePointerCapture(drag.id);
    }
    // Recenter by the shortest turn even after orbiting the car several times.
    this.lookTargetYaw = immediate ? 0 : Math.round(this.lookYaw / (Math.PI * 2)) * Math.PI * 2;
    this.lookTargetPitch = 0;
    if (immediate) this.lookYaw = this.lookPitch = 0;
  }

  resetLook() {
    this.endMouseLook(true);
  }

  updateMouseLook(dt) {
    if (this.lookDrag && !this.lookIsActive?.()) this.resetLook();
    const k = 1 - Math.exp(-(this.lookDrag ? 24 : 8) * dt);
    this.lookYaw = lerp(this.lookYaw, this.lookTargetYaw, k);
    this.lookPitch = lerp(this.lookPitch, this.lookTargetPitch, k);
    if (!this.lookDrag && Math.abs(this.lookYaw - this.lookTargetYaw) < 0.0001 && Math.abs(this.lookPitch) < 0.0001) {
      this.lookYaw = this.lookTargetYaw = this.lookPitch = 0;
    }
  }

  setMode(id) {
    if (!CAMERA_MODES.some((m) => m.id === id)) return this.mode;
    this.resetLook();
    this.mode = id;
    this.initialised = false;
    this.tvIndex = -1;
    return this.mode;
  }

  syncCockpitOcclusion(car) {
    const showCabinShell = this.mode !== 'cockpit';
    const data = car?.mesh?.userData;
    if (!data) return;
    const cockpit = !showCabinShell;
    if (data.fullSkinLayer && data.fullSkinLayer.visible !== showCabinShell) {
      data.fullSkinLayer.visible = showCabinShell;
    }
    // The procedural A-pillars are solid bars built for the exterior silhouette. At seat distance
    // they expand across the windscreen and block the racing line, so keep the cabin's frame cues
    // in chase view and clear them from the driver's view. The windscreen pane itself remains.
    if (data.pillars && data.pillars.visible !== showCabinShell) {
      // Even the slim inner pillars stretch across a wide cockpit view from this close seat point.
      // Keep them on the exterior silhouette; the inner pane remains as the windshield cue.
      data.pillars.visible = showCabinShell;
    }
    if (data.headerRail && data.headerRail.visible !== showCabinShell) {
      data.headerRail.visible = showCabinShell;
    }
    if (data.cockpitMirror && data.cockpitMirror.visible !== showCabinShell) {
      // The mirror has no live rear-view image. Hide it with its roof-mounted support in first
      // person, where it otherwise floats across the sky after the headliner is removed.
      data.cockpitMirror.visible = showCabinShell;
    }
    if (data.cockpitSkinLayer && data.cockpitSkinLayer.visible !== cockpit) {
      data.cockpitSkinLayer.visible = cockpit;
    }
    if (data.driver && !data.driver.visible) data.driver.visible = true;
    if (data.driverBody && data.driverBody.visible !== showCabinShell) {
      data.driverBody.visible = showCabinShell;
    }
    if (data.driverArms && data.driverArms.visible !== showCabinShell) {
      data.driverArms.visible = showCabinShell;
    }
    if (data.driverHands && !data.driverHands.visible) data.driverHands.visible = true;
    if (data.exteriorMirrors) {
      for (const mirror of data.exteriorMirrors) {
        if (mirror.visible !== showCabinShell) mirror.visible = showCabinShell;
      }
    }
    if (data.headliner && data.headliner.visible !== showCabinShell) {
      data.headliner.visible = showCabinShell;
    }
    const showRoof = showCabinShell || data.cockpitLayout?.keepRoof === true;
    if (data.roofPanel && data.roofPanel.visible !== showRoof) {
      data.roofPanel.visible = showRoof;
    }
    // Keep the faint inner windscreen in the seat view. Hiding the complete greenhouse removed
    // every glass cue, while drawing the exterior canopy from inside doubled the tint. Split the
    // pane layers so cockpit keeps only forward glass and chase views retain the full greenhouse.
    const glazing = data.greenhouse?.userData;
    if (data.greenhouse) data.greenhouse.visible = true;
    if (glazing?.exteriorCanopy) glazing.exteriorCanopy.visible = showCabinShell;
    if (glazing?.frontGlass) glazing.frontGlass.visible = true;
    if (glazing?.sideGlass) glazing.sideGlass.visible = showCabinShell;
  }

  cycle(dir = 1) {
    const i = CAMERA_MODES.findIndex((m) => m.id === this.mode);
    const next = CAMERA_MODES[(i + dir + CAMERA_MODES.length) % CAMERA_MODES.length];
    return this.setMode(next.id);
  }

  get label() {
    return CAMERA_MODES.find((m) => m.id === this.mode)?.label || '';
  }

  addShake(amount) {
    this.shake = Math.min(1.4, this.shake + amount);
  }

  update(dt, car, track, race) {
    this.updateMouseLook(dt);
    const speed = car.speed;
    const f = car.forward;
    this.syncCockpitOcclusion(car);
    let desiredFov = 64;
    let localOffset = null;

    if (this.mode === 'cockpit' || this.mode === 'hood') {
      const b = car.spec.body;
      // These offsets are in shell space. shellLift is applied once after its pitch and roll, just
      // as the cabin mesh is transformed under the car's sprung body.
      const datum = bodyTopY(b);
      const sit = b.H * 0.42 + 0.06;
      const layout = car.mesh?.userData.cockpitLayout;
      const seat = layout?.eye || car.mesh?.userData.eye;
      localOffset = this.mode === 'cockpit'
        // the eye is read off the interior that was built around it, so the wheel, the dash and
        // the windscreen are where the driver is actually looking at rather than near them
        ? (seat ? { x: seat.x, y: seat.y, z: seat.z }
          : { x: b.W * 0.2, y: datum + sit, z: -b.L * 0.14 })
        : (layout?.hood || { x: 0, y: datum + sit * 0.6, z: b.L * 0.34 });
      if (this.mode === 'cockpit') {
        // Model-specific eye relief keeps the driver between the seat and the steering column.
        localOffset.z -= car.mesh?.userData.cockpitLayout?.eyeRelief ?? 0.18;
      }
      /* Keep desktop framing wide enough to see the windscreen without fisheye stretch. Landscape
         phones get a little more horizontal room so the wheel and nose leave more of the display
         open for the racing line; portrait projection is still bounded by the FOV clamp below. */
      const across = this.cam.aspect > 2 ? 112 : 106;
      desiredFov = (360 / Math.PI) * Math.atan(
        Math.tan((across * Math.PI) / 360) / Math.max(0.75, this.cam.aspect)
      ) + speed * 0.09;
    }

    if (localOffset) {
      // local +X is the car's LEFT, so a seat offset of +x sits at -right, not +right: getting this
      // sign wrong parks the driver in the passenger footwell, with the wheel off out of frame
      const r = car.right;
      // The interior, roof, dash and camera all inherit the shell's spring pitch/roll. Previously
      // only the dashboard moved and the eye stayed in the unrotated chassis frame, so braking and
      // impacts pushed the windscreen through the camera and made it appear to sink into the car.
      localPose.set(car.viewPitch, 0, -car.viewLean, 'YXZ');
      localEye.set(localOffset.x, localOffset.y, localOffset.z).applyEuler(localPose);
      eye.copy(car.pos)
        .addScaledVector(f, localEye.z)
        .addScaledVector(r, -localEye.x);
      eye.y += car.shellLift + localEye.y;
      this.pos.copy(eye);
      this.cam.position.copy(eye);
      const ahead = clamp(7 + speed * 0.4, 7, 30);
      // Aim through the body-attached windscreen without amplifying a small pitch over the long
      // look-ahead distance. The same transform is used for the eye, so close interior geometry
      // cannot slide across the lens during acceleration or braking.
      localForward.set(0, 0, 1).applyEuler(localPose);
      lookAt.copy(eye)
        .addScaledVector(f, localForward.z * ahead)
        .addScaledVector(r, -localForward.x * ahead);
      lookAt.y += localForward.y * ahead;
      if (this.mode === 'cockpit') {
        // Authored layouts specify a natural sightline. Preserve the legacy framing only for
        // cars without one; looking up is not a substitute for correct seat/column geometry.
        const viewPitch = car.mesh?.userData.cockpitLayout?.lookPitch;
        lookAt.y += viewPitch === undefined ? clamp(ahead * 0.065, 0.45, 1.8) : ahead * viewPitch;
      }
      localUp.set(0, 1, 0).applyEuler(localPose);
      upVec.set(0, localUp.y, 0)
        .addScaledVector(f, localUp.z)
        .addScaledVector(r, -localUp.x)
        .normalize();
      this.roll = car.viewLean;
      this.cam.up.copy(upVec);
      this.cam.lookAt(lookAt);
      this.smoothTarget.copy(lookAt);
    } else if (this.mode === 'tv') {
      const i = car.surface.index;
      if (this.tvIndex < 0 || Math.abs(i - this.tvIndex) > 260) {
        this.tvIndex = (i + 90) % track.n;
      }
      const side = track.rz[this.tvIndex] > 0 ? 1 : -1;
      const off = 22 * side;
      const tvY = track.py[this.tvIndex] + 5.5;
      this.tvAnchor.set(
        track.px[this.tvIndex] + track.rx[this.tvIndex] * off,
        tvY,
        track.pz[this.tvIndex] + track.rz[this.tvIndex] * off
      );
      this.pos.lerp(this.tvAnchor, 1 - Math.exp(-1.4 * dt));
      this.cam.position.copy(this.pos);
      lookAt.set(car.pos.x, car.pos.y + 1, car.pos.z);
      this.cam.up.set(0, 1, 0);
      this.cam.lookAt(lookAt);
      desiredFov = 38;
    } else {
      // third-person chase
      // Keep the entire car and the next section of road in frame. The very close previous camera
      // made the rear body fill much of the view at the grid and hid the corner entry; portrait
      // screens need a little more room because the horizontal FOV is narrower there.
      const portrait = this.cam.aspect < 0.9;
      const dist = (portrait ? 8.1 : 6.8) + speed * (portrait ? 0.05 : 0.045)
        + (car.mesh?.userData.cockpitLayout?.chaseOffset ?? 0);
      const height = (portrait ? 2.65 : 2.25) + speed * 0.009;
      const yaw = this.lookYaw;
      const orbitAmount = clamp(Math.abs(wrapAngle(yaw)) * 1.2 + Math.abs(this.lookPitch) * 0.6, 0, 1);
      let orbitDist = dist;
      let orbitHeight = height;
      if (orbitAmount > 0) {
        const radius = Math.hypot(dist, height - 1.35);
        const elevation = clamp(Math.atan2(height - 1.35, dist) + this.lookPitch, 0.04, 1.22);
        orbitDist = Math.cos(elevation) * radius;
        orbitHeight = 1.35 + Math.sin(elevation) * radius;
      }
      const cosYaw = Math.cos(yaw), sinYaw = Math.sin(yaw);
      const bx = car.pos.x - (f.x * cosYaw + car.right.x * sinYaw) * orbitDist;
      const bz = car.pos.z - (f.z * cosYaw + car.right.z * sinYaw) * orbitDist;
      const ground = track.heightAt(track.project(bx, bz, car.surface.index).s) + 1.15;
      const ty = Math.max(car.pos.y + orbitHeight, ground);
      const k = this.initialised ? 1 - Math.exp(-(7 + speed * 0.22) * dt) : 1;
      this.pos.x = lerp(this.pos.x, bx, k);
      this.pos.z = lerp(this.pos.z, bz, k);
      this.pos.y = lerp(this.pos.y, ty, k);
      this.cam.position.copy(this.pos);
      const ahead = clamp((portrait ? 7.6 : 7.2) + speed * 0.26, portrait ? 7.6 : 7.2, 21.5) * (1 - orbitAmount);
      lookAt.set(car.pos.x + f.x * ahead, car.pos.y + 1.35 - clamp(speed * 0.004, 0, 0.35), car.pos.z + f.z * ahead);
      this.smoothTarget.lerp(lookAt, k);
      const tilt = clamp(-car.slip, -0.35, 0.35) * 0.42 * (1 - orbitAmount);
      this.roll = lerp(this.roll, tilt, 1 - Math.exp(-6 * dt));
      // roll about the car's own forward axis, not world X: the tilt has to read the same
      // whichever way the car happens to be pointing
      upVec.set(0, Math.cos(this.roll), 0).addScaledVector(car.right, -Math.sin(this.roll));
      this.cam.up.copy(upVec);
      this.cam.lookAt(this.smoothTarget);
      this.cam.up.set(0, 1, 0);
      desiredFov = 60 + clamp(speed * 0.22, 0, 14);
      this.initialised = true;
    }

    // First-person look rotates at the driver's eye; it never moves the lens into the cabin mesh.
    // TV view keeps its trackside anchor while allowing the same right-button glance.
    if (this.mode !== 'chase') {
      this.cam.rotateY(-this.lookYaw);
      this.cam.rotateX(this.lookPitch);
    }

    // in first person the wheel rim and dashboard sit 30-60 cm from the lens
    const wantNear = localOffset ? 0.08 : 0.22;
    if (Math.abs(this.cam.near - wantNear) > 1e-3) {
      this.cam.near = wantNear;
      this.cam.updateProjectionMatrix();
    }

    /* Both jitters below move the lens by a distance, so how violent they look depends entirely on
       how far the nearest thing in frame is. Three centimetres is nothing from eight metres behind
       the car; the same three centimetres is sixty pixels of strobe when the steering wheel sits
       half a metre from the glass. Scale by the distance to the subject and a bump reads the same
       from every camera instead of throwing the cockpit around. */
    const jitter = localOffset ? 0.035 : 1;

    if (this.shake > 0.001) {
      this.shake *= Math.exp(-7 * dt);
      const s = this.shake * 0.34 * jitter;
      this.cam.position.x += (Math.random() - 0.5) * s;
      this.cam.position.y += (Math.random() - 0.5) * s;
      this.cam.position.z += (Math.random() - 0.5) * s;
    }

    const offTrackRumble = car.offTrack > 0.1
      ? Math.min(0.06, car.speed * 0.0016 * car.offTrack) * jitter
      : 0;
    if (offTrackRumble) {
      this.cam.position.y += (Math.random() - 0.5) * offTrackRumble;
    }

    const targetFov = clamp(desiredFov, 40, 104);
    if (Math.abs(this.cam.fov - targetFov) > 0.05) {
      this.cam.fov = lerp(this.cam.fov, targetFov, 1 - Math.exp(-4 * dt));
      this.cam.updateProjectionMatrix();
    }
    this.fov = this.cam.fov;
  }
}
