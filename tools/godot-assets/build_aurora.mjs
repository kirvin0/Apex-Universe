import { spawnSync } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import { constants, existsSync } from 'node:fs';
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const portableBlender = String.raw`D:\APEX-Tools\Blender\5.3.0\blender-5.3.0-windows-x64\blender.exe`;
const portableGodot = String.raw`D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`;
const sections = ['engine', 'gearing', 'suspension', 'chassis', 'brakes', 'vehicle'];
const digest = bytes => createHash('sha256').update(bytes).digest('hex');
const readJson = async filename => JSON.parse(await fs.readFile(filename, 'utf8'), (_key, value) => {
  if (typeof value === 'number' && !Number.isFinite(value)) throw Error('JSON numbers must be finite');
  return value;
});
const fileHash = async filename => digest(await fs.readFile(filename));

function options(argv) {
  const flags = new Set(['regenerate', 'promote-generated']);
  const values = new Set(['blender', 'godot', 'python', 'work', 'master', 'candidate', 'parameters', 'expected-master-sha', 'history', 'textures', 'previews']);
  const result = {};
  for (let i = 0; i < argv.length; i++) {
    const match = /^--([^=]+)(?:=(.*))?$/.exec(argv[i]);
    if (!match) throw Error(`Unknown Aurora argument: ${argv[i]}`);
    const [, key, inline] = match;
    if (flags.has(key)) {
      if (inline !== undefined) throw Error(`--${key} does not take a value`);
      result[key] = true;
    } else if (values.has(key)) {
      const value = inline ?? argv[++i];
      if (!value || value.startsWith('--')) throw Error(`--${key} needs a value`);
      result[key] = value;
    } else throw Error(`Unknown Aurora option: --${key}`);
  }
  return result;
}

/** Import-safe, pure command/path plan. No Blender execution or directory creation. */
export function createBuildPlan(argv = [], config = {}) {
  const args = options(argv), repo = config.repoRoot ?? path.resolve(here, '../..');
  const tools = path.join(repo, 'tools/godot-assets'), env = config.env ?? process.env;
  const exists = config.exists ?? existsSync;
  const buildId = config.buildId ?? `${new Date().toISOString().replace(/[:.]/g, '-')}-${randomUUID().slice(0, 8)}`;
  // build.mjs forwards its generic default as --blender=blender; keep discovery active.
  const blender = (args.blender && args.blender !== 'blender' ? args.blender : null)
    || env.BLENDER_BIN || env.BLENDER_EXE || (exists(portableBlender) ? portableBlender : 'blender');
  const python = args.python || env.PYTHON_BIN || 'python';
  const godot = args.godot || env.GODOT_BIN || (exists(portableGodot) ? portableGodot : 'godot');
  const work = path.resolve(args.work || env.APEX_ART_WORK || path.join(tools, 'work/aurora'));
  const runDirectory = path.join(work, `run-${buildId}`), sourceDirectory = path.join(repo, 'art/vehicles/aurora');
  const master = path.resolve(args.master || path.join(sourceDirectory, 'Aurora-S1.blend'));
  const inputCandidate = args.candidate ? path.resolve(args.candidate) : null;
  if (inputCandidate && args.regenerate) throw Error('--candidate and --regenerate have conflicting intents; cannot combine them');
  const promote = !!args['promote-generated'], regenerate = !!args.regenerate || (promote && !inputCandidate);
  const expectedMasterSha = args['expected-master-sha']?.toLowerCase();
  if (promote && !expectedMasterSha) throw Error('--promote-generated requires --expected-master-sha from the before-generation snapshot');
  if (expectedMasterSha && !/^[0-9a-f]{64}$/.test(expectedMasterSha)) throw Error('--expected-master-sha must be a SHA256 (64 hex characters)');
  const candidateDirectory = path.join(runDirectory, 'candidate');
  const source = regenerate || inputCandidate ? path.join(candidateDirectory, 'Aurora-S1.blend') : master;
  const parameters = path.resolve(args.parameters || path.join(sourceDirectory, 'parameters.json'));
  const exportDirectory = path.join(runDirectory, 'export'), qaDirectory = path.join(runDirectory, 'qa');
  const nativeRoot = path.join(repo, 'games/apex-grand-prix-godot');
  const blenderQaReport = path.join(qaDirectory, 'source.json'), assets = path.join(nativeRoot, 'assets');
  const geometryFiles = ['aurora.glb', 'aurora-player.glb', 'aurora-race.glb', ...sections.flatMap(section =>
    [0, 1, 2].map(tier => `assemblies/${section}${tier ? `-tier${tier}` : ''}.glb`))].map(name => ({
    name, file: path.join(exportDirectory, name), report: path.join(qaDirectory, name.replaceAll('/', '_') + '.json'),
  }));
  const blenderStep = (id, script, scriptArgs) => ({ id, executable: blender, cwd: tools,
    args: ['--background', '--factory-startup', '--disable-autoexec', '--threads', '2', '--python-exit-code', '1',
      '--python', path.join(tools, script), '--', ...scriptArgs] });
  const steps = [];
  const geometryStep = file => ({ id: 'geometry-qa:' + file.name, executable: python, cwd: tools,
    args: [path.join(tools, 'geometry_qa.py'), file.file, '--output', file.report] });
  const nativeStep = (id, mode, script = 'res://tests/vehicle_geometry_test.gd') => ({ id, executable: godot, cwd: nativeRoot, capture: true,
    log: path.join(qaDirectory, id + '.log'),
    args: ['--headless', '--path', nativeRoot, '--script', script,
      '--log-file', path.join(qaDirectory, id + '-engine.log'), '--', '--assets-dir=' + exportDirectory, ...mode] });
  if (regenerate) steps.push(blenderStep('generate', 'aurora_remodel.py', ['--output', candidateDirectory, '--parameters', parameters]));
  steps.push({ id: 'source-select', executable: python, cwd: tools, args: [path.join(tools, 'asset_sources.py'), 'select', master,
    ...(regenerate || inputCandidate ? ['--candidate', source, '--regenerate'] : [])] });
  steps.push(blenderStep('blender-qa', 'blender_asset_qa.py', ['--master', source, '--output', blenderQaReport]));
  steps.push(blenderStep('export', 'aurora_export.py', ['--master', source, '--output', exportDirectory, '--cars-only']));
  steps.push(...geometryFiles.filter(file => !file.name.startsWith('assemblies/')).map(geometryStep));
  steps.push({ id: 'detail', executable: process.execPath, cwd: tools,
    args: [path.join(tools, 'test/aurora-detail.mjs'), geometryFiles[0].file] });
  steps.push(nativeStep('native-cars', ['--cars-only', '--all-variants']));
  steps.push(nativeStep('native-cabin', [], 'res://tests/cabin_visibility_test.gd'));
  steps.push(nativeStep('native-mirror-optics', [], 'res://tests/mirror_source_optics_test.gd'));
  steps.push(blenderStep('export-assemblies', 'aurora_export.py', ['--master', source, '--output', exportDirectory, '--assemblies-only']));
  steps.push(...geometryFiles.filter(file => file.name.startsWith('assemblies/')).map(geometryStep));
  steps.push(nativeStep('native-workshop', ['--assemblies-only']));
  return { repo, tools, blender, godot, python, buildId, work, runDirectory, sourceDirectory, master, source,
    candidateDirectory, inputCandidate, parameters, exportDirectory, qaDirectory, blenderQaReport, assets,
    nativeRoot, nativeProject: path.join(nativeRoot, 'project.godot'),
    nativeManifest: path.join(assets, 'manifest.json'), sourceManifest: path.join(sourceDirectory, 'source-manifest.json'),
    nativeCatalog: path.join(repo, 'games/apex-grand-prix-godot/data/catalog.json'),
    report: path.join(runDirectory, 'build-report.json'), recoveryReport: path.join(runDirectory, 'source-recovery.json'),
    history: path.resolve(args.history || path.join(work, 'source-history')),
    textures: args.textures ? path.resolve(args.textures) : null, previews: args.previews ? path.resolve(args.previews) : null,
    expectedMasterSha, promote, regenerate, install: inputCandidate ? promote : !regenerate || promote, geometryFiles, steps };
}

