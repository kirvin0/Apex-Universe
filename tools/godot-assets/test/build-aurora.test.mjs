import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { createBuildPlan, glbMetrics, updateAssetManifest, runBuild } from '../build_aurora.mjs';

const planFor = (argv = [], extra = {}) => createBuildPlan(argv, {
  repoRoot: path.resolve('fixture-repo'), env: {}, buildId: 'test-run', exists: () => false, ...extra,
});

const defaultGeometry = { schema_version: 1, length: 4.115, width: 1.79, wheelbase: 2.5,
  track: 1.545, wheel_radius: .33, steer_limit_deg: 49 };
const defaultCatalog = { cars: [{ id: 'aurora', body: { L: 4.115, W: 1.79, wheelR: .33, track: 1.545 }, phys: { wb: 2.5, steer: 49 } }] };

function triangleGlb(construction = defaultGeometry) {
  const binary = Buffer.alloc(44);
  [0, 0, 0, 1, 0, 0, 0, 1, 0].forEach((v, i) => binary.writeFloatLE(v, i * 4));
  [0, 1, 2].forEach((v, i) => binary.writeUInt16LE(v, 36 + i * 2));
  const json = {
    asset: { version: '2.0' }, buffers: [{ byteLength: 44 }],
    bufferViews: [{ buffer: 0, byteOffset: 0, byteLength: 36 }, { buffer: 0, byteOffset: 36, byteLength: 6 }],
    accessors: [{ bufferView: 0, componentType: 5126, type: 'VEC3', count: 3 },
      { bufferView: 1, componentType: 5123, type: 'SCALAR', count: 3 }],
    meshes: [{ primitives: [0, 1].map(() => ({ attributes: { POSITION: 0 }, indices: 1, material: 0 })) }],
    nodes: [{ mesh: 0, translation: [1, 0, 0], ...(construction ? { extras: { vehicle_geometry: construction } } : {}) },
      { mesh: 0, translation: [0, 2, 0] }],
    materials: [{ name: 'paint' }], textures: [{}], images: [{}],
    scenes: [{ nodes: [0, 1] }], scene: 0,
  };
  let text = Buffer.from(JSON.stringify(json));
  text = Buffer.concat([text, Buffer.alloc((4 - text.length % 4) % 4, 32)]);
  const header = Buffer.alloc(20);
  header.writeUInt32LE(0x46546c67); header.writeUInt32LE(2, 4);
  header.writeUInt32LE(28 + text.length + binary.length, 8);
  header.writeUInt32LE(text.length, 12); header.writeUInt32LE(0x4e4f534a, 16);
  const binHeader = Buffer.alloc(8); binHeader.writeUInt32LE(binary.length); binHeader.writeUInt32LE(0x004e4942, 4);
  return Buffer.concat([header, text, binHeader, binary]);
}

test('ordinary plan reads the authored master and contains no generation or promotion', () => {
  const plan = planFor();
  assert.equal(plan.source, path.join(plan.sourceDirectory, 'Aurora-S1.blend'));
  assert.equal(plan.regenerate, false);
  assert.equal(plan.promote, false);
  assert.equal(plan.install, true);
  assert.equal(plan.steps.some(s => ['generate', 'promote'].includes(s.id)), false);
  assert.ok(plan.steps.some(s => s.id === 'blender-qa'));
  assert.ok(plan.steps.some(s => s.id === 'export'));
  assert.equal(plan.geometryFiles.length, 21);
  for (const step of plan.steps.filter(s => s.executable === plan.blender)) {
    assert.ok(step.args.includes('--disable-autoexec'));
    assert.ok(step.args.includes('--python-exit-code'));
  }
});

test('regeneration always targets a separate candidate and does not install by itself', () => {
  const plan = planFor(['--regenerate', '--work=builds']);
  assert.ok(plan.source.startsWith(plan.work + path.sep));
  assert.notEqual(plan.source, plan.master);
  assert.equal(plan.install, false);
  assert.equal(plan.steps.find(s => s.id === 'generate').args.at(-1), plan.parameters);
});

test('promotion cannot begin without an explicit before-snapshot SHA256', () => {
  assert.throws(() => planFor(['--promote-generated']), /expected-master-sha/);
  assert.throws(() => planFor(['--promote-generated', '--expected-master-sha=bad']), /SHA256/);
  const plan = planFor(['--promote-generated', '--expected-master-sha=' + 'a'.repeat(64)]);
  assert.equal(plan.regenerate, true);
  assert.equal(plan.install, true);
  assert.equal(plan.expectedMasterSha, 'a'.repeat(64));
});

test('explicit binary, then environment, then verified portable default can be selected', () => {
  assert.equal(planFor(['--blender=custom']).blender, 'custom');
  assert.equal(planFor([], { env: { BLENDER_BIN: 'env-bin' } }).blender, 'env-bin');
  assert.equal(planFor([], { exists: () => true }).blender,
    String.raw`D:\APEX-Tools\Blender\5.3.0\blender-5.3.0-windows-x64\blender.exe`);
  assert.equal(planFor().blender, 'blender');
});

