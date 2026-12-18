#!/usr/bin/python3
"""Mirror completed public Windows releases. No repository token or incoming write API."""
import base64, datetime, fcntl, gzip, hashlib, json, os, re, shutil, struct, subprocess, tempfile
from pathlib import Path
from cryptography.hazmat.primitives.serialization import load_pem_private_key

STATE = Path('/var/lib/apex-mirror')
ROOT = Path(os.environ['APEX_WINDOWS'])
REPO = 'kirvin0/Apex-Universe'
API = 'https://api.github.com/repos/' + REPO + '/releases/tags/windows-main'
EXE, INDEX, PATCH = ('APEXGrandPrix.' + s for s in ('exe', 'blocks', 'delta'))
MAX = {EXE: 2 << 30, INDEX: 10 << 20, PATCH: 2 << 30}
RESERVE = 2200 << 20
HASH = re.compile(r'[a-f0-9]{64}')

def fetch(url, limit, dest=None):
    cmd = ['curl','-fsSL','--proto','=https','--proto-redir','=https','--retry','2',
           '--retry-max-time','90','--max-time','900' if dest else '18','--connect-timeout','8',
           '--max-filesize',str(limit),'-A','APEX-Windows-Mirror/1']
    if dest:
        subprocess.run(cmd + ['--limit-rate','36M','-o',str(dest),url], check=True)
    else:
        return subprocess.check_output(cmd + [url])

def release():
    data = json.loads(fetch(API, 1 << 20))
    if data['draft'] or data['tag_name'] != 'windows-main' or not data['prerelease']:
        raise ValueError('unexpected channel')
    assets = {x['name']: x for x in data['assets'] if x['name'] in MAX}
    exe = assets[EXE]
    label = re.fullmatch(r'main ([0-9a-f]{40}) (\d{1,5}\.\d{1,5}\.\d{1,5})', exe['label'])
    if not label:
        raise ValueError('invalid revision label')
    if PATCH in assets and assets[PATCH]['label'] != exe['label']:
        del assets[PATCH]
    if INDEX not in assets:
        raise ValueError('no index')
    for name, a in assets.items():
        if (a['state'] != 'uploaded' or a['label'] != exe['label'] or not 0 < a['size'] <= MAX[name]
            or not re.fullmatch(r'sha256:[a-f0-9]{64}', a.get('digest') or '')):
            raise ValueError('incomplete upstream release')
        a['sha'] = a['digest'][7:]
    return assets, dict(revision=label[1], version=label[2], size=exe['size'], sha=exe['sha'],
                        issued=int(datetime.datetime.fromisoformat(exe['created_at']).timestamp()),
                        index=assets[INDEX]['sha'], patch=assets.get(PATCH,{}).get('sha',''),
                        patchSize=assets.get(PATCH,{}).get('size',0))

def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()

def download(name, a, dest):
    url = 'https://github.com/' + REPO + '/releases/download/windows-main/' + name
    fetch(url, a['size'], dest)
    if dest.stat().st_size != a['size'] or digest(dest) != a['sha']:
        raise ValueError('release asset changed during download')

def records(path, sha):
    raw = path.read_bytes()
    if raw[:8] != b'APXBLK01' or raw[48:80].hex() != sha or not 80 < len(raw) <= MAX[INDEX]:
        raise ValueError('invalid block list')
    total, offset = struct.unpack_from('<Q',raw,8)[0], 0
    for size, checksum in struct.iter_unpack('<I32s',raw[80:]):
        if not 0 < size <= 65536 or offset + size > total or total > MAX[EXE]:
            raise ValueError('invalid block')
        yield (size, checksum), offset
        offset += size
    if offset != total:
        raise ValueError('bad index size')

def rebuild(old, folder, meta):
    with (folder / INDEX).open('rb') as fh:
        base = fh.read(48)[16:].hex()
    if not old or base != old['sha'] or not meta['patch']:
        return False
    previous = ROOT / base
    lookup = dict(records(previous / INDEX,base))
    with (previous / EXE).open('rb') as src, gzip.open(folder / PATCH,'rb') as diff, (folder / EXE).open('wb') as out:
        for key, _ in records(folder / INDEX,meta['sha']):
            if key in lookup:
                src.seek(lookup[key])
                chunk = src.read(key[0])
            else:
                chunk = diff.read(key[0])
            if len(chunk) != key[0]:
                raise ValueError('short patch')
            out.write(chunk)
        if diff.read(1):
            raise ValueError('oversized patch')
    return digest(folder / EXE) == meta['sha']

def signed(meta):
    key = load_pem_private_key((STATE/'release.key').read_bytes(),password=None)
    encode = lambda x: base64.b64encode(x).decode('ascii')
    raw = json.dumps(meta,sort_keys=True,separators=(',',':')).encode()
    return json.dumps(dict(payload=encode(raw),signature=encode(key.sign(raw)))).encode()

def main():
    os.umask(0o022)
    with (STATE/'lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        publish()

def publish():
    # Discard only our own interrupted staging trees, never the active release.
    for p in ROOT.glob('incoming-*'):
        if p.is_dir() and not p.is_symlink():
            shutil.rmtree(p)
    path = ROOT/'channel.json'
    old = json.loads(base64.b64decode(json.loads(path.read_bytes())['payload'])) if path.exists() else None
    if old and not HASH.fullmatch(old['sha']):
        raise ValueError('bad previous release path')
    assets, meta = release()
    if old and meta['issued'] < old['issued']:
        raise ValueError('refusing older upstream release')
    target = ROOT / meta['sha']
    if old == meta and (target/EXE).exists() and (target/INDEX).exists() and (not meta['patch'] or (target/PATCH).exists()):
        return
    keep = {meta['sha'],old['sha'] if old else None}
    # Leave the preceding version online during promotion and interrupted downloads.
    for p in ROOT.iterdir():
        if p.name not in keep and HASH.fullmatch(p.name) and not p.is_symlink() and p.is_dir():
            shutil.rmtree(p)
    if shutil.disk_usage(ROOT).free < sum(a['size'] for a in assets.values()) + RESERVE:
        raise OSError('not enough headroom to stage this build')
    with tempfile.TemporaryDirectory(prefix='incoming-',dir=ROOT) as tmp:
        folder = Path(tmp)/'files'
        folder.mkdir(mode=0o755)
        for name in (INDEX, PATCH):
            if name in assets:
                download(name,assets[name],folder/name)
        if sum(k[0] for k,_ in records(folder/INDEX,meta['sha'])) != meta['size']:
            raise ValueError('index does not match executable')
        try:
            rebuilt = rebuild(old,folder,meta)
        except (ValueError, OSError, EOFError, struct.error):
            rebuilt = False
        if not rebuilt:
            download(EXE,assets[EXE],folder/EXE)
        if release()[1] != meta:
            raise ValueError('newer build appeared, retry next run')
        if target.exists():
            for asset in folder.iterdir():
                os.replace(asset, target / asset.name)
        else:
            os.replace(folder,target)
        pending = Path(tmp)/'channel.json'
        pending.write_bytes(signed(meta))
        os.replace(pending, path)
        print('Published', meta['revision'], 'from', 'delta' if rebuilt else 'full asset')

if __name__ == '__main__':
    main()
