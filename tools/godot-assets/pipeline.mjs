import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { GLTFExporter } from 'three/examples/jsm/exporters/GLTFExporter.js';
import * as THREE from '../../games/apex-grand-prix/vendor/three.module.js';
import { veloceHardpoints } from '../../games/apex-grand-prix/src/models/veloce-running-gear.js';

const pendingImages = new Set();
const imageFailures = [];
let installed = false;

export async function installCanvasDOM() {
  if (installed) return;
  const { createCanvas, ImageData, loadImage, Path2D } = await import('@napi-rs/canvas');
  // Native exports reuse the original drawing routines. Keep each badge within
  // its original UV island, including mirrored liveries and narrow calipers.
  const svg = await readFile(new URL('../../shared/brand/moterrain-mark.svg', import.meta.url), 'utf8');
  const mark = new Path2D(svg.match(/<path d="([^"]+)"/)[1]);
  globalThis.ImageData = ImageData;
  globalThis.document = {
    hidden: false,
    createElement(tag) {
      if (tag !== 'canvas') throw Error(`Unsupported asset DOM element: ${tag}`);
      const canvas = createCanvas(1, 1);
      // napi's non-browser data() API must not be mistaken for ImageData.data
      // by Three's exporter. Authored canvases must go through drawImage().
      Object.defineProperty(canvas, 'data', { value: undefined, configurable: true });
      canvas.style = {};
      const ctx = canvas.getContext('2d');
      const print = ctx.fillText.bind(ctx);
      ctx.fillText = (label, x, y, maxWidth) => {
        if (!/\bAPEX\b/i.test(label)) return print(label, x, y, maxWidth);
        const metrics = ctx.measureText(label);
        const width = Math.min(maxWidth ?? Infinity, metrics.width);
        if (String(label).toUpperCase() !== 'APEX') {
          return print(label.replace(/\bAPEX\b/gi, 'MOTERRAIN'), x, y, width);
        }
        const left = x - (ctx.textAlign === 'center' ? width / 2 : ['end','right'].includes(ctx.textAlign) ? width : 0);
        const mid = y + (metrics.actualBoundingBoxDescent - metrics.actualBoundingBoxAscent) / 2;
        ctx.save();
        ctx.translate(left + width / 2, mid);
        ctx.scale(width / 200, width / 200);
        ctx.translate(-123, -140);
        ctx.fill(mark);
        ctx.restore();
      };
      canvas.toBlob = (callback, mime = 'image/png') => callback(new Blob([canvas.toBuffer(mime)], { type: mime }));
      return canvas;
    },
    createElementNS(_ns, tag) { return this.createElement(tag); },
  };
  globalThis.window = { innerWidth: 1920, innerHeight: 1080, devicePixelRatio: 1 };
  Object.defineProperty(globalThis, 'navigator', { value: { maxTouchPoints: 0 }, configurable: true });
  globalThis.FileReader = class {
    readAsArrayBuffer(blob) { blob.arrayBuffer().then(value => { this.result = value; this.onload?.({ target: this }); this.onloadend?.({ target: this }); }); }
    readAsDataURL(blob) { blob.arrayBuffer().then(value => { this.result = `data:${blob.type};base64,${Buffer.from(value).toString('base64')}`; this.onload?.({ target: this }); this.onloadend?.({ target: this }); }); }
  };
  // The source factories request local PBR files asynchronously. Decode those exact files,
  // rather than using the test suite's empty canvas stand-in or silently keeping fallbacks.
  THREE.TextureLoader.prototype.load = function (url, onLoad, _onProgress, onError) {
    const texture = new THREE.Texture();
    const filename = url.startsWith('file:') ? fileURLToPath(url) : url;
    const pending = loadImage(filename).then(image => {
      texture.image = image; texture.needsUpdate = true; onLoad?.(texture);
    }).catch(error => { imageFailures.push({ filename, error: error.message }); onError?.(error); }).finally(() => pendingImages.delete(pending));
    pendingImages.add(pending);
    return texture;
  };
  installed = true;
}

export async function waitForTextures() {
  while (pendingImages.size) await Promise.all([...pendingImages]);
  if (imageFailures.length) throw Error(`Missing source textures: ${JSON.stringify(imageFailures)}`);
}