function multiply(a, b) {
  const out = Array(16).fill(0);
  for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) for (let k = 0; k < 4; k++) out[c * 4 + r] += a[k * 4 + r] * b[c * 4 + k];
  return out;
}
const identity = () => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
function localMatrix(node) {
  if (node.matrix) return node.matrix;
  const [x, y, z, w] = node.rotation || [0, 0, 0, 1];
  const [sx, sy, sz] = node.scale || [1, 1, 1], [tx, ty, tz] = node.translation || [0, 0, 0];
  return [(1 - 2 * (y * y + z * z)) * sx, 2 * (x * y + z * w) * sx, 2 * (x * z - y * w) * sx, 0,
    2 * (x * y - z * w) * sy, (1 - 2 * (x * x + z * z)) * sy, 2 * (y * z + x * w) * sy, 0,
    2 * (x * z + y * w) * sz, 2 * (y * z - x * w) * sz, (1 - 2 * (x * x + y * y)) * sz, 0, tx, ty, tz, 1];
}

/** Read current exported counts and world bounds from actual binary POSITION values. */
export function glbMetrics(input) {
  const bytes = Buffer.from(input);
  if (bytes.length < 28 || bytes.readUInt32LE(0) !== 0x46546c67 || bytes.readUInt32LE(4) !== 2 || bytes.readUInt32LE(8) !== bytes.length) throw Error('Truncated or invalid GLB');
  const jsonLength = bytes.readUInt32LE(12);
  if (bytes.readUInt32LE(16) !== 0x4e4f534a || 28 + jsonLength > bytes.length) throw Error('Invalid GLB JSON chunk');
  const doc = JSON.parse(bytes.subarray(20, 20 + jsonLength).toString('utf8')), binStart = 28 + jsonLength;
  if (bytes.readUInt32LE(24 + jsonLength) !== 0x004e4942 || binStart + bytes.readUInt32LE(20 + jsonLength) !== bytes.length) throw Error('Invalid GLB binary chunk');
  const nodes = doc.nodes || [], parents = new Map(), worlds = new Map();
  nodes.forEach((node, i) => (node.children || []).forEach(child => { if (parents.has(child)) throw Error('GLB node has multiple parents'); parents.set(child, i); }));
  function world(index, visiting = new Set()) {
    if (worlds.has(index)) return worlds.get(index);
    if (!nodes[index] || visiting.has(index)) throw Error('Invalid GLB node hierarchy');
    visiting.add(index);
    const result = multiply(parents.has(index) ? world(parents.get(index), visiting) : identity(), localMatrix(nodes[index]));
    worlds.set(index, result); visiting.delete(index); return result;
  }
  let meshes = 0, surfaces = 0, triangles = 0, vertices = 0;
  const unique = new Set(), materials = new Set(), min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
  for (let ni = 0; ni < nodes.length; ni++) {
    const node = nodes[ni]; if (node.mesh === undefined) continue;
    const mesh = doc.meshes?.[node.mesh]; if (!mesh) throw Error('Invalid GLB mesh reference');
    const matrix = world(ni); meshes++; unique.add(node.mesh);
    for (const primitive of mesh.primitives) {
      const position = doc.accessors?.[primitive.attributes?.POSITION], view = doc.bufferViews?.[position?.bufferView];
      if (!position || position.componentType !== 5126 || position.type !== 'VEC3' || position.sparse || !view || (view.buffer || 0) !== 0) throw Error('Expected plain GLB float POSITION data');
      surfaces++; vertices += position.count;
      if (primitive.material !== undefined) materials.add(primitive.material);
      const count = primitive.indices === undefined ? position.count : doc.accessors?.[primitive.indices]?.count;
      if (!Number.isSafeInteger(count) || count < 0) throw Error('Invalid GLB primitive count');
      if ((primitive.mode ?? 4) === 4) { if (count % 3) throw Error('Invalid GLB triangle count'); triangles += count / 3; }
      const start = binStart + (view.byteOffset || 0) + (position.byteOffset || 0), stride = view.byteStride || 12;
      for (let i = 0; i < position.count; i++) {
        const p = [0, 1, 2].map(axis => bytes.readFloatLE(start + i * stride + axis * 4));
        for (let axis = 0; axis < 3; axis++) {
          const v = matrix[axis] * p[0] + matrix[4 + axis] * p[1] + matrix[8 + axis] * p[2] + matrix[12 + axis];
          if (!Number.isFinite(v)) throw Error('Nonfinite GLB position'); min[axis] = Math.min(min[axis], v); max[axis] = Math.max(max[axis], v);
        }
      }
    }
  }
  if (!meshes || !vertices) throw Error('GLB contains no mesh geometry');
  const contracts = nodes.filter(node => node.extras?.vehicle_geometry !== undefined);
  return { meshes, instances: meshes, unique_meshes: unique.size, surfaces, triangles, vertices,
    vehicle_geometry: contracts.length === 1 ? contracts[0].extras.vehicle_geometry : null,
    geometry_contract_count: contracts.length,
    materials: materials.size, textures: doc.textures?.length || 0, images: doc.images?.length || 0,
    bytes: bytes.length, file_sha256: digest(bytes), geometry_sha256: digest(Buffer.concat([
      Buffer.from(JSON.stringify({ nodes, meshes: doc.meshes, accessors: doc.accessors, views: doc.bufferViews })), bytes.subarray(binStart)])), bounds: { min, max } };
}