test('generic Blender argument from build.mjs still discovers the verified portable runtime', () => {
  assert.equal(planFor(['--blender=blender'], { exists: () => true }).blender,
    String.raw`D:\APEX-Tools\Blender\5.3.0\blender-5.3.0-windows-x64\blender.exe`);
});

test('actual GLB metrics count mesh instances, unique meshes and surfaces separately', () => {
  const bytes = triangleGlb(); const result = glbMetrics(bytes);
  assert.equal(result.meshes, 2); assert.equal(result.unique_meshes, 1);
  assert.equal(result.surfaces, 4); assert.equal(result.triangles, 4);
  assert.equal(result.vertices, 12); assert.equal(result.materials, 1);
  assert.equal(result.file_sha256, createHash('sha256').update(bytes).digest('hex'));
  assert.deepEqual(result.bounds, { min: [0, 0, 0], max: [2, 3, 0] });
  assert.throws(() => glbMetrics(bytes.subarray(0, 30)), /GLB|Truncated/);
});

test('manifest metrics replace stale source counts, revision and every tier hash', () => {
  const metrics = glbMetrics(triangleGlb());
  const original = { cars: [{ id: 'aurora', name: 'Keep name', meshes: 999, triangles: 999,
    vertices: 999, materials: 999, textures: 999, exported_unique_meshes: 999,
    player_surfaces: 999, race_surfaces: 999, art_revision: 2, refinement: { stale: true } }],
  assemblies: [{ id: 'aurora', section: 'engine', tier: 0, path: 'res://assets/assemblies/aurora/engine.glb', meshes: 999 }],
  other: 'retained' };
  const manifest = updateAssetManifest(original, { full: metrics, player: metrics, race: metrics }, { 'engine.glb': metrics }, 'source-hash');
  const car = manifest.cars[0];
  assert.equal(car.meshes, 2); assert.equal(car.triangles, 4); assert.equal(car.vertices, 12);
  assert.equal(car.exported_unique_meshes, 1); assert.equal(car.player_surfaces, 4);
  assert.equal(car.race_surfaces, 4); assert.equal(car.art_revision, 3);
  assert.equal(car.player_file_sha256, metrics.file_sha256);
  assert.equal(car.race_file_sha256, metrics.file_sha256);
  assert.equal(car.refinement, undefined); assert.equal(car.name, 'Keep name');
  assert.equal(original.cars[0].meshes, 999); assert.equal(manifest.other, 'retained');
  assert.equal(manifest.assemblies[0].meshes, 2);
});

async function fixture(t, args = []) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'aurora-wrapper-'));
  t.after(() => fs.rm(root, { recursive: true, force: true }));
  const plan = planFor(typeof args === 'function' ? args(root) : args, { repoRoot: root });
  await fs.mkdir(plan.sourceDirectory, { recursive: true });
  await fs.writeFile(plan.master, 'authored master must stay');
  await fs.writeFile(plan.parameters, '{}');
  await fs.mkdir(path.dirname(plan.nativeManifest), { recursive: true });
  await fs.writeFile(plan.nativeManifest, JSON.stringify({ cars: [{ id: 'aurora', meshes: 999 }], assemblies: [] }));
  await fs.writeFile(path.join(root, 'games/apex-grand-prix-godot/project.godot'), '; native fixture');
  const catalogFile = path.join(root, 'games/apex-grand-prix-godot/data/catalog.json');
  await fs.mkdir(path.dirname(catalogFile), { recursive: true });
  await fs.writeFile(catalogFile, JSON.stringify(defaultCatalog));
  const target = path.join(plan.assets, 'cars/aurora.glb');
  await fs.mkdir(path.dirname(target), { recursive: true });
  await fs.writeFile(target, 'old installed asset');
  const calls = [];
  async function fakeRun(step) {
    calls.push(step.id);
    if (step.id === 'generate') {
      await fs.mkdir(plan.candidateDirectory, { recursive: true });
      await fs.writeFile(plan.source, 'new generated candidate');
    }
    if (step.id === 'blender-qa') await fs.writeFile(plan.blenderQaReport, JSON.stringify({ ok: true, errors: [], warnings: [] }));
    if (step.id === 'export' || step.id === 'export-assemblies') for (const file of plan.geometryFiles.filter(file =>
      step.id === 'export' ? !file.name.startsWith('assemblies/') : file.name.startsWith('assemblies/'))) {
      await fs.mkdir(path.dirname(file.file), { recursive: true }); await fs.writeFile(file.file, triangleGlb());
    }
    if (step.id === 'native-cabin') return { status: 0, stdout: 'CABIN_VISIBILITY ' + JSON.stringify({failures:0,groups:Object.fromEntries(['floor','door_-1','door_1','roof','rear','windshield_header','roof_shoulder','rear_header'].map(name=>[name,{samples:20,misses:0}]))})+'\n',stderr:'' };
    if (step.id === 'native-mirror-optics') return { status:0, stdout:'MIRROR_SOURCE_OPTICS_TEST 18 checks, 0 failures\n', stderr:'' };
    if (step.id.startsWith('native-')) return { status: 0, stdout: 'VEHICLE_GEOMETRY_TEST 123 checks, 0 failures\n', stderr: '' };
    if (step.id.startsWith('geometry-qa:')) {
      const file = plan.geometryFiles.find(f => step.id === 'geometry-qa:' + f.name);
      await fs.writeFile(file.report, JSON.stringify({ ok: true, errors: [], warnings: [], coverage: { self_intersections: { status: 'partial' } } }));
    }
    if (step.id === 'promote') {
      const previous = await fs.readFile(plan.master);
      const previousSha = createHash('sha256').update(previous).digest('hex');
      const promotionCandidate = step.args[2];
      const current = await fs.readFile(promotionCandidate);
      const currentSha = createHash('sha256').update(current).digest('hex');
      await fs.mkdir(plan.history, { recursive: true });
      const historyPath = path.join(plan.history, path.parse(plan.master).name + '.' + previousSha + '.blend');
      await fs.writeFile(historyPath, previous);
      await fs.copyFile(promotionCandidate, plan.master);
      await fs.writeFile(plan.sourceManifest, JSON.stringify({ ok: true, master: plan.master,
        master_sha256: currentSha, candidate_sha256: currentSha,
        previous_master_sha256: previousSha, history_path: historyPath, metadata: {} }));
    }
  }
  return { root, plan, target, calls, fakeRun };
}

