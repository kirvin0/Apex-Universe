import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { parseGlb } from './pipeline.mjs';

const directory = path.dirname(fileURLToPath(import.meta.url));

const argument = key => process.argv.slice(2).find(value => value.startsWith(`--${key}=`))?.slice(key.length + 3);
const assets = path.resolve(argument('destination') || path.resolve(directory, '../../games/apex-grand-prix-godot/assets'));
const blender = argument('blender') || process.env.BLENDER_BIN || 'blender';
const selected = argument('id');
const kind = argument('kind') || 'cars';
const manifestPath = path.join(assets, 'manifest.json');
const manifest = JSON.parse(await fs.readFile(manifestPath, 'utf8'));
const section = argument('section');
const tier = argument('tier');
const entries = manifest[kind].filter(entry => (!section || entry.section === section) && (tier === undefined || entry.tier === Number(tier)) && (!selected || entry.id === selected) && (!process.argv.includes('--resume') || !entry.refinement));
const scratch = path.join(directory, 'work', 'unrefined');
await fs.mkdir(scratch, { recursive: true });
for (const entry of entries) {
  const relative = entry.path.replace('res://assets/', '');
  const filename = path.join(assets, relative);
  const original = path.join(scratch, relative);
  await fs.mkdir(path.dirname(original), { recursive: true });
  const interruptedReport = await fs.readFile(filename + '.polish.json', 'utf8').then(JSON.parse).catch(() => null);
  if (interruptedReport && !entry.refinement) entry.refinement = interruptedReport;
  // An exported file has no refinement flag. A repeated polish retains the raw
  // source from the prior pass, preventing accumulated bevels and topology drift.
  if (!entry.refinement) await fs.copyFile(filename, original);
  const log = path.join(directory, 'work', `polish-${entry.id}-${entry.section || 'car'}.log`);
  const output = await fs.open(log, 'w');
  const masterNames = { veloce: 'Veloce-GT', nord: 'Nord-RS', tempest: 'Tempest-X', pinnacle: 'Pinnacle-V12', volt: 'Volt-E-RS', kerbside: 'Kerbside-Turbo', cinder: 'Cinder-V8', stratos: 'Stratos-R', 'apex-gt': 'Apex-GT-R' };
  const master = kind === 'cars' && masterNames[entry.id]
    ? argument('master') || path.resolve(directory, '../../art/vehicles', entry.id, masterNames[entry.id] + '.blend')
    : undefined;
  const code = await new Promise((resolve, reject) => {
    const process = spawn(blender, ['--factory-startup', '--background', '--threads', '2', '--python-exit-code', '1', '--python', path.join(directory, 'polish.py'), '--', original, filename, ...(master ? ['--master', master] : [])], { windowsHide: true, stdio: ['ignore', output.fd, output.fd] });
    process.on('error', reject); process.on('close', resolve);
  });
  await output.close();
  if (code !== 0) throw Error(`Blender refinement failed (${code}); see ${log}`);
  const reportPath = filename + '.polish.json';
  const report = JSON.parse(await fs.readFile(reportPath, 'utf8'));
  const glb = await fs.readFile(filename);
  const { json } = parseGlb(glb);
  const triangles = (json.nodes || []).filter(node => node.mesh !== undefined).flatMap(node => json.meshes[node.mesh].primitives).reduce((count, primitive) => count + (json.accessors[primitive.indices ?? primitive.attributes.POSITION].count / 3), 0);
  entry.refinement = report;
  entry.exported_unique_meshes = json.meshes.length;
  entry.exported_meshes = json.nodes.filter(node => node.mesh !== undefined).length;
  entry.exported_triangles = Math.round(triangles);
  entry.exported_textures = json.images?.length || 0;
  entry.bytes = glb.length;
  entry.file_sha256 = createHash('sha256').update(glb).digest('hex');
  if (master) {
    entry.art_revision = 2;
    entry.art_source_sha256 = createHash('sha256').update(await fs.readFile(master)).digest('hex');
  }
  if (report.race_file) {
    const raceFile = path.join(path.dirname(filename), report.race_file);
    const { json: race } = parseGlb(await fs.readFile(raceFile));
    entry.race_path = `res://assets/cars/${report.race_file}`;
    entry.race_meshes = race.nodes.filter(node => node.mesh !== undefined).length;
    entry.race_surfaces = race.nodes.filter(node => node.mesh !== undefined).flatMap(node => race.meshes[node.mesh].primitives).length;
    entry.race_bytes = (await fs.stat(raceFile)).size;
  }
  if (report.player_file) {
    const playerFile = path.join(path.dirname(filename), report.player_file);
    const { json: player } = parseGlb(await fs.readFile(playerFile));
    entry.player_path = `res://assets/cars/${report.player_file}`;
    entry.player_meshes = player.nodes.filter(node => node.mesh !== undefined).length;
    entry.player_surfaces = player.nodes.filter(node => node.mesh !== undefined).flatMap(node => player.meshes[node.mesh].primitives).length;
    entry.player_bytes = (await fs.stat(playerFile)).size;
  }
  await fs.writeFile(manifestPath, JSON.stringify(manifest, null, 2) + '\n');
  await fs.unlink(reportPath);
  console.log(JSON.stringify({ id: entry.id, section: entry.section, tier: entry.tier, bevelled: report.bevelled_components, triangles: entry.exported_triangles, bytes: entry.bytes }));
}
