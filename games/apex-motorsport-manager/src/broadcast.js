import * as THREE from '../vendor/three.module.js';
import {buildCarModel} from './grand-prix/cars.js';
import {setArtQuality} from './grand-prix/carart.js';
import {batchStaticModel, disposeObjectResources} from './viewer-model.js';
import {participantColour, presentedRacePoses, raceSceneKey, selectFocusIndex} from './viewer-motion.js';
import {createCircuitContext} from './viewer-world.js';

let renderer, scene, camera, cars = [], sceneKey = '', cameraKey = '', previousFrame = 0;
const lookTarget = new THREE.Vector3(), desiredPosition = new THREE.Vector3(), desiredLook = new THREE.Vector3();

export function ownsCanvas(canvas) {
  return !!renderer && renderer.domElement === canvas;
}

export function dispose3d() {
  disposeObjectResources(scene);
  renderer?.dispose();
  renderer = scene = camera = null;
  cars = []; sceneKey = cameraKey = ''; previousFrame = 0;
}

/** Actual last WebGL submission counters for local review; no estimated FPS or simulation state. */
export function get3dStats() {
  if (!renderer) return null;
  return {
    drawCalls: renderer.info.render.calls,
    triangles: renderer.info.render.triangles,
    geometries: renderer.info.memory.geometries,
    textures: renderer.info.memory.textures,
    models: cars.map(car => ({id: car.userData.spec.id, ...car.userData.managerBatchStats})),
  };
}

function createScene(canvas, key, studio = false) {
  dispose3d();
  renderer = new THREE.WebGLRenderer({canvas, antialias: true});
  renderer.setPixelRatio(Math.min(globalThis.devicePixelRatio || 1, 1.35));
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
  sceneKey = key; scene = new THREE.Scene();
  scene.background = new THREE.Color(studio ? 0xd3dad4 : 0xd9e3d8);
  scene.add(new THREE.HemisphereLight(0xf0f4ed, 0x5d6a58, studio ? 2.3 : 2.0));
  const keyLight = new THREE.DirectionalLight(0xfff4e2, studio ? 3.0 : 2.5);
  keyLight.position.set(4, 8, 5); scene.add(keyLight);
  if (studio) {
    const fill = new THREE.DirectionalLight(0xe7f0ef, 1.25); fill.position.set(-4, 3, -4); scene.add(fill);
  }
  // Static circuit transforms remain baked; only cars and the camera update each frame.
  scene.updateMatrix(); scene.matrixAutoUpdate = false;
  camera = new THREE.PerspectiveCamera(studio ? 32 : 43, 1, .1, 3500);
}

function hasSize(canvas) {
  if (canvas?.clientWidth && canvas.clientHeight) return true;
  if (!canvas || ownsCanvas(canvas)) dispose3d();
  return false;
}

function frame(canvas) {
  const width = canvas.clientWidth, height = canvas.clientHeight, ratio = renderer.getPixelRatio();
  if (camera.aspect !== width / height || canvas.width !== Math.floor(width * ratio) || canvas.height !== Math.floor(height * ratio)) {
    renderer.setSize(width, height, false); camera.aspect = width / height; camera.updateProjectionMatrix();
  }
  renderer.render(scene, camera);
}

function addModel(spec, number, options) {
  const car = buildCarModel(spec, number, options);
  car.userData.managerBatchStats = batchStaticModel(car);
  scene.add(car); cars.push(car); return car;
}

export function draw3d(canvas, race, angle = 'follow', options = {}) {
  if (!hasSize(canvas)) return;
  if (!race?.participants?.length) { dispose3d(); return; }
  const key = raceSceneKey(race);
  if (!renderer || sceneKey !== key || renderer.domElement !== canvas) {
    createScene(canvas, key);
    const context = createCircuitContext(race.track), environment = context.userData.environment;
    scene.add(context); scene.background.setHex(environment.sky); scene.fog = new THREE.FogExp2(environment.fog, .00115);
    setArtQuality('low', false, true);
    for (const [index, participant] of race.participants.entries()) {
      addModel({...participant.spec, color: new THREE.Color(participantColour(race, participant)).getHex()}, index + 1, {detail: 'reduced'});
    }
  }
  presentedRacePoses(race, options).forEach((pose, index) => {
    cars[index].position.set(pose.x, pose.y, pose.z); cars[index].rotation.y = pose.heading;
  });
  const focusIndex = selectFocusIndex(race, angle), focus = cars[focusIndex], target = focus.position, heading = focus.rotation.y;
  const overhead = angle === 'overhead', height = overhead ? 80 : 9, distance = overhead ? 4 : 19;
  desiredPosition.set(target.x - Math.sin(heading) * distance + 4, height, target.z - Math.cos(heading) * distance + 4);
  desiredLook.set(target.x + Math.sin(heading) * 12, .6, target.z + Math.cos(heading) * 12);
  const now = performance.now(), selected = `${angle}:${race.participants[focusIndex].id}`;
  if (cameraKey !== selected || !previousFrame) {
    camera.position.copy(desiredPosition); lookTarget.copy(desiredLook); cameraKey = selected;
  } else {
    const blend = 1 - Math.exp(-Math.min(.1, Math.max(0, (now - previousFrame) / 1000)) * 8);
    camera.position.lerp(desiredPosition, blend); lookTarget.lerp(desiredLook, blend);
  }
  previousFrame = now; camera.lookAt(lookTarget); frame(canvas);
}

export function drawGarage(canvas, spec, colour, angle, zoom) {
  if (!hasSize(canvas)) return;
  const key = 'garage:' + spec.id + colour;
  if (!renderer || sceneKey !== key || renderer.domElement !== canvas) {
    createScene(canvas, key, true);
    setArtQuality('medium', false, canvas.clientWidth < 500);
    addModel({...spec, color: new THREE.Color(colour).getHex()}, 1, {showroom: true});
    const platform = new THREE.Mesh(new THREE.CylinderGeometry(5.2, 5.2, .14, 48), new THREE.MeshStandardMaterial({color: 0xadb8ac, roughness: .87}));
    platform.position.y = -.08; scene.add(platform);
    const shadowCanvas = document.createElement('canvas'); shadowCanvas.width = shadowCanvas.height = 128;
    const shadowContext = shadowCanvas.getContext('2d'), gradient = shadowContext.createRadialGradient(64,64,5,64,64,64);
    gradient.addColorStop(0,'rgba(30,37,32,.42)'); gradient.addColorStop(.55,'rgba(30,37,32,.24)'); gradient.addColorStop(1,'rgba(30,37,32,0)');
    shadowContext.fillStyle = gradient; shadowContext.fillRect(0,0,128,128);
    const shadow = new THREE.Mesh(new THREE.PlaneGeometry(2.25,4.35),new THREE.MeshBasicMaterial({map:new THREE.CanvasTexture(shadowCanvas),transparent:true,depthWrite:false}));
    shadow.rotation.x = -Math.PI/2; shadow.position.y = .002; scene.add(shadow);
  }
  camera.position.set(Math.sin(angle) * zoom, 1.65, Math.cos(angle) * zoom); camera.lookAt(0, .58, 0); frame(canvas);
}