export function createDetailReport(variants, sourceSha, sourceQa = {}) {
  const full=variants.full;
  return {schema_version:1,revision:full.vehicle_geometry ? 3 : 2,car:'aurora',
    scope:'evaluated exported geometry; raw authoring counts are separate',source_sha256:sourceSha,
    objects:full.meshes,vertices:full.vertices,triangles:full.triangles,
    raw_geometry:sourceQa.stages?.raw?.summary ?? null,
    evaluated_geometry:sourceQa.stages?.evaluated?.summary ?? null,
    variants:structuredClone(variants)};
}

function currentFields(m) {
  return { meshes: m.meshes, instances: m.instances, triangles: m.triangles, vertices: m.vertices,
    materials: m.materials, textures: m.textures, bounds: m.bounds, geometry_sha256: m.geometry_sha256,
    bytes: m.bytes, file_sha256: m.file_sha256, exported_meshes: m.meshes, exported_unique_meshes: m.unique_meshes,
    exported_surfaces: m.surfaces, exported_triangles: m.triangles, exported_textures: m.images, art_revision: 3 };
}
export function updateAssetManifest(input, variants, assemblies, sourceSha) {
  const manifest = structuredClone(input), car = manifest.cars?.find(entry => entry.id === 'aurora');
  if (!car) throw Error('Native manifest has no Aurora entry');
  delete car.refinement;
  Object.assign(car, currentFields(variants.full), { art_source: 'art/vehicles/aurora/Aurora-S1.blend', art_source_sha256: sourceSha });
  for (const tier of ['player', 'race']) {
    for (const [key, value] of Object.entries(currentFields(variants[tier]))) car[`${tier}_${key}`] = value;
    car[`${tier}_surfaces`] = variants[tier].surfaces; car[`${tier}_unique_meshes`] = variants[tier].unique_meshes;
  }
  manifest.assemblies ||= [];
  for (const [filename, metrics] of Object.entries(assemblies)) {
    const match = /^(engine|gearing|suspension|chassis|brakes|vehicle)(?:-tier([12]))?\.glb$/.exec(filename);
    if (!match) throw Error(`Unexpected Aurora assembly: ${filename}`);
    const [, section, tierText] = match, tier = Number(tierText || 0);
    let entry = manifest.assemblies.find(item => item.id === 'aurora' && item.section === section && item.tier === tier);
    if (!entry) { entry = { id: 'aurora', section, tier, path: `res://assets/assemblies/aurora/${filename}` }; manifest.assemblies.push(entry); }
    delete entry.refinement; Object.assign(entry, currentFields(metrics), { art_source_sha256: sourceSha });
  }
  return manifest;
}