test('a failed source gate retains existing source/assets and never exports or installs', async t => {
  const f = await fixture(t);
  await assert.rejects(runBuild(f.plan, { run: async step => { if (step.id === 'blender-qa') throw Error('QA failed'); await f.fakeRun(step); } }), /QA failed/);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  assert.equal(f.calls.includes('export'), false);
  assert.equal(JSON.parse(await fs.readFile(f.plan.report, 'utf8')).installed, false);
});

test('normal build installs checked exports, retains authored master and reports partial coverage', async t => {
  const f = await fixture(t);
  const result = await runBuild(f.plan, { run: f.fakeRun });
  assert.equal(result.installed, true); assert.equal(result.qa_status, 'review');
  assert.ok(result.partial_coverage.length > 0);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.deepEqual(await fs.readFile(f.target), triangleGlb());
  assert.equal(f.calls.includes('generate'), false); assert.equal(f.calls.includes('promote'), false);
  assert.ok(f.calls.includes('detail'));
});

test('the authored detail report is replaced with actual checked export counts and source hash', async t => {
  const f=await fixture(t), target=path.join(f.plan.sourceDirectory,'detail-report.json');
  await fs.writeFile(target,JSON.stringify({revision:2,triangles:628150,named_parts:['obsolete part']}));
  const result=await runBuild(f.plan,{run:f.fakeRun});
  const report=JSON.parse(await fs.readFile(target,'utf8'));
  assert.equal(report.revision,3);
  assert.equal(report.triangles,result.variants.full.triangles);
  assert.equal(report.objects,result.variants.full.meshes);
  assert.equal(report.source_sha256,result.source_sha256);
  assert.equal(report.variants.player.file_sha256,result.variants.player.file_sha256);
  assert.equal(report.variants.race.triangles,result.variants.race.triangles);
  assert.equal(report.named_parts,undefined);
});

test('regeneration without promotion retains a checked candidate and preserves production files', async t => {
  const f = await fixture(t, ['--regenerate']);
  const result = await runBuild(f.plan, { run: f.fakeRun });
  assert.equal(result.installed, false);
  assert.equal(await fs.readFile(f.plan.source, 'utf8'), 'new generated candidate');
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  assert.equal(f.calls.includes('promote'), false);
});

test('any exported geometry blocker prevents promotion and installation after generation', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  await assert.rejects(runBuild(f.plan, { run: async step => {
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
    if (step.id.startsWith('geometry-qa:')) await fs.writeFile(f.plan.geometryFiles[0].report,
      JSON.stringify({ ok: false, errors: [{ code: 'degenerate_triangles' }], warnings: [] }));
  } }), /blockers/);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  assert.equal(f.calls.includes('promote'), false);
  assert.equal(await fs.readFile(f.plan.source, 'utf8'), 'new generated candidate');
});

test('promotion runs only after all gates and installs the exact checked candidate', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  const result = await runBuild(f.plan, { run: f.fakeRun });
  assert.equal(result.source_promoted, true); assert.equal(result.installed, true);
  assert.equal(f.calls.filter(id => id.startsWith('geometry-qa:')).length, 21);
  assert.ok(f.calls.indexOf('promote') > f.calls.indexOf('detail'));
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'new generated candidate');
});

