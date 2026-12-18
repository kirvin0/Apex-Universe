"""No root, networks or actual keys. Exercise activation with disposable files."""
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import activate as a


class Rollout(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.files = []
        self.new = {}
        for unit,names in a.UNITS.items():
            (root/unit).mkdir()
            for name in names:
                path = root/unit/name
                path.write_bytes(b"old")
                self.files.append(path)
                self.new[name] = name.encode()
        for name in ["APEX-Launcher.exe","APEX-Launcher.exe.sha256","launcher.json"]:
            (root/name).write_bytes(b"old")
        build = hashlib.sha256(b"".join(self.new[n] for n in a.RELAY[:3])).hexdigest()
        self.args = (dict(launcher="new", build=201, sha="123", bundle="bundle",revision="rev",issued=1),
                     b"signed",self.new,b"setup")
        self.before = root
        stubs = patch.multiple(a,LIB=root,STATE=root,SITE=root,LIVE=root/"active.json",
                     pong=lambda *_:None,verified=lambda _: {"build":200},fetch=lambda *_:{"build":build},
                     connected=lambda:False,restart=lambda _:None,health=lambda *_:None)
        stubs.start()
        self.addCleanup(stubs.stop)

    def test_in_use(self):
        with patch.object(a,"connected",return_value=True):
            a.promote(*self.args)
        self.assertTrue(all(f.read_bytes()==b"old" for f in self.files))
        self.assertFalse(a.LIVE.exists())

    def test_wrong_render(self):
        with patch.object(a,"fetch",return_value={"build":"old"}):
            a.promote(*self.args)
        self.assertFalse(a.LIVE.exists())
        self.assertEqual((self.before/"launcher.json").read_bytes(),b"old")

    def test_failed_probe_restores_old(self):
        with patch.object(a,"health",side_effect=RuntimeError), self.assertRaises(RuntimeError):
            a.promote(*self.args)
        self.assertTrue(all(f.read_bytes()==b"old" for f in self.files))
        self.assertFalse(a.LIVE.exists())
        self.assertEqual((self.before/"launcher.json").read_bytes(),b"old")

    def test_ready(self):
        a.promote(*self.args)
        self.assertTrue(a.LIVE.exists())
        self.assertTrue(all(f.read_bytes()==self.new[f.name] for f in self.files))
        self.assertEqual((self.before/"launcher.json").read_bytes(),b"signed")
        for name in ("APEX-Launcher.exe", "MOTERRAIN-Launcher.exe"):
            self.assertEqual((self.before/(name+".sha256")).read_text(), "123  "+name+"\n")

if __name__=="__main__":
    unittest.main()