function nativeCatalogCompatibility(metrics, car, allowLegacy) {
  const geometry = metrics.vehicle_geometry;
  if (!geometry || typeof geometry !== 'object' || metrics.geometry_contract_count !== 1) {
    if (allowLegacy && metrics.geometry_contract_count === 0) return { status: 'legacy_unverified', checked_fields: 0,
      warning: 'Existing legacy source has no vehicle_geometry; native-physics compatibility is unverified.' };
    return { status: 'mismatch', checked_fields: 0, mismatches: [{ field: 'vehicle_geometry',
      exported: metrics.geometry_contract_count ? 'ambiguous or invalid' : 'missing', catalog: 'one complete contract required' }] };
  }
  const values = [
    ['length', geometry.length, car?.body?.L], ['width', geometry.width, car?.body?.W],
    ['wheelbase', geometry.wheelbase, car?.phys?.wb], ['track', geometry.track, car?.body?.track],
    ['wheel_radius', geometry.wheel_radius, car?.body?.wheelR], ['steer_limit_deg', geometry.steer_limit_deg, car?.phys?.steer],
  ];
  const mismatches = values.filter(([, actual, expected]) => typeof actual !== 'number' || !Number.isFinite(actual)
    || typeof expected !== 'number' || !Number.isFinite(expected) || Math.abs(actual - expected) > 1e-5)
    .map(([field, exported, catalog]) => ({ field, exported, catalog }));
  return { status: mismatches.length ? 'mismatch' : 'match', checked_fields: 6, tolerance: 1e-5,
    values: Object.fromEntries(values.map(([field, exported, catalog]) => [field, { exported, catalog }])), mismatches };
}

function runCommand(step) {
  const result = spawnSync(step.executable, step.args, { cwd: step.cwd, windowsHide: true,
    ...(step.capture ? { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 } : { stdio: 'inherit' }) });
  if (step.capture) return result;
  if (result.error) throw result.error;
  if (result.status !== 0) throw Error(`${step.id} failed (${result.status ?? result.signal ?? 'no exit status'})`);
}

async function nativeGate(step, run) {
  let child;
  try { child = await run(step); }
  catch (error) { child = { error }; }
  const output = String(child?.stdout || '') + '\n' + String(child?.stderr || '');
  await fs.writeFile(step.log, output + (child?.error ? '\n' + child.error.message : ''));
  const diagnostics = output.split(/\r?\n/).filter(line => /(?:SCRIPT\s+ERROR|\bERROR):/i.test(line));
  if (step.id === 'native-cabin') {
    let report, issue = '', count = 0;
    try {
      report = JSON.parse(output.split(/\r?\n/).filter(line => line.startsWith('CABIN_VISIBILITY ')).at(-1)?.slice(17) || 'null');
      for (const name of ['floor','door_-1','door_1','roof','rear','windshield_header','roof_shoulder','rear_header']) {
        const group = report?.groups?.[name];
        if (!Number.isInteger(group?.samples) || group.samples <= 0 || group.misses !== 0) throw Error('missing or leaking cabin region: ' + name);
        count += group.samples;
      }
      if (report.failures !== 0) throw Error('cabin visibility reported failures');
    } catch (error) { issue = error.message; }
    const error = child?.error?.message || (child?.status !== 0 ? `exit ${child?.status ?? child?.signal ?? 'missing status'}` : '')
      || (diagnostics.length ? diagnostics.join('\n') : '') || issue;
    return { name: step.id, status: error ? 'fail' : 'pass', log: step.log, executable: step.executable,
      args: step.args, exit_status: child?.status ?? null, checks: count, failures: report?.failures ?? null,
      diagnostics, ...(error ? { error } : {}) };
  }
  const pattern=step.id==='native-mirror-optics'
    ? /MIRROR_SOURCE_OPTICS_TEST\s+(\d+)\s+checks,\s+(\d+)\s+failures/g
    : /VEHICLE_GEOMETRY_TEST\s+(\d+)\s+checks,\s+(\d+)\s+failures/g;
  const summaries = [...output.matchAll(pattern)];
  const summary = summaries.at(-1);
  const error = child?.error?.message || (child?.status !== 0 ? `exit ${child?.status ?? child?.signal ?? 'missing status'}` : '')
    || (diagnostics.length ? diagnostics.join('\n') : '')
    || (!summary || Number(summary[1]) <= 0 || summaries.some(item => Number(item[2]) !== 0) ? 'missing or failing geometry-test success summary' : '');
  return { name: step.id, status: error ? 'fail' : 'pass', log: step.log, executable: step.executable,
    args: step.args, exit_status: child?.status ?? null, checks: summary ? Number(summary[1]) : 0,
    failures: summary ? Number(summary[2]) : null, diagnostics, ...(error ? { error } : {}) };
}
function partialCoverage(value, at = 'coverage', found = []) {
  if (!value || typeof value !== 'object') return found;
  if (value.status === 'partial') found.push(at);
  for (const [key, child] of Object.entries(value)) if (child && typeof child === 'object') partialCoverage(child, `${at}.${key}`, found);
  return found;
}
function gate(report, name) {
  if (report.ok !== true || (report.errors?.length || 0)) throw Error(`${name} reported blockers`);
  return { name, warnings: report.warnings || [], partial_coverage: partialCoverage(report.coverage) };
}
async function optionalTree(source, destination) {
  if (!source) return [];
  const files = [];
  for (const entry of await fs.readdir(source, { withFileTypes: true })) {
    const from = path.join(source, entry.name), to = path.join(destination, entry.name);
    if (entry.isDirectory()) files.push(...await optionalTree(from, to));
    else if (entry.isFile()) files.push({ from, to });
    else throw Error(`Optional artifact is not a regular file/directory: ${from}`);
  }
  return files;
}