test('a stale before-snapshot hash refuses before generation starts', async t => {
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + '0'.repeat(64)]);
  await assert.rejects(runBuild(f.plan, { run: f.fakeRun }), /SHA256 mismatch/);
  assert.equal(f.calls.length, 0);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
});

test('nonfinite generator parameters fail before invoking any command', async t => {
  const f = await fixture(t, ['--regenerate']);
  await fs.writeFile(f.plan.parameters, '{"radius":1e999}');
  await assert.rejects(runBuild(f.plan, { run: f.fakeRun }), /finite/);
  assert.equal(f.calls.length, 0);
});

test('a failed asset rollback retains recovery copies instead of deleting prior data', async t => {
  const f = await fixture(t);
  const original = fs.rename;
  const failTarget = path.join(f.plan.assets, 'cars/aurora-player.glb');
  let failed = false;
  fs.rename = async (from, to) => {
    if (to === failTarget || (failed && to === f.target && from.endsWith('.prior'))) {
      failed = true; throw Error('synthetic OS rename refusal');
    }
    return original(from, to);
  };
  try { await assert.rejects(runBuild(f.plan, { run: f.fakeRun }), /recovery/); }
  finally { fs.rename = original; }
  const names = await fs.readdir(path.dirname(f.target));
  const backups = names.filter(name => name.endsWith('.prior'));
  assert.ok(backups.length, 'Prior installed data must survive a rollback failure');
  assert.ok((await Promise.all(backups.map(name => fs.readFile(path.join(path.dirname(f.target), name), 'utf8'))))
    .includes('old installed asset'));
});

test('an artist save during install staging refuses stale exported assets', async t => {
  const f = await fixture(t), original = fs.copyFile;
  let edited = false;
  fs.copyFile = async (from, to, ...rest) => {
    if (!edited && to.endsWith('.tmp')) { edited = true; await fs.writeFile(f.plan.master, 'artist saved while staging'); }
    return original(from, to, ...rest);
  };
  try { await assert.rejects(runBuild(f.plan, { run: f.fakeRun }), /Source changed/); }
  finally { fs.copyFile = original; }
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'artist saved while staging');
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
});

test('post-install report I/O failure exposes that assets already installed', async t => {
  const f = await fixture(t), original = fs.writeFile;
  fs.writeFile = async (filename, ...rest) => {
    if (filename === f.plan.report) throw Error('report disk refusal');
    return original(filename, ...rest);
  };
  try {
    await assert.rejects(runBuild(f.plan, { run: f.fakeRun }), error => {
      assert.equal(error.buildResult?.installed, true);
      return /report disk refusal/.test(error.message);
    });
  } finally { fs.writeFile = original; }
  assert.deepEqual(await fs.readFile(f.target), triangleGlb());
});

test('existing artist candidate plans never invoke the generator and conflict with regeneration', () => {
  const candidate = path.resolve('artist-reviewed.blend');
  const plan = planFor(['--candidate', candidate]);
  assert.equal(plan.inputCandidate, candidate);
  assert.equal(plan.regenerate, false);
  assert.equal(plan.install, false);
  assert.equal(plan.steps.some(step => step.id === 'generate'), false);
  assert.ok(plan.source.startsWith(plan.runDirectory + path.sep));
  assert.throws(() => planFor(['--candidate', candidate, '--regenerate']), /conflict|cannot combine/);
  assert.throws(() => planFor(['--candidate', candidate, '--promote-generated']), /expected-master-sha/);
});

test('candidate-only review stages exact manually edited bytes without modifying source or master', async t => {
  const f = await fixture(t, root => ['--candidate', path.join(root, 'artist-reviewed.blend')]);
  const original = Buffer.from('artist sculpt and hand-painted changes');
  await fs.writeFile(f.plan.inputCandidate, original);
  const result = await runBuild(f.plan, { run: f.fakeRun });
  assert.equal(result.installed, false);
  assert.deepEqual(await fs.readFile(f.plan.inputCandidate), original);
  assert.deepEqual(await fs.readFile(f.plan.source), original);
  assert.equal(result.source_sha256, createHash('sha256').update(original).digest('hex'));
  assert.equal(result.candidate_input_sha256, result.source_sha256);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  assert.equal(f.calls.includes('generate'), false);
});

test('promotion installs the exact reviewed artist candidate after every gate', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, root => ['--candidate', path.join(root, 'artist-reviewed.blend'),
    '--promote-generated', '--expected-master-sha', expected]);
  await fs.writeFile(f.plan.inputCandidate, 'reviewed manual candidate');
  const result = await runBuild(f.plan, { run: f.fakeRun });
  assert.equal(result.installed, true);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'reviewed manual candidate');
  assert.equal(await fs.readFile(f.plan.inputCandidate, 'utf8'), 'reviewed manual candidate');
  assert.equal(f.calls.includes('generate'), false);
  assert.equal(f.calls.filter(id => id.startsWith('geometry-qa:')).length, 21);
  assert.ok(f.calls.indexOf('promote') > f.calls.indexOf('detail'));
});

