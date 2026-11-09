"""Verify the deployable ZIP's paths, imports, catalog and assets without repository fallbacks."""
from argparse import ArgumentParser
from pathlib import PurePosixPath, Path
from zipfile import ZipFile
import json, re, posixpath

parser = ArgumentParser(description=__doc__)
parser.add_argument('archive', nargs='?', type=Path, default=Path(__file__).resolve().parents[2] / 'apex-manager-html5.zip')
args = parser.parse_args()
errors = []
with ZipFile(args.archive) as archive:
    names = archive.namelist()
    files = set(names)
    if len(files) != len(names): errors.append('Duplicate archive members')
    for name in names:
        path = PurePosixPath(name)
        if path.is_absolute() or '..' in path.parts or '\\' in name: errors.append('Unsafe archive path: ' + name)
        if any(part in {'node_modules', 'tests', 'tools', '.git', '__pycache__'} for part in path.parts): errors.append('Development file in archive: ' + name)
    for required in ['index.html', 'race-weekend.css', 'src/app.js', 'src/core.js', 'src/career-save.js', 'src/sim-physics.js', 'src/format.js', 'vendor/three.module.js', 'src/universe.json']:
        if required not in files: errors.append('Missing entry: ' + required)
    checked_links = 0
    def check(owner, target):
        global checked_links
        target = target.split('?')[0].split('#')[0]
        if not target or target.startswith(('/', 'http:', 'https:', 'data:', 'blob:', '#')): return
        resolved = posixpath.normpath(posixpath.join(posixpath.dirname(owner), target))
        checked_links += 1
        if resolved not in files: errors.append(owner + ' -> missing ' + resolved)
    for name in names:
        if name.endswith(('.html', '.css', '.js')):
            source = archive.read(name).decode('utf-8-sig')
            if name.endswith('.html'):
                for target in re.findall(r'(?:src|href)=[\"\']([^\"\']+)', source): check(name, target)
            elif name.endswith('.css'):
                for target in re.findall(r'url\([\"\']?([^\)\"\']+)', source): check(name, target)
            else:
                for target in re.findall(r'(?:\bfrom\s*|\bimport\s*\(\s*|\bimport\s*)[\"\']([^\"\']+)', source):
                    if target.startswith('.'): check(name, target)
    catalog = json.loads(archive.read('src/universe.json'))
    if len(catalog['cars']) != 10 or len(catalog['tracks']) != 3: errors.append('Unexpected canonical catalog size')
    for car in catalog['cars']:
        if 'assets/cars/' + car['id'] + '.webp' not in files: errors.append('Missing car image: ' + car['id'])
    for track in catalog['tracks']:
        if 'assets/venues/' + track['id'] + '.webp' not in files: errors.append('Missing venue image: ' + track['id'])
    broken = archive.testzip()
    if broken: errors.append('CRC failed: ' + broken)
    result = {'passed': not errors, 'files':len(files), 'relativeLinks':checked_links, 'cars':len(catalog['cars']), 'tracks':len(catalog['tracks']), 'bytes':args.archive.stat().st_size, 'errors':errors}
print(json.dumps(result, ensure_ascii=False, indent=2))
raise SystemExit(bool(errors))
