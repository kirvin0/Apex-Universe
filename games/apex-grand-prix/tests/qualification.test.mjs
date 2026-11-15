const noop=()=>{}, grad={addColorStop:noop}; const context=new Proxy({createImageData(w,h){return{data:new Uint8ClampedArray(w*h*4)}},getImageData(w,h){return{data:new Uint8ClampedArray(w*h*4)}},createLinearGradient:()=>grad,createRadialGradient:()=>grad},{get:(t,k)=>k in t?t[k]:noop,set:(t,k,v)=>(t[k]=v,true)});globalThis.document={createElement:()=>({width:256,height:256,getContext:()=>context})};
const THREE = await import('../vendor/three.module.js');
const { TrackData } = await import('../src/track.js');
const { CAR_SPECS } = await import('../src/cars.js');
const { AIDriver } = await import('../src/ai.js');
const { Vehicle } = await import('../src/vehicle.js');
const { tangentToYaw } = await import('../src/utils.js');

const {createElectricState}=await import('../src/electric-drive.js');
const {factorySetup,drivetrain}=await import('../src/tuning.js');
const {createThermalState}=await import('../src/engineering.js');
const dt = 1 / 60;
let track = new TrackData();

function createVehicle(spec) {
  const v = Object.create(Vehicle.prototype);
  Object.assign(v, {
    spec, phys: { ...spec.phys }, track, setup:factorySetup(spec),powertrain:drivetrain(spec),tyreTemp:[65,65],tyreWear:[0,0],contact:[1,1],lastRoadY:0,roadVelocity:0,
    thermal:createThermalState(spec),thermalInput:{rpmFraction:0,throttle:0,speedKmh:0,brake:0,slip:0,roadLoad:0,ambient:25},
    electric: spec.batteryKwh ? createElectricState(spec.batteryKwh) : null,
    pos: new THREE.Vector3(), forward: new THREE.Vector3(), right: new THREE.Vector3(),
    yaw: 0, vx: 0, vz: 0, omega: 0, steer: 0, steerInput: 0,
    throttle: 0, brake: 0, handbrake: false, reverse: false,
    pitch: 0, roll: 0, gPitch: 0, gRoll: 0, bodyDrop: 0, shellLift: 0,
    rpm: 0.1, gear: 1, gearSel: 1, manual: false, shiftFlash: 0,
    powerCut: 1, revFrac: 0, overRev: false, lugging: false,
    slip: 0, driftState: 0, drifting: 0, discGlow: 0, impact: 0,
    surface: { index: 0, s: 0, lateral: 0, y: 0 }, offTrack: 0,
    lastLatAccel: 0, engineLoad: 0, meshDirty: true,
    wheelSurface: {}, frontForce: [0, 0], rearForce: [0, 0],
    tyreContext: { mu: 0, aero: 0, kf: 16, kr: 0, sf: 1.4, sr: 1.32,
      kapP: 0.12, relaxF: 0.75, relaxR: 0.95, yawDamp: 0.35,
      drive: 0, brake: 0, coast: 0, lock: 0, reverse: false },
    lf: spec.phys.wb * (0.52 - 0.1 * spec.phys.drift),
    lr: spec.phys.wb * (0.48 + 0.1 * spec.phys.drift),
    state: { vLong: 0, vLat: 0, omega: 0 },
    aLong: 0, slipRear: 0, kapF: 0, kapR: 0, afRel: 0, arRel: 0,
    progress: 0,
  });
  const start = track.at(1);
  const lateral = track.lineOffset[0];
  v.pos.set(start.x + start.rx * lateral, start.y, start.z + start.rz * lateral);
  v.surface = track.project(v.pos.x, v.pos.z, null, v.surface);
  v.yaw = tangentToYaw(start.tx, start.tz);
  v.refreshFrames();
  return v;
}

function run(spec, tier, seed) {
  const v = createVehicle(spec);
  const ai = new AIDriver(v, track, { tier, seed });
  ai.strictLimits=true;ai.buildSpeedProfile();
  const laps = [];
  let now = 0;
  let distance = 0;
  let maxOffTrack = 0;
  let offTrackSeconds = 0;
  let excursion = null;
  const excursions = [];
  let maxSpeed = 0;
  let driftSeconds = 0;let invalid=false,validLaps=0;
  for (let frame = 0; frame < 60 * 480; frame++) {
    now += dt;
    const input = ai.update(dt, [v], { state: 'racing', lightsOut: true, clock: now, playerProgress: v.progress });
    v.update(dt, input);
    const tangent = track.at(v.surface.s);
    const along = v.vx * tangent.tx + v.vz * tangent.tz;
    distance += along * dt;
    v.progress = distance;
    if(v.offTrack>.15)invalid=true;
    maxOffTrack = Math.max(maxOffTrack, v.offTrack);
    if (v.offTrack > 0.05) {
      offTrackSeconds += dt;
      if (!excursion) excursion = { start: now, s: v.surface.s, max: 0 };
      excursion.max = Math.max(excursion.max, v.offTrack);
    } else if (excursion) {
      excursions.push({ fromS: +excursion.s.toFixed(0), seconds: +(now - excursion.start).toFixed(2), peak: +excursion.max.toFixed(2) });
      excursion = null;
    }
    maxSpeed = Math.max(maxSpeed, v.speed);
    if (v.drifting > 0.5 && v.speed > 10) driftSeconds += dt;
    while (distance >= track.length * laps.length){if(laps.length>0&&!invalid)validLaps++;invalid=false;laps.push(now);}
    if (laps.length >= 4) break;
  }
  if (excursion) excursions.push({ fromS: +excursion.s.toFixed(0), seconds: +(now - excursion.start).toFixed(2), peak: +excursion.max.toFixed(2) });
  return { car: spec.id, tier, lapTimes: laps.slice(1).map((t, i) => +(t - laps[i]).toFixed(2)),
    maxSpeedKmh: +(maxSpeed * 3.6).toFixed(1), maxOffTrack: +maxOffTrack.toFixed(3), offTrackSeconds: +offTrackSeconds.toFixed(1), driftSeconds: +driftSeconds.toFixed(1),
    excursions: excursions.filter((e) => e.seconds > 0.35).slice(0, 6), validLaps, completion: laps.length >= 4 };
}

let failed=[];for(const id of ['apex-park','sierra-alta','port-aurora']) {track=new TrackData((await import('../src/track.js')).trackById(id));for(const spec of CAR_SPECS){const result=run(spec,'insane',3);if(!result.completion||!result.validLaps)failed.push({track:id,...result});}}console.log(JSON.stringify({matrix:30,failed}));if(failed.length)process.exitCode=1;