test('an artist edit of the input candidate after QA refuses promotion without overwriting it', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, root => ['--candidate', path.join(root, 'artist-reviewed.blend'),
    '--promote-generated', '--expected-master-sha', expected]);
  await fs.writeFile(f.plan.inputCandidate, 'reviewed manual candidate');
  await assert.rejects(runBuild(f.plan, { run: async step => {
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
    if (step.id === 'detail') await fs.writeFile(f.plan.inputCandidate, 'later artist save');
  } }), /candidate.*changed|Candidate.*changed/);
  assert.equal(await fs.readFile(f.plan.inputCandidate, 'utf8'), 'later artist save');
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.equal(f.calls.includes('promote'), false);
});

test('an asset install failure restores prior promoted master and exact prior source manifest', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  const priorManifest = Buffer.from('{ "manual_provenance": "keep exact prior bytes" }\n');
  await fs.writeFile(f.plan.sourceManifest, priorManifest);
  const original = fs.rename;
  fs.rename = async (from, to) => {
    if (to === path.join(f.plan.assets, 'cars/aurora-player.glb')) throw Error('asset install denied');
    return original(from, to);
  };
  let failure;
  try { await assert.rejects(runBuild(f.plan, { run: f.fakeRun }), error => { failure = error; return /asset install denied/.test(error.message); }); }
  finally { fs.rename = original; }
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.deepEqual(await fs.readFile(f.plan.sourceManifest), priorManifest);
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  assert.equal(failure.buildResult.source_recovery.status, 'restored');
  assert.equal(failure.buildResult.global_atomic, false);
  assert.equal(JSON.parse(await fs.readFile(f.plan.recoveryReport, 'utf8')).status, 'restored');
});

test('an intervening artist master save is retained when asset installation fails', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  const original = fs.rename;
  fs.rename = async (from, to) => {
    if (to === path.join(f.plan.assets, 'cars/aurora-player.glb')) {
      await fs.writeFile(f.plan.master, 'intervening artist master save');
      throw Error('asset install denied');
    }
    return original(from, to);
  };
  let failure;
  try { await assert.rejects(runBuild(f.plan, { run: f.fakeRun }), error => { failure = error; return /asset install denied/.test(error.message); }); }
  finally { fs.rename = original; }
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'intervening artist master save');
  assert.equal(failure.buildResult.source_recovery.status, 'preserved_intervening_edit');
  assert.equal(JSON.parse(await fs.readFile(f.plan.recoveryReport, 'utf8')).status, 'preserved_intervening_edit');
});

test('a staged reviewed candidate changed after QA never reaches promotion', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, root => ['--candidate', path.join(root, 'artist.blend'),
    '--promote-generated', '--expected-master-sha', expected]);
  await fs.writeFile(f.plan.inputCandidate, 'artist input');
  await assert.rejects(runBuild(f.plan, { run: async step => {
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
    if (step.id === 'detail') await fs.writeFile(f.plan.source, 'modified after QA');
  } }), /Source changed/);
  assert.equal(f.calls.includes('promote'), false);
  assert.equal(await fs.readFile(f.plan.inputCandidate, 'utf8'), 'artist input');
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
});

async function failPromotedInstall(f, { beforeFailure, denyMasterRestore = false } = {}) {
  const original = fs.rename;
  let assetFailed = false, failure;
  fs.rename = async (from, to) => {
    if (to === path.join(f.plan.assets, 'cars/aurora-player.glb')) {
      assetFailed = true;
      if (beforeFailure) await beforeFailure();
      throw Error('asset install denied');
    }
    if (assetFailed && denyMasterRestore && to === f.plan.master) throw Error('master restore denied');
    return original(from, to);
  };
  try { await assert.rejects(runBuild(f.plan, { run: f.fakeRun }), error => { failure = error; return /asset install denied/.test(error.message); }); }
  finally { fs.rename = original; }
  return failure.buildResult;
}

test('failed installation removes only its own newly created source manifest when none existed', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  const result = await failPromotedInstall(f);
  assert.equal(result.source_recovery.status, 'restored');
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  await assert.rejects(fs.access(f.plan.sourceManifest), { code: 'ENOENT' });
});

test('corrupted promotion history is never used to replace the master during recovery', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  const history = path.join(f.plan.history, path.parse(f.plan.master).name + '.' + expected + '.blend');
  const result = await failPromotedInstall(f, { beforeFailure: () => fs.writeFile(history, 'corrupt history') });
  assert.equal(result.source_recovery.status, 'needs_manual_recovery');
  assert.ok(result.source_recovery.notes.some(note => /history SHA256/.test(note)));
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'new generated candidate');
  assert.equal(await fs.readFile(history, 'utf8'), 'corrupt history');
});