/** Prepare all target files before promotion; rollback changed assets on a rename failure. */
async function stageInstall(files, buildId) {
  const staged = [];
  let recoveryRequired = false;
  try {
    for (const file of files) {
      await fs.mkdir(path.dirname(file.to), { recursive: true });
      const prefix = path.join(path.dirname(file.to), `.aurora-${buildId}-${randomUUID()}`);
      const item = { ...file, staged: prefix + '.tmp', rollback: prefix + '.prior', existed: existsSync(file.to) };
      staged.push(item);
      if (file.from) await fs.copyFile(file.from, item.staged); else await fs.writeFile(item.staged, file.bytes);
      if (item.existed) await fs.copyFile(file.to, item.rollback);
    }
    return {
      async commit() {
        const changed = [];
        try { for (const item of staged) { await fs.rename(item.staged, item.to); changed.push(item); } }
        catch (error) {
          const failures = [];
          for (const item of changed.reverse()) {
            try { if (item.existed) await fs.rename(item.rollback, item.to); else await fs.unlink(item.to); }
            catch (restoreError) { failures.push(restoreError); }
          }
          if (failures.length) {
            recoveryRequired = true;
            throw new AggregateError([error, ...failures], `Asset rollback needs recovery; retained .prior files beside targets: ${staged.map(item => item.rollback).join(', ')}`);
          }
          throw error;
        }
      },
      async cleanup() { if (!recoveryRequired) for (const item of staged) for (const name of [item.staged, item.rollback]) await fs.rm(name, { force: true }); },
    };
  } catch (error) {
    for (const item of staged) for (const name of [item.staged, item.rollback]) await fs.rm(name, { force: true }).catch(() => {});
    throw error;
  }
}

async function prepareSourceRecovery(plan, promotedSha) {
  const directory = path.join(plan.runDirectory, 'source-recovery');
  await fs.mkdir(directory, { recursive: true });
  const context = { priorSha: plan.expectedMasterSha, promotedSha, attempted: false,
    manifestExisted: false, manifestSnapshot: null, manifestBeforeSha: null, promotedManifestSha: null };
  try {
    const bytes = await fs.readFile(plan.sourceManifest);
    context.manifestExisted = true;
    context.manifestSnapshot = path.join(directory, 'source-manifest.before');
    context.manifestBeforeSha = digest(bytes);
    await fs.writeFile(context.manifestSnapshot, bytes, { flag: 'wx' });
  } catch (error) { if (error.code !== 'ENOENT') throw error; }
  await fs.writeFile(path.join(directory, 'snapshot.json'), JSON.stringify({ prior_master_sha256: context.priorSha,
    promoted_master_sha256: promotedSha, source_manifest_existed: context.manifestExisted,
    source_manifest_snapshot: context.manifestSnapshot, source_manifest_sha256: context.manifestBeforeSha }, null, 2) + '\n');
  context.checkedCandidate = path.join(directory, 'checked-candidate.blend');
  await fs.copyFile(plan.source, context.checkedCandidate, constants.COPYFILE_EXCL);
  if (await fileHash(context.checkedCandidate) !== promotedSha || await fileHash(plan.source) !== promotedSha) throw Error('Source changed while sealing the checked promotion candidate');
  return context;
}