function safeValue(value, seen = new Set(), depth = 0) {
  if (value == null || typeof value === 'string' || typeof value === 'boolean') return value;
  if (typeof value === 'number') return Number.isFinite(value) ? value : null;
  if (typeof value !== 'object' || depth > 7 || seen.has(value)) return undefined;
  if (value.isObject3D || value.isMaterial || value.isTexture || value.isBufferGeometry) return undefined;
  if (value.isVector2 || value.isVector3 || value.isVector4 || value.isQuaternion || value.isColor) return value.toArray();
  seen.add(value);
  const result = Array.isArray(value) || ArrayBuffer.isView(value) ? [...value].map(v => safeValue(v, seen, depth + 1))
    : Object.fromEntries(Object.entries(value).filter(([key]) => !['canvas', 'context', 'lastUpdate', 'revision', 'frame', 'clock', 'uuid'].includes(key)).map(([key, v]) => [key, safeValue(v, seen, depth + 1)]).filter(([, v]) => v !== undefined));
  seen.delete(value);
  return result;
}

// Combine each authored pedal pad and arm below a real hinge before Blender batching.
const fleetControls = {
  kerbside: ['metal-pedal', 'pedal-arm', .590, .809, 'manual-gear-lever', 'manual-knob', .675, .182],
  cinder: ['brushed-pedal', 'pedal-arm', .422, .641, 'manual-shift-stalk', 'manual-knob', .547, .065],
  stratos: ['drilled-pedal', 'pedal-pivot', .401, .631, 'short-shifter', 'shifter-knob', .504, .130],
  'apex-gt': ['alloy-pedal', 'pedal-hinge', .419, .575, 'sequential-gear-selector', 'sequential-gear-grip', .497, .119],
};

function bindFleetControls(data) {
  const [pad, arm, hingeY, hingeZ, lever, knob, shiftY, shiftZ] = fleetControls[data.spec.id];
  const parts = [];
  data.cockpit.traverse(node => { if (node.isMesh) parts.push(node); });
  function hinge(role, position, children) {
    if (children.some(child => !child)) throw Error(data.spec.id + ': missing ' + role);
    const pivot = new THREE.Group();
    pivot.name = role;
    pivot.userData.native_cockpit_role = role;
    pivot.position.set(...position);
    children[0].parent.add(pivot);
    children.forEach(child => pivot.attach(child));
    return pivot;
  }
  // +X is the driver's left. The accelerator is the rightmost pedal.
  const pads = parts.filter(node => node.name === pad).sort((a,b) => a.position.x-b.position.x);
  if (pads.length !== 3) throw Error(data.spec.id + ': missing pedal set');
  for (const [i, foot] of pads.entries()) {
    const rod = parts.find(node => node.name === arm && Math.abs(node.position.x-foot.position.x)<.001);
    hinge(['pedal_throttle','pedal_brake','pedal_clutch'][i], [foot.position.x,hingeY,hingeZ], [foot,rod]);
  }
  const selector = hinge('shifter', [0,shiftY,shiftZ], [lever,knob].map(name=>parts.find(node=>node.name===name)));
  if (data.spec.id === 'apex-gt') selector.userData.selector_type = 'sequential';
  for (const {mesh, region} of data.mirrorSurfaces) {
    mesh.userData.native_display_surface = true;
    mesh.userData.native_cockpit_role = 'mirror_' + (region === 'centre' ? 'center' : region);
    mesh.geometry.computeBoundingBox();
    const size = mesh.geometry.boundingBox.getSize(new THREE.Vector3());
    mesh.userData.mirror_size = [size.x,size.y];
    mesh.userData.mirror_radius = region === 'centre' ? 0 : 1.4;
  }
  if (data.driverBody) data.driverBody.userData.native_role = 'driver_figure';
}