test('intervening source-manifest edits are preserved together with the current master', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  const result = await failPromotedInstall(f, { beforeFailure: () => fs.writeFile(f.plan.sourceManifest, 'artist metadata edit') });
  assert.equal(result.source_recovery.status, 'preserved_intervening_manifest_edit');
  assert.equal(await fs.readFile(f.plan.sourceManifest, 'utf8'), 'artist metadata edit');
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'new generated candidate');
});

test('failed master recovery retains old source bytes and records the incomplete operation', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  await fs.writeFile(f.plan.sourceManifest, '{"prior":"manifest"}');
  const result = await failPromotedInstall(f, { denyMasterRestore: true });
  assert.equal(result.source_recovery.status, 'needs_manual_recovery');
  assert.equal(result.source_recovery.master_restored, false);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'new generated candidate');
  assert.ok(result.source_recovery.notes.some(note => /master restore denied/.test(note)));
  const retained = await Promise.all(result.source_recovery.temporary_paths.map(filename => fs.readFile(filename).catch(() => null)));
  assert.ok(retained.some(bytes => bytes?.toString() === 'authored master must stay'));
  assert.equal(JSON.parse(await fs.readFile(f.plan.sourceManifest, 'utf8')).master_sha256,
    createHash('sha256').update('new generated candidate').digest('hex'));
});

function blendFixture(label) {
  function block(code, data) {
    const header = Buffer.alloc(32); header.write(code, 0, 4, 'ascii');
    header.writeBigInt64LE(BigInt(data.length), 16); header.writeBigInt64LE(1n, 24);
    return Buffer.concat([header, data]);
  }
  return Buffer.concat([Buffer.from('BLENDER17-01v0503'), block('GLOB', Buffer.from(label)),
    block('DNA1', Buffer.from('SDNA' + label)), block('ENDB', Buffer.alloc(0))]);
}

test('real standard-library source promoter history supports conditional wrapper recovery', async t => {
  const python = process.env.PYTHON_BIN || 'python';
  if (spawnSync(python, ['--version'], { windowsHide: true }).status !== 0) return t.skip('Python toolchain unavailable');
  const old = blendFixture('old authored bytes'), candidate = blendFixture('artist edited candidate');
  const expected = createHash('sha256').update(old).digest('hex');
  const f = await fixture(t, root => ['--candidate', path.join(root, 'artist.blend'),
    '--promote-generated', '--expected-master-sha', expected]);
  await fs.writeFile(f.plan.master, old); await fs.writeFile(f.plan.inputCandidate, candidate);
  const priorManifest = Buffer.from('{"authored":"preserve exact manifest"}\n');
  await fs.writeFile(f.plan.sourceManifest, priorManifest);
  const fake = f.fakeRun;
  f.fakeRun = async step => {
    if (step.id !== 'promote') return fake(step);
    const real = fileURLToPath(new URL('../asset_sources.py', import.meta.url));
    const child = spawnSync(python, [real, ...step.args.slice(1)], { encoding: 'utf8', windowsHide: true });
    assert.equal(child.status, 0, child.stderr);
  };
  const result = await failPromotedInstall(f);
  assert.equal(result.source_recovery.status, 'restored');
  assert.deepEqual(await fs.readFile(f.plan.master), old);
  assert.deepEqual(await fs.readFile(f.plan.sourceManifest), priorManifest);
  assert.deepEqual(await fs.readFile(f.plan.inputCandidate), candidate);
});

test('a source change at promotion time cannot install unchecked bytes or strand the master', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  await assert.rejects(runBuild(f.plan, { run: async step => {
    if (step.id === 'promote') await fs.writeFile(f.plan.source, 'edit after all source QA');
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
  } }), /Source changed|Promoted source SHA256/);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  assert.equal(await fs.readFile(f.plan.source, 'utf8'), 'edit after all source QA');
});

test('a candidate with a different native track is rejected before source promotion', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, root => ['--candidate', path.join(root, 'artist.blend'),
    '--promote-generated', '--expected-master-sha', expected]);
  await fs.writeFile(f.plan.inputCandidate, 'reviewed wider variant');
  await assert.rejects(runBuild(f.plan, { run: async step => {
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
    if (step.id === 'export') await fs.writeFile(f.plan.geometryFiles[0].file,
      triangleGlb({ ...defaultGeometry, track: 1.7 }));
  } }), /catalog mismatch.*track/i);
  assert.equal(f.calls.includes('promote'), false);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
});

test('matching exported geometry installs with an explicit native catalog compatibility record', async t => {
  const f = await fixture(t);
  const result = await runBuild(f.plan, { run: f.fakeRun });
  assert.equal(result.native_catalog_compatibility.status, 'match');
  assert.equal(result.native_catalog_compatibility.checked_fields, 6);
  assert.equal(result.installed, true);
  const catalog = JSON.parse(await fs.readFile(path.join(f.root, 'games/apex-grand-prix-godot/data/catalog.json'), 'utf8'));
  assert.deepEqual(catalog, defaultCatalog);
});

