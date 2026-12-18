import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { installCanvasDOM, nameCarNodes, prepareForExport, expandInstances, extractTrackInstances, exportGlb, sceneMetrics, disposeScene } from './pipeline.mjs';
import { setStaticInstancesEnabled } from '../../games/apex-grand-prix/src/spatialbatches.js';

const repo = fileURLToPath(new URL('../..', import.meta.url));

const args = process.argv.slice(2);
const option = (key, fallback) => args.find(v => v.startsWith(`--${key}=`))?.split('=')[1] || fallback;
const destination = path.resolve(option('destination', path.join(repo, 'games/apex-grand-prix-godot/assets')));
const kind = option('kind', 'all'), selected = option('id', 'all');
// Source procedural noise/crowds use Math.random in a few places. Pin that stream
// before module initialization so a full run always produces the same scene.
let randomState = 20261116;
Math.random = () => { randomState = (Math.imul(randomState, 1664525) + 1013904223) >>> 0; return randomState / 4294967296; };
await installCanvasDOM();
const { CAR_SPECS, buildCarModel } = await import('../../games/apex-grand-prix/src/cars.js');
const { setArtQuality } = await import('../../games/apex-grand-prix/src/carart.js');
const { TRACKS, TrackData } = await import('../../games/apex-grand-prix/src/track.js');
const { buildTrack } = await import('../../games/apex-grand-prix/src/trackMesh.js');
const { buildAssembly, applyAssemblyComponents } = await import('../../games/apex-grand-prix/src/engineering-viewer.js');
setArtQuality('cinematic', true, false);
await fs.mkdir(destination, { recursive: true });
const manifestFile = path.join(destination, 'manifest.json');
const manifest = await fs.readFile(manifestFile, 'utf8').then(JSON.parse).catch(() => ({ version: 1, units: 'metres', up: '+Y', forward: '+Z', cars: [], tracks: [], assemblies: [] }));
async function save(group, relative, extra = {}) {
  prepareForExport(group);
  const metrics = sceneMetrics(group);
  const data = await exportGlb(group);
  const filename = path.join(destination, relative);
  await fs.mkdir(path.dirname(filename), { recursive: true });
  await fs.writeFile(filename, data);
  const entry = { ...extra, path: `res://assets/${relative.replaceAll('\\', '/')}`, bytes: data.length, ...metrics };
  console.log(JSON.stringify(entry));
  disposeScene(group);
  return entry;
}
function record(type, entry) {
  manifest[type] = manifest[type].filter(old => type === 'assemblies' ? old.id !== entry.id || old.section !== entry.section || old.tier !== entry.tier : old.id !== entry.id);
  manifest[type].push(entry);
  return fs.writeFile(manifestFile, JSON.stringify(manifest, null, 2) + '\n');
}
if (kind === 'all' || kind === 'cars') for (const spec of CAR_SPECS.filter(s => selected === 'all' || selected === s.id)) {
  const root = buildCarModel(spec, 1, { detail: 'full', authoring: ['veloce', 'tempest', 'pinnacle', 'volt', 'kerbside', 'cinder', 'stratos', 'apex-gt'].includes(spec.id) });
  nameCarNodes(root);
  expandInstances(root);
  await record('cars', await save(root, `cars/${spec.id}.glb`, { id: spec.id, name: spec.name.replace(/^Apex /i, 'MOTERRAIN '), eye: root.userData.eye, cockpit_layout: root.userData.cockpitLayout }));
}
if (kind === 'all' || kind === 'tracks') for (const definition of TRACKS.filter(s => selected === 'all' || selected === s.id)) {
  const track = new TrackData(definition);
  track.name = track.name.replace(/^APEX /, 'MOTERRAIN ');
  const root = buildTrack(track, 'high', false, false);
  setStaticInstancesEnabled(root, false);
  // Removing compaction proxies is essential: source instances are restored in full above.
  for (const replacement of root.userData.spatialInstances?.replacements || []) for (const node of [replacement.mesh, replacement.shadowMesh, replacement.distantMesh]) node?.removeFromParent();
  prepareForExport(root);
  const fullMetrics = sceneMetrics(root);
  const instances = extractTrackInstances(root);
  const metadata = JSON.parse(JSON.stringify(track, (_key, value) => ArrayBuffer.isView(value) ? [...value] : value));
  await fs.mkdir(path.join(destination, 'tracks'), { recursive: true });
  await fs.writeFile(path.join(destination, `tracks/${track.id}.json`), JSON.stringify(metadata) + '\n');
  const prototypes = await save(instances.prototypes, `tracks/${track.id}-instances.glb`);
  await fs.writeFile(path.join(destination, `tracks/${track.id}-instances.json`), JSON.stringify(instances.data) + '\n');
  await record('tracks', await save(root, `tracks/${track.id}.glb`, { id: track.id, name: track.name, samples: track.n, length: track.length, metadata: `res://assets/tracks/${track.id}.json`, instance_data: `res://assets/tracks/${track.id}-instances.json`, prototypes: prototypes.path, instance_batches: instances.data.batches.length, full_scene: fullMetrics }));
}
if (kind === 'all' || kind === 'assemblies') for (const spec of CAR_SPECS.filter(s => selected === 'all' || selected === s.id)) {
  for (const section of ['engine', 'gearing', 'suspension', 'chassis', 'brakes', 'vehicle'].filter(s => option('section', 'all') === 'all' || option('section') === s)) {
    const tiers = option('tiers', '0') === 'all' ? [0, 1, 2] : [Number(option('tiers', '0'))];
    for (const tier of tiers) {
      const root = buildAssembly(spec, section, { modelFactory: () => { const car = buildCarModel(spec, 1, { detail: 'full' }); nameCarNodes(car); return car; } });
      if (tier) applyAssemblyComponents(root, Object.fromEntries(['induction', 'internals', 'cooling', 'transmission', 'clutch', 'dampers', 'brakeCooling'].map(key => [key, tier])));
      expandInstances(root);
      const suffix = tier ? `-tier${tier}` : '';
      await record('assemblies', await save(root, `assemblies/${spec.id}/${section}${suffix}.glb`, { id: spec.id, section, tier }));
    }
  }
}