export function nameCarNodes(root) {
  const d = root.userData;
  if (d.shell?.userData.preserveEditableParts && fleetControls[d.spec?.id]) bindFleetControls(d);
  if (d.shell) d.shell.name = 'Shell';
  if (d.cockpit) d.cockpit.name = 'Cockpit';
  if (d.greenhouse) d.greenhouse.name = 'Glass';
  if (d.cockpit?.userData.steering) { d.cockpit.userData.steering.name = 'cockpit_steering'; d.cockpit.userData.steering.userData.native_role = 'cockpit_steering'; }
  if (d.spec?.id === 'veloce' && d.driverBody) d.driverBody.userData.native_role = 'driver_figure';
  for (const wheel of d.wheels || []) {
    const side = (wheel.userData.hx ?? wheel.position.x) > 0 ? 'l' : 'r';
    const axle = (wheel.userData.front ?? wheel.position.z > 0) ? 'f' : 'r';
    wheel.name = `wheel_${axle}${side}`;
    wheel.userData.native_role = 'wheel_steer';
    if (wheel.userData.spin) { wheel.userData.spin.name = `wheel_spin_${axle}${side}`; wheel.userData.spin.userData.native_role = 'wheel_spin'; }
  }
  if (d.spec?.id === 'veloce') {
    const {body, phys} = d.spec;
    const rearWheel = d.wheels.find(wheel => !wheel.userData.front);
    root.userData.vehicle_geometry = {
      schema_version: 1, wheelbase: phys.wb, track: body.track,
      rear_track: 2 * Math.abs(rearWheel.position.x),
      wheel_radius: body.wheelR, wheel_width: .225, rear_wheel_width: .244,
      wheel_center_y: body.wheelR, axles_z: [phys.wb / 2, -phys.wb / 2],
      steer_limit_deg: phys.steer, suspension_jounce: .065, suspension_rebound: .055,
      ...veloceHardpoints(d.spec),
    };
  }
  for (const [role, material] of Object.entries(d.lamps || {})) if (material) material.name = `lamp_${role}`;
  if (d.paint) { d.paint.name = 'exterior_paint'; d.paint.userData.native_role = 'exterior_paint'; }
  if (d.activeWing) { d.activeWing.name = 'active_wing'; d.activeWing.userData.native_role = 'active_wing'; }
  root.userData.native_eye = d.eye;
}

export function prepareForExport(root) {
  const remove = [];
  root.traverse(node => {
    if (node.name === 'rigid-shell-shadow-batch' || node.name === 'spatial-world-shadow' || node.material?.colorWrite === false || (node.isMesh && node.geometry?.index?.count === 0) || (node.isInstancedMesh && node.count === 0)) remove.push(node);
  });
  for (const node of remove) node.removeFromParent();
  const counts = new Map();
  root.traverse(node => {
    node.userData.source_name ||= node.name;
    const base = (node.name || (node.isMesh ? 'Mesh' : 'Part')).replace(/[^a-zA-Z0-9_-]/g, '_');
    const count = counts.get(base) || 0;
    counts.set(base, count + 1);
    node.name = count ? `${base}_${String(count + 1).padStart(3, '0')}` : base;
    if (node.isMesh && node.geometry.attributes.normal) node.geometry.normalizeNormals();
  });
  root.updateMatrixWorld(true);
}

export function expandInstances(root) {
  const sources = [];
  root.traverse(node => { if (node.isInstancedMesh) sources.push(node); });
  const matrix = new THREE.Matrix4(), color = new THREE.Color();
  for (const source of sources) {
    if (source.matrixAutoUpdate) source.updateMatrix();
    const group = new THREE.Group();
    group.name = source.name;
    group.userData = source.userData;
    group.visible = source.visible;
    group.matrix.copy(source.matrix); group.matrixAutoUpdate = false;
    for (let index = 0; index < source.count; index++) {
      let material = source.material;
      if (source.instanceColor) { source.getColorAt(index, color); material = material.clone(); material.color.multiply(color); }
      const mesh = new THREE.Mesh(source.geometry, material);
      mesh.name = `${source.name || 'instance'}_${index}`;
      source.getMatrixAt(index, matrix); mesh.matrix.copy(matrix); mesh.matrixAutoUpdate = false;
      mesh.castShadow = source.castShadow; mesh.receiveShadow = source.receiveShadow;
      group.add(mesh);
    }
    source.parent.add(group); source.removeFromParent();
  }
}