test('a physics variant remains reviewable with candidate-only mode', async t => {
  const f = await fixture(t, root => ['--candidate', path.join(root, 'variant.blend')]);
  await fs.writeFile(f.plan.inputCandidate, 'different geometry for review');
  const result = await runBuild(f.plan, { run: async step => {
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
    if (step.id === 'export') await fs.writeFile(f.plan.geometryFiles[0].file,
      triangleGlb({ ...defaultGeometry, wheelbase: 2.8 }));
  } });
  assert.equal(result.installed, false);
  assert.equal(f.calls.includes('promote'), false);
});

test('candidate promotion without a vehicle geometry contract cannot bypass native physics validation', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, root => ['--candidate', path.join(root, 'artist.blend'),
    '--promote-generated', '--expected-master-sha', expected]);
  await fs.writeFile(f.plan.inputCandidate, 'manual file without contract');
  await assert.rejects(runBuild(f.plan, { run: async step => {
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
    if (step.id === 'export') await fs.writeFile(f.plan.geometryFiles[0].file, triangleGlb(null));
  } }), /vehicle_geometry/);
  assert.equal(f.calls.includes('promote'), false);
});

test('an unchanged ordinary legacy source can rebuild with a visible compatibility warning', async t => {
  const f = await fixture(t);
  const runner = async step => {
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
    if (step.id === 'export') await fs.writeFile(f.plan.geometryFiles[0].file, triangleGlb(null));
  };
  const first = await runBuild(f.plan, { run: runner });
  assert.equal(first.installed, true);
  assert.equal(first.native_catalog_compatibility.status, 'legacy_unverified');
  assert.ok(first.warnings.some(warning => warning.check === 'native_catalog'));
  const second = await runBuild(f.plan, { run: runner });
  assert.equal(second.installed, true);
  assert.equal(second.native_catalog_compatibility.status, 'legacy_unverified');
});

test('Godot command selection honors explicit binary, environment, installed portable path and PATH fallback', () => {
  assert.equal(planFor(['--godot=custom-godot']).godot, 'custom-godot');
  assert.equal(planFor([], { env: { GODOT_BIN: 'environment-godot' } }).godot, 'environment-godot');
  assert.equal(planFor([], { exists: () => true }).godot,
    String.raw`D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`);
  assert.equal(planFor().godot, 'godot');
});

test('native car failure blocks assemblies, promotion and every installed file mutation', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  const manifestBefore = await fs.readFile(f.plan.nativeManifest);
  await assert.rejects(runBuild(f.plan, { run: async step => {
    if (step.id === 'native-cars') return { status: 3, stdout: 'tyre clips chassis\nVEHICLE_GEOMETRY_TEST 100 checks, 3 failures', stderr: '' };
    return f.fakeRun(step);
  } }), /native.*cars|Native.*cars/);
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  assert.deepEqual(await fs.readFile(f.plan.nativeManifest), manifestBefore);
  assert.equal(f.calls.includes('export-assemblies'), false);
  assert.equal(f.calls.includes('promote'), false);
  await assert.rejects(fs.access(path.join(f.plan.sourceDirectory, 'export/aurora.glb')), { code: 'ENOENT' });
  assert.equal(JSON.parse(await fs.readFile(f.plan.report, 'utf8')).native_geometry_gate.status, 'fail');
});

test('native staged gates run cars before assembly export and workshops before promotion', async t => {
  const expected = createHash('sha256').update('authored master must stay').digest('hex');
  const f = await fixture(t, ['--promote-generated', '--expected-master-sha=' + expected]);
  const result = await runBuild(f.plan, { run: async step => {
    if (step.id === 'native-cars') {
      assert.ok(step.args.includes('--headless'));
      assert.ok(step.args.includes('--assets-dir=' + f.plan.exportDirectory));
      assert.ok(step.args.includes('--cars-only'));
      assert.ok(step.args.includes('--all-variants'));
      await assert.rejects(fs.access(path.join(f.plan.exportDirectory, 'assemblies/engine.glb')), { code: 'ENOENT' });
    }
    if (step.id === 'native-workshop') assert.ok(step.args.includes('--assemblies-only'));
    return f.fakeRun(step);
  } });
  assert.equal(result.installed, true);
  assert.equal(result.native_geometry_gate.status, 'pass');
  assert.equal(result.native_geometry_gate.checks.length, 4);
  assert.ok(f.calls.includes('native-cabin'));
  assert.ok(f.calls.includes('native-mirror-optics'));
  assert.ok(f.calls.indexOf('native-mirror-optics') < f.calls.indexOf('promote'));
  assert.ok(f.calls.indexOf('native-cabin') < f.calls.indexOf('promote'));
  assert.ok(f.calls.indexOf('native-cars') > f.calls.indexOf('detail'));
  assert.ok(f.calls.indexOf('native-cars') < f.calls.indexOf('export-assemblies'));
  assert.ok(f.calls.indexOf('native-workshop') > f.calls.lastIndexOf('geometry-qa:assemblies/vehicle-tier2.glb'));
  assert.ok(f.calls.indexOf('native-workshop') < f.calls.indexOf('promote'));
});

