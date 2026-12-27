"""Offline release and failure fixtures. Does not read the deployed signing key."""
import base64
import hashlib
import json
import os
from pathlib import Path
import tempfile
import struct
import gzip
import unittest
from unittest.mock import patch
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives import serialization

os.environ.setdefault('APEX_WINDOWS', '/nonexistent')
import mirror

def sha(buf):
    return hashlib.sha256(buf).hexdigest()

def artifact(chunks, base='00'*32, patch_bytes=None):
    data = b''.join(chunks)
    idx = b'APXBLK01' + struct.pack('<Q', len(data)) + bytes.fromhex(base + sha(data))
    for chunk in chunks:
        idx += struct.pack('<I32s',len(chunk),hashlib.sha256(chunk).digest())
    assets = {mirror.EXE:data,mirror.INDEX:idx}
    if patch_bytes is not None:
        assets[mirror.PATCH]=gzip.compress(patch_bytes)
    return assets

class MirrorTest(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name)
        self.root=base/'public'
        self.root.mkdir()
        self.signer=Ed25519PrivateKey.generate()
        (base/'release.key').write_bytes(self.signer.private_bytes(
            serialization.Encoding.PEM,serialization.PrivateFormat.PKCS8,serialization.NoEncryption()))
        self.file=self.root/'channel.json'
        self.calls=[]
        self.assets=artifact([b'A'*10000,b'B'*14000])
        self.invalid=False
        self.incomplete=False
        def fetch(url,limit,dest=None):
            if dest is not None:
                name=url.split('/')[-1]
                self.calls.append(name)
                dest.write_bytes(self.assets[name]+(b'corrupt' if self.invalid else b''))
                return
            assets=[]
            for name,data in self.assets.items():
                label='main '+'a'*40+' 2.0.5'
                if name==mirror.INDEX and self.incomplete:
                    label='previous'
                assets.append(dict(name=name,label=label,state='uploaded',size=len(data),
                    digest='sha256:'+sha(data),created_at='2026-12-17T12:00:00Z'))
            return json.dumps(dict(tag_name='windows-main',prerelease=True,draft=False,assets=assets))
        env=patch.multiple(mirror,STATE=base,ROOT=self.root,RESERVE=0,fetch=fetch)
        env.start()
        self.addCleanup(env.stop)
    def meta(self):
        env=json.loads(self.file.read_bytes())
        payload=base64.b64decode(env['payload'])
        self.signer.public_key().verify(base64.b64decode(env['signature']),payload)
        return json.loads(payload)
    def test_patch_and_no_change(self):
        mirror.main()
        initial=self.meta()
        self.calls.clear()
        mirror.main()
        self.assertEqual(self.calls,[])
        piece=b'D'*9000
        self.assets=artifact([b'B'*14000,piece,b'A'*10000],initial['sha'],piece)
        mirror.main()
        self.assertNotIn(mirror.EXE,self.calls)
        self.assertTrue((self.root/initial['sha']/mirror.EXE).exists())
        self.assertEqual((self.root/self.meta()['sha']/mirror.EXE).read_bytes(),self.assets[mirror.EXE])
    def test_reject_incomplete_or_corrupt(self):
        mirror.main()
        good=self.file.read_bytes()
        self.assets=artifact([b'C'*14000])
        self.incomplete=True
        with self.assertRaises(ValueError):
            mirror.main()
        self.incomplete=False
        self.invalid=True
        with self.assertRaises(ValueError):
            mirror.main()
        self.assertEqual(self.file.read_bytes(),good)
    def pressure(self, initial_free, remaining, floor=3000, reserve=9000):
        before = self.meta()
        self.assets = artifact([b'X'*8000])
        free = lambda root: type('Disk', (), {'free': initial_free if not list(root.glob('incoming-*')) and self.meta()==before else remaining})
        ctx = patch.multiple(mirror, RESERVE=reserve, OVERLAP_RESERVE=floor)
        ctx.start()
        self.addCleanup(ctx.stop)
        space = patch.object(mirror.shutil, 'disk_usage', side_effect=free)
        space.start()
        self.addCleanup(space.stop)
        return self.root / before['sha']

    def test_overlap_then_retire_verified_previous(self):
        mirror.main()
        old = self.pressure(12500, 4100)
        mirror.main()
        new = self.root / self.meta()['sha']
        self.assertNotEqual(new, old)
        mirror.main()
        self.assertTrue((old / mirror.EXE).exists())
        with patch.object(mirror, 'DOWNLOAD_GRACE', 0):
            mirror.main()
        self.assertFalse(old.exists())
        self.assertEqual((new / mirror.EXE).read_bytes(), self.assets[mirror.EXE])

    def test_pressure_keeps_the_only_copy_on_low_disk_or_bad_download(self):
        mirror.main()
        good = self.file.read_bytes()
        old = self.pressure(12500, 2200)
        with self.assertRaises(OSError):
            mirror.main()
        with patch.object(mirror, 'OVERLAP_RESERVE', 6000):
            with self.assertRaises(OSError):
                mirror.main()
        self.invalid = True
        with self.assertRaises(ValueError):
            mirror.main()
        self.assertEqual(self.file.read_bytes(), good)
        self.assertTrue((old / mirror.EXE).exists())

    def test_refuse_if_even_removing_the_old_copy_would_not_be_enough(self):
        mirror.main()
        good = self.file.read_bytes()
        self.pressure(12500, 4000, reserve=1<<20)
        with self.assertRaises(OSError):
            mirror.main()
        self.assertEqual(self.file.read_bytes(), good)

    def test_missing_or_changed_new_build_keeps_fallback(self):
        mirror.main()
        old = self.pressure(12500, 4100)
        mirror.main()
        (self.root / self.meta()['sha'] / mirror.EXE).write_bytes(b'changed')
        with patch.object(mirror, 'DOWNLOAD_GRACE', 0):
            with self.assertRaises(ValueError):
                mirror.main()
        self.assertTrue((old / mirror.EXE).exists())

    def test_no_credit_for_shared_or_foreign_data(self):
        mirror.main()
        old = self.pressure(12500, 4100)
        extra = old / 'notes.txt'
        extra.write_text('keep')
        with self.assertRaises(OSError):
            mirror.main()
        self.assertTrue(extra.exists())
        extra.unlink()
        os.link(old / mirror.EXE, self.root / 'in-use')
        with self.assertRaises(OSError):
            mirror.main()
        self.assertTrue((old / mirror.EXE).exists())

    def test_bad_delta_falls_back_to_full(self):
        mirror.main()
        self.calls.clear()
        self.assets=artifact([b'E'*10000],self.meta()['sha'],b'oops')
        mirror.main()
        self.assertIn(mirror.EXE,self.calls)
        self.assertEqual(self.meta()['sha'],sha(self.assets[mirror.EXE]))

if __name__=='__main__':
    unittest.main()