/** Conditional recovery across separate source/assets operations; never a global atomic commit. */
async function recoverPromotedSource(plan, context, originalError) {
  const record = { global_atomic: false, status: 'needs_manual_recovery', original_error: originalError.message,
    prior_master_sha256: context.priorSha, promoted_master_sha256: context.promotedSha,
    source_manifest_snapshot: context.manifestSnapshot, source_manifest_previously_existed: context.manifestExisted,
    history_path: path.join(plan.history, path.parse(plan.master).name + '.' + context.priorSha + '.blend'),
    master_restored: false, source_manifest_restored: false, temporary_paths: [], notes: [] };
  let lock, manifestChanged = false, promotedManifestStage, priorManifestStage, stagedMaster;
  const masterLock = plan.master + '.promotion.lock';
  async function currentSha(filename) {
    try { return await fileHash(filename); } catch (error) { if (error.code === 'ENOENT') return null; throw error; }
  }
  async function guard(promotedManifestSha) {
    if (await currentSha(plan.master) !== context.promotedSha) {
      const error = Error('Master changed after promotion; artist save was preserved');
      error.recoveryStatus = 'preserved_intervening_edit'; throw error;
    }
    if (await currentSha(plan.sourceManifest) !== promotedManifestSha) {
      const error = Error('Source manifest changed after promotion; artist metadata was preserved');
      error.recoveryStatus = 'preserved_intervening_manifest_edit'; throw error;
    }
  }
  try {
    record.current_master_sha256 = await currentSha(plan.master);
    if (record.current_master_sha256 !== context.promotedSha) {
      record.status = record.current_master_sha256 === context.priorSha ? 'not_required' : 'preserved_intervening_edit';
      record.notes.push('Master is not our promoted version; master and source manifest were left untouched.');
    } else {
      // Shares the same exclusive lock as asset_sources.py; unrelated application saves
      // still require the immediately-before-rename hash checks below.
      lock = await fs.open(masterLock, 'wx');
      const manifestBytes = await fs.readFile(plan.sourceManifest);
      const manifestSha = digest(manifestBytes);
      if (context.promotedManifestSha && manifestSha !== context.promotedManifestSha) {
        const error = Error('Source manifest changed after promotion; artist metadata was preserved');
        error.recoveryStatus = 'preserved_intervening_manifest_edit'; throw error;
      }
      const receipt = JSON.parse(manifestBytes.toString('utf8'));
      if (receipt.master_sha256 !== context.promotedSha || receipt.previous_master_sha256 !== context.priorSha
        || !receipt.history_path || path.resolve(receipt.history_path) !== path.resolve(record.history_path)) {
        throw Error('Source promotion receipt does not match the guarded history; manual recovery required');
      }
      if (await fileHash(record.history_path) !== context.priorSha) throw Error('Prior source history SHA256 verification failed');
      const prefix = path.join(path.dirname(plan.master), '.aurora-source-restore-' + randomUUID());
      stagedMaster = prefix + '.blend.tmp';
      record.temporary_paths.push(stagedMaster);
      await fs.copyFile(record.history_path, stagedMaster, constants.COPYFILE_EXCL);
      if (await fileHash(stagedMaster) !== context.priorSha) throw Error('Staged prior source SHA256 verification failed');
      const manifestPrefix = path.join(path.dirname(plan.sourceManifest), '.aurora-manifest-restore-' + randomUUID());
      promotedManifestStage = manifestPrefix + '.promoted.tmp';
      record.temporary_paths.push(promotedManifestStage);
      await fs.writeFile(promotedManifestStage, manifestBytes, { flag: 'wx' });
      if (context.manifestExisted) {
        const priorBytes = await fs.readFile(context.manifestSnapshot);
        if (digest(priorBytes) !== context.manifestBeforeSha) throw Error('Prior source manifest snapshot SHA256 verification failed');
        priorManifestStage = manifestPrefix + '.prior.tmp';
        record.temporary_paths.push(priorManifestStage);
        await fs.writeFile(priorManifestStage, priorBytes, { flag: 'wx' });
      }
      await guard(manifestSha);
      if (context.manifestExisted) await fs.rename(priorManifestStage, plan.sourceManifest);
      else await fs.unlink(plan.sourceManifest);
      manifestChanged = true;
      // No portable filesystem provides a CAS rename against an unrelated writer.
      // Refuse an intervening artist save even if it happened during manifest restore.
      if (await currentSha(plan.master) !== context.promotedSha) {
        const error = Error('Master changed during recovery; artist save was preserved');
        error.recoveryStatus = 'preserved_intervening_edit'; throw error;
      }
      await fs.rename(stagedMaster, plan.master);
      record.master_restored = true;
      record.source_manifest_restored = true;
      record.current_master_sha256 = await currentSha(plan.master);
      if (record.current_master_sha256 !== context.priorSha) throw Error('Master changed after recovery; inspect retained history');
      record.status = 'restored';
      record.notes.push('Verified prior source and exact prior manifest state restored after asset installation failed.');
      for (const filename of record.temporary_paths) await fs.rm(filename, { force: true }).catch(error => record.notes.push('Temporary cleanup failed: ' + error.message));
    }
  } catch (error) {
    record.status = error.recoveryStatus || 'needs_manual_recovery';
    record.notes.push(error.message);
    if (manifestChanged && !record.master_restored) {
      try {
        const expectedManifest = context.manifestExisted ? context.manifestBeforeSha : null;
        if (await currentSha(plan.sourceManifest) === expectedManifest) await fs.rename(promotedManifestStage, plan.sourceManifest);
        else record.notes.push('Another manifest edit was retained during recovery; no overwrite attempted.');
      } catch (restoreError) { record.notes.push('Promoted manifest recovery also failed: ' + restoreError.message); }
    }
    record.notes.push('History, prior manifest snapshot and remaining temporary recovery copies were retained.');
  } finally {
    if (lock) {
      await lock.close().catch(error => record.notes.push('Lock close failed: ' + error.message));
      await fs.rm(masterLock).catch(error => record.notes.push('Lock cleanup failed: ' + error.message));
    }
  }
  record.recorded_utc = new Date().toISOString();
  try { await fs.writeFile(plan.recoveryReport, JSON.stringify(record, null, 2) + '\n'); }
  catch (error) { record.notes.push('Recovery note could not be written: ' + error.message); }
  return record;
}

