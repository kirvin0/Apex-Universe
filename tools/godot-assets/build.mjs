import { spawnSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const directory = path.dirname(fileURLToPath(import.meta.url));
const argument = name => process.argv.slice(2).find(value => value.startsWith(`--${name}=`))?.slice(name.length + 3);
const blender = argument('blender') || process.env.BLENDER_BIN || 'blender';
const godot = argument('godot') || process.env.GODOT_BIN;
function run(executable, args) {
  const result = spawnSync(executable, args, { cwd: directory, stdio: 'inherit', windowsHide: true });
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status || 1);
}
run(process.execPath, ['export.mjs', '--kind=all', '--tiers=all']);
run(process.execPath, ['polish.mjs', '--kind=cars', '--blender=' + blender]);
run(process.execPath, ['polish.mjs', '--kind=assemblies', '--blender=' + blender]);
run(process.execPath, ['build_aurora.mjs', '--blender=' + blender, ...(godot ? ['--godot=' + godot] : [])]);
run(process.execPath, ['validate.mjs']);
run(process.execPath, ['--test', 'test/export.test.mjs', 'test/catalog.test.mjs']);
if (godot) {
  const native = path.resolve(directory, '../../games/apex-grand-prix-godot');
  run(godot, ['--headless', '--path', native, '--script', path.join(directory, 'validation/import_all.gd')]);
}