export function extractTrackInstances(root) {
  root.updateMatrixWorld(true);
  const prototypes = new THREE.Group(); prototypes.name = 'TrackInstancePrototypes';
  const batches = [], sources = [], matrix = new THREE.Matrix4(), color = new THREE.Color();
  root.traverse(node => { if (node.isInstancedMesh) sources.push(node); });
  for (const source of sources) {
    if (!source.visible || !source.count || source.material?.colorWrite === false) { source.removeFromParent(); continue; }
    const name = `prototype_${String(prototypes.children.length).padStart(3, '0')}`;
    const mesh = new THREE.Mesh(source.geometry, source.material); mesh.name = name;
    mesh.userData.source_name = source.name;
    prototypes.add(mesh);
    const cells = new Map();
    for (let index = 0; index < source.count; index++) {
      source.getMatrixAt(index, matrix); matrix.premultiply(source.matrixWorld);
      const cell = `${Math.floor(matrix.elements[12] / 128)}_${Math.floor(matrix.elements[14] / 128)}`;
      if (!cells.has(cell)) cells.set(cell, { prototype: name, name: source.name, transforms: [], colors: source.instanceColor ? [] : null, cast_shadow: source.castShadow });
      const batch = cells.get(cell);
      batch.transforms.push(...matrix.elements.map(value => Math.round(value * 1e6) / 1e6));
      if (batch.colors) { source.getColorAt(index, color); batch.colors.push(color.r, color.g, color.b, 1); }
    }
    batches.push(...cells.values());
    source.removeFromParent();
  }
  return { prototypes, data: { version: 1, cell_metres: 128, batches } };
}

export async function exportGlb(root) {
  await waitForTextures();
  const metadata = [];
  root.traverse(node => {
    metadata.push([node, node.userData]);
    node.userData = { ...safeValue(node.userData), source_visible: node.visible, source_cast_shadow: node.castShadow, source_receive_shadow: node.receiveShadow };
  });
  try {
    return Buffer.from(await new GLTFExporter().parseAsync(root, { binary: true, onlyVisible: false, maxTextureSize: 2048, includeCustomExtensions: false }));
  } finally {
    for (const [node, original] of metadata) node.userData = original;
  }
}

export function parseGlb(buffer) {
  const data = Buffer.from(buffer);
  if (data.readUInt32LE(0) !== 0x46546c67 || data.readUInt32LE(4) !== 2) throw Error('Expected glTF 2.0 binary');
  if (data.readUInt32LE(8) !== data.length) throw Error('Truncated GLB');
  const jsonLength = data.readUInt32LE(12);
  const json = JSON.parse(data.subarray(20, 20 + jsonLength).toString());
  const binary = data.subarray(28 + jsonLength);
  return { json, binary };
}

export function sceneMetrics(root) {
  root.updateMatrixWorld(true);
  let meshes = 0, triangles = 0, vertices = 0, instances = 0;
  const materials = new Set(), textures = new Set(), hash = createHash('sha256');
  root.traverse(node => {
    if (!node.isMesh) return;
    const p = node.geometry?.attributes.position;
    if (!p) return;
    meshes++; const count = node.isInstancedMesh ? node.count : 1;
    triangles += (node.geometry.index?.count ?? p.count) / 3 * count;
    vertices += p.count * count; instances += count;
    hash.update(Buffer.from(p.array.buffer, p.array.byteOffset, p.array.byteLength));
    for (const material of Array.isArray(node.material) ? node.material : [node.material]) {
      materials.add(material);
      for (const v of Object.values(material)) if (v?.isTexture) textures.add(v);
    }
  });
  const bounds = new THREE.Box3().setFromObject(root);
  return { meshes, instances, triangles: Math.round(triangles), vertices, materials: materials.size, textures: textures.size, bounds: { min: bounds.min.toArray(), max: bounds.max.toArray() }, geometry_sha256: hash.digest('hex') };
}

export function disposeScene(root) {
  const geometries = new Set(), materials = new Set();
  root.traverse(node => { if (node.geometry) geometries.add(node.geometry); for (const m of Array.isArray(node.material) ? node.material : [node.material]) if (m) materials.add(m); });
  for (const geometry of geometries) geometry.dispose();
  for (const material of materials) material.dispose();
}