/** This explicit entry alone performs work; the external command runner is injectable. */
export async function runBuild(plan, { run = runCommand } = {}) {
  await fs.mkdir(plan.qaDirectory, { recursive: true });
  const result = { installed: false, native_project_installed: false, car: 'aurora', source: plan.source,
    candidate_retained: plan.regenerate || plan.inputCandidate ? plan.candidateDirectory : null, run_directory: plan.runDirectory,
    candidate_input: plan.inputCandidate, global_atomic: false,
    qa_status: 'pending', warnings: [], partial_coverage: [], checks: [] };
  const hasNativeProject = existsSync(plan.nativeProject);
  result.native_geometry_gate = { required: plan.install && hasNativeProject,
    status: plan.install && hasNativeProject ? 'pending' : 'skipped', checks: [],
    ...(!plan.install ? { reason: 'Candidate-only review: factory native physics gate skipped for geometry variants.' }
      : !hasNativeProject ? { reason: 'No native project exists in this checkout.' } : {}) };
  let installation, sourceRecovery;
  try {
    if (plan.promote && await fileHash(plan.master) !== plan.expectedMasterSha) throw Error('Before-generation master SHA256 mismatch; authored source preserved');
    let params = null;
    try { params = await readJson(plan.parameters); }
    catch (error) { if (plan.regenerate || error.code !== 'ENOENT') throw error; }
    const paramsSha = existsSync(plan.parameters) ? await fileHash(plan.parameters) : null;
    if (plan.inputCandidate) {
      if (!(await fs.stat(plan.inputCandidate)).isFile()) throw Error('Candidate must be a readable regular file');
      const inputSha = await fileHash(plan.inputCandidate);
      await fs.mkdir(plan.candidateDirectory, { recursive: true });
      await fs.copyFile(plan.inputCandidate, plan.source, constants.COPYFILE_EXCL);
      if (await fileHash(plan.source) !== inputSha || await fileHash(plan.inputCandidate) !== inputSha) throw Error('Candidate changed while staging');
      result.candidate_input_sha256 = inputSha;
    }
    let sourceSha;
    for (const step of plan.steps) {
      if (step.id.startsWith('native-')) {
        if (!result.native_geometry_gate.required) continue;
        const check = await nativeGate(step, run);
        result.native_geometry_gate.checks.push(check);
        if (check.status !== 'pass') {
          result.native_geometry_gate.status = 'fail';
          throw Error(`Native ${step.id} failed: ${check.error}; retained log ${check.log}`);
        }
        if (step.id === 'native-workshop') result.native_geometry_gate.status = 'pass';
        continue;
      }
      await run(step);
      if (step.id === 'source-select') sourceSha = await fileHash(plan.source);
      if (step.id === 'blender-qa') result.checks.push(gate(await readJson(plan.blenderQaReport), 'Blender source'));
      if (step.id.startsWith('geometry-qa:')) {
        const file = plan.geometryFiles.find(item => 'geometry-qa:' + item.name === step.id);
        result.checks.push(gate(await readJson(file.report), file.name));
      }
    }
    if (sourceSha !== await fileHash(plan.source)) throw Error('Source changed during QA/export; no installation performed');
    if (plan.inputCandidate && await fileHash(plan.inputCandidate) !== result.candidate_input_sha256) throw Error('Candidate input changed during QA/export; no installation performed');
    if (paramsSha !== (existsSync(plan.parameters) ? await fileHash(plan.parameters) : null)) throw Error('Parameters changed during generation/export');
    result.source_sha256 = sourceSha;
    result.warnings = result.checks.flatMap(check => check.warnings.map(issue => ({ check: check.name, issue })));
    result.partial_coverage = result.checks.flatMap(check => check.partial_coverage.map(scope => ({ check: check.name, scope })));
    result.qa_status = result.warnings.length || result.partial_coverage.length ? 'review' : 'pass';
    if (hasNativeProject && !plan.install) {
      result.qa_status = 'review';
      result.warnings.push({ check: 'native_geometry', issue: { code: 'native_physics_skipped', message: result.native_geometry_gate.reason } });
    }
    const metrics = {};
    for (const file of plan.geometryFiles) metrics[file.name] = glbMetrics(await fs.readFile(file.file));
    result.variants = { full: metrics['aurora.glb'], player: metrics['aurora-player.glb'], race: metrics['aurora-race.glb'] };
    const assemblies = Object.fromEntries(Object.entries(metrics).filter(([name]) => name.startsWith('assemblies/')).map(([name, value]) => [path.basename(name), value]));
    result.assemblies = assemblies;
    if (plan.install) {
      const files = plan.geometryFiles.map(file => ({ from: file.file, to: path.join(plan.sourceDirectory, 'export', file.name) }));
      const hasNative = existsSync(plan.nativeManifest);
      if (hasNative) {
        const previousManifest = await readJson(plan.nativeManifest);
        const previousCar = previousManifest.cars?.find(car => car.id === 'aurora');
        const ordinary = !plan.inputCandidate && !plan.regenerate && !plan.promote;
        const allowLegacy = ordinary && (Number(previousCar?.art_revision || 2) < 3
          || (previousCar?.native_catalog_compatibility?.status === 'legacy_unverified' && previousCar.art_source_sha256 === sourceSha));
        const catalog = await readJson(plan.nativeCatalog);
        result.native_catalog_sha256 = await fileHash(plan.nativeCatalog);
        result.native_catalog_compatibility = nativeCatalogCompatibility(result.variants.full,
          catalog.cars?.find(car => car.id === 'aurora'), allowLegacy);
        if (result.native_catalog_compatibility.status === 'mismatch') throw Error('Native catalog mismatch: '
          + result.native_catalog_compatibility.mismatches.map(item => `${item.field} exported=${item.exported} catalog=${item.catalog}`).join('; '));
        if (result.native_catalog_compatibility.status === 'legacy_unverified') {
          result.warnings.push({ check: 'native_catalog', issue: { code: 'legacy_vehicle_geometry_missing',
            message: result.native_catalog_compatibility.warning } });
          result.qa_status = 'review';
        }
        const manifest = updateAssetManifest(previousManifest, result.variants, assemblies, sourceSha);
        manifest.cars.find(car => car.id === 'aurora').native_catalog_compatibility = result.native_catalog_compatibility;
        for (const file of plan.geometryFiles) files.push({ from: file.file, to: path.join(plan.assets,
          file.name.startsWith('assemblies/') ? 'assemblies/aurora/' + path.basename(file.name) : 'cars/' + file.name) });
        files.push({ bytes: Buffer.from(JSON.stringify(manifest, null, 2) + '\n'), to: plan.nativeManifest });
      }
      files.push(...await optionalTree(plan.textures, path.join(plan.sourceDirectory, 'textures')),
        ...await optionalTree(plan.previews, path.join(plan.sourceDirectory, 'previews')));
      const detailReport=path.join(plan.runDirectory,'delivery-detail-report.json');
      await fs.writeFile(detailReport,JSON.stringify(createDetailReport(result.variants,sourceSha,
        await readJson(plan.blenderQaReport)),null,2)+'\n');
      files.push({from:detailReport,to:path.join(plan.sourceDirectory,'detail-report.json')});
      installation = await stageInstall(files, plan.buildId);
      if (sourceSha !== await fileHash(plan.source)) throw Error('Source changed during install staging; no installation performed');
      if (plan.inputCandidate && await fileHash(plan.inputCandidate) !== result.candidate_input_sha256) throw Error('Candidate input changed during install staging; no installation performed');
      if (result.native_catalog_sha256 && await fileHash(plan.nativeCatalog) !== result.native_catalog_sha256) throw Error('Native catalog changed during install staging; installation refused');
      if (plan.promote) {
        const metadata = { ...(plan.regenerate ? { generator: 'aurora_remodel.py', generator_params: params }
          : { source_kind: 'reviewed_candidate', candidate_input: plan.inputCandidate, candidate_input_sha256: result.candidate_input_sha256 }),
          blender: plan.blender, qa_report: plan.report };
        sourceRecovery = await prepareSourceRecovery(plan, sourceSha);
        if (plan.inputCandidate && await fileHash(plan.inputCandidate) !== result.candidate_input_sha256) throw Error('Candidate input changed before promotion');
        sourceRecovery.attempted = true;
        await run({ id: 'promote', executable: plan.python, cwd: plan.tools, args: [path.join(plan.tools, 'asset_sources.py'),
          'promote', sourceRecovery.checkedCandidate, plan.master, '--expected-master-sha256', plan.expectedMasterSha,
          '--history-dir', plan.history, '--source-manifest', plan.sourceManifest, '--metadata', JSON.stringify(metadata)] });
        if (await fileHash(plan.master) !== sourceSha) throw Error('Promoted source SHA256 does not match the checked candidate');
        sourceRecovery.promotedManifestSha = await fileHash(plan.sourceManifest);
        result.source_promotion = await readJson(plan.sourceManifest);
        result.source_promoted = true;
        if (await fileHash(plan.source) !== sourceSha || (plan.inputCandidate
          && await fileHash(plan.inputCandidate) !== result.candidate_input_sha256)) throw Error('Source changed during promotion; asset installation refused');
      }
      await installation.commit();
      result.installed = true; result.native_project_installed = hasNative;
    }
    await fs.writeFile(plan.report, JSON.stringify(result, null, 2) + '\n');
    return result;
  } catch (error) {
    result.qa_status = 'fail'; result.error = error.message;
    if (sourceRecovery?.attempted && !result.installed) {
      result.source_recovery = await recoverPromotedSource(plan, sourceRecovery, error);
      if (result.source_recovery.status === 'restored') {
        result.source_promoted = false;
        result.source_restored = true;
      }
    }
    await fs.writeFile(plan.report, JSON.stringify(result, null, 2) + '\n').catch(() => {});
    error.buildResult = result;
    throw error;
  } finally { if (installation) await installation.cleanup(); }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { console.log(JSON.stringify(await runBuild(createBuildPlan(process.argv.slice(2))))); }
  catch (error) { console.error(JSON.stringify(error.buildResult || { installed: false, error: error.message })); process.exitCode = 1; }
}