for (const stdout of ['no optical summary', 'MIRROR_SOURCE_OPTICS_TEST 18 checks, 1 failures\n']) {
  test('missing or failing mirror optics blocks source promotion: '+stdout.trim(), async t => {
    const expected=createHash('sha256').update('authored master must stay').digest('hex');
    const f=await fixture(t,['--promote-generated','--expected-master-sha='+expected]);
    await assert.rejects(runBuild(f.plan,{run:async step=>step.id==='native-mirror-optics'
      ? {status:0,stdout,stderr:''}:f.fakeRun(step)}),/Native.*native-mirror-optics/);
    assert.equal(await fs.readFile(f.plan.master,'utf8'),'authored master must stay');
    assert.equal(await fs.readFile(f.target,'utf8'),'old installed asset');
    assert.equal(f.calls.includes('promote'),false);
  });
}

test('a cabin leak in staged geometry cannot replace the artist master or installed assets', async t => {
  const expected=createHash('sha256').update('authored master must stay').digest('hex');
  const f=await fixture(t,['--promote-generated','--expected-master-sha='+expected]);
  await assert.rejects(runBuild(f.plan,{run:async step=>{
    if(step.id==='native-cabin')return {status:0,stdout:'CABIN_VISIBILITY '+JSON.stringify({failures:1,groups:{floor:{samples:91,misses:14}}}),stderr:''};
    return f.fakeRun(step);
  }}),/Native.*native-cabin/);
  assert.equal(await fs.readFile(f.plan.master,'utf8'),'authored master must stay');
  assert.equal(await fs.readFile(f.target,'utf8'),'old installed asset');
  assert.equal(f.calls.includes('promote'),false);
});

for (const diagnostic of ['SCRIPT ERROR: invalid call', 'ERROR: failed to load mesh']) {
  test('Godot exit zero with ' + diagnostic.split(':')[0] + ' cannot pass native staged QA', async t => {
    const f = await fixture(t);
    await assert.rejects(runBuild(f.plan, { run: async step => {
      if (step.id === 'native-cars') return { status: 0, stdout: 'VEHICLE_GEOMETRY_TEST 123 checks, 0 failures', stderr: diagnostic };
      return f.fakeRun(step);
    } }), /native|Native/);
    assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
    assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
  });
}

test('missing Godot and absent success summary both refuse native installation', async t => {
  for (const outcome of [{ error: Object.assign(Error('Godot unavailable'), { code: 'ENOENT' }) },
    { status: 0, stdout: 'engine started but script did not execute', stderr: '' }]) {
    const f = await fixture(t);
    await assert.rejects(runBuild(f.plan, { run: async step => step.id === 'native-cars' ? outcome : f.fakeRun(step) }), /native|Native/);
    assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  }
});

test('candidate geometry variants clearly skip native physics while preserving full generic export QA', async t => {
  const f = await fixture(t, root => ['--candidate', path.join(root, 'variant.blend')]);
  await fs.writeFile(f.plan.inputCandidate, 'artist geometry variant');
  const result = await runBuild(f.plan, { run: async step => {
    assert.equal(step.id.startsWith('native-'), false, 'Candidate-only mode must not apply factory handling physics');
    if (step.id.startsWith('native-')) return f.fakeRun(step);
    await f.fakeRun(step);
    if (step.id === 'export') await fs.writeFile(f.plan.geometryFiles[0].file, triangleGlb({ ...defaultGeometry, track: 1.7 }));
  } });
  assert.equal(result.installed, false);
  assert.equal(result.native_geometry_gate.status, 'skipped');
  assert.match(result.native_geometry_gate.reason, /candidate|review/);
  assert.equal(result.qa_status, 'review');
  assert.equal(f.calls.filter(id => id.startsWith('geometry-qa:')).length, 21);
  assert.ok(f.calls.includes('export-assemblies'));
});

test('a native workshop failure preserves source and assets after all staged GLBs exist', async t => {
  const f = await fixture(t);
  await assert.rejects(runBuild(f.plan, { run: async step => {
    if (step.id === 'native-workshop') return { status: 1, stdout: 'VEHICLE_GEOMETRY_TEST 100 checks, 1 failures', stderr: '' };
    return f.fakeRun(step);
  } }), /native.*workshop|Native.*workshop/);
  assert.equal(f.calls.filter(id => id.startsWith('geometry-qa:')).length, 21);
  assert.equal(await fs.readFile(f.target, 'utf8'), 'old installed asset');
  assert.equal(await fs.readFile(f.plan.master, 'utf8'), 'authored master must stay');
});
