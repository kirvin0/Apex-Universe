from pathlib import Path
import tempfile
import unittest

from unittest.mock import patch
import subprocess
import package_services
from package_services import launcher_fingerprint


class LauncherIdentityTest(unittest.TestCase):
    def test_no_unsigned_fallback(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(package_services, "launcher", Path(tmp)):
            signing = Path(tmp) / "signing"
            signing.mkdir()
            policy = signing / "publisher.sha1"
            choose = package_services.installer_for_release
            self.assertEqual(choose(tmp, []), Path(tmp) / "build/APEX-Launcher.exe")
            policy.write_text("invalid", encoding="ascii")
            with self.assertRaises(ValueError):
                choose(tmp, [])
            policy.write_text("A" * 40, encoding="ascii")
            with patch.object(package_services.subprocess, "run",
                              side_effect=subprocess.CalledProcessError(1, "pwsh")):
                with self.assertRaises(subprocess.CalledProcessError):
                    choose(tmp, [])
            with patch.object(package_services.subprocess, "run") as call:
                sources = []
                self.assertEqual(choose(tmp, sources), Path(tmp) / "signed/MOTERRAIN-Launcher.exe")
                self.assertIn(policy, sources)
                self.assertTrue(call.call_args.kwargs["check"])

    def test_only_real_installer_changes_republish(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            data = root / "cars.json"
            picture = root / "aurora.jpg"
            code = root / "Launcher.cs"
            test = root / "download_windows_test.go"
            sources = [picture, code, data]
            code.write_bytes(b"first\r\nsecond\r\n")
            data.write_bytes(b"[]\r\n")
            picture.write_bytes(b"\xff\xd8\x0d\x0a")
            original = launcher_fingerprint(sources)
            test.write_text("test-only change", encoding="utf-8")
            code.write_bytes(b"first\nsecond\n")
            data.write_bytes(b"[]\n")
            self.assertEqual(original, launcher_fingerprint([test, *reversed(sources)]))
            code.write_bytes(b"first\nthird\n")
            self.assertNotEqual(original, launcher_fingerprint(sources))
            code.write_bytes(b"first\nsecond\n")
            picture.write_bytes(b"\xff\xd8\x0a")
            self.assertNotEqual(original, launcher_fingerprint(sources))
            self.assertNotEqual(original, launcher_fingerprint([code, data]))


if __name__ == "__main__":
    unittest.main()
