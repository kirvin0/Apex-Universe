"""Use two real Git clones, a disposable remote and small stand-ins for exported bundles."""
import configparser
import importlib.util
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import Mock

SOURCE = Path(__file__).resolve().parents[2]
GAME = Path("games/apex-grand-prix-godot")


def git(path, *args):
    return subprocess.check_output(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                                    "-c", "core.hooksPath=/dev/null", *args], cwd=path, text=True).strip()


class PackageTest(unittest.TestCase):
    def test_native_metal_is_scoped_to_macos(self):
        project = configparser.ConfigParser(interpolation=None)
        project.read_string("[header]\n" + (SOURCE / GAME / "project.godot").read_text())
        graphics = project["rendering"]
        self.assertEqual(graphics["renderer/rendering_method.macos"], '"mobile"')
        self.assertEqual(graphics["rendering_device/driver.macos"], '"metal"')
        self.assertEqual(graphics["renderer/rendering_method"], '"gl_compatibility"')
        self.assertEqual(graphics["anti_aliasing/quality/msaa_3d"], "1")
        self.assertEqual(graphics["lights_and_shadows/directional_shadow/size"], "2048")
        self.assertEqual(graphics["reflections/reflection_atlas/reflection_count.macos"], "4")
        self.assertEqual(project["physics"]["common/physics_ticks_per_second"], "60")

    def test_platforms_share_game_content_and_version(self):
        presets = configparser.ConfigParser(interpolation=None)
        presets.read(SOURCE / GAME / "export_presets.cfg")
        windows, mac = presets["preset.0"], presets["preset.1"]
        self.assertEqual(mac["platform"], '"macOS"')
        for key in ["export_filter", "include_filter", "exclude_filter", "script_export_mode"]:
            self.assertEqual(mac[key], windows[key])
        settings = configparser.ConfigParser(interpolation=None)
        settings.read_string("[header]\n" + (SOURCE / GAME / "project.godot").read_text())
        version = settings["application"]["config/version"].strip('"')
        self.assertEqual(presets["preset.0.options"]["application/product_version"], f'"{version}.0"')
        self.assertEqual(presets["preset.1.options"]["binary_format/architecture"], '"universal"')


class UpdateTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="APEX Mac ")
        self.addCleanup(temp.cleanup)
        base = Path(temp.name).resolve()
        remote = base / "remote.git"
        self.writer = base / "Windows"
        self.reader = base / "Mac user"
        git(base, "init", "--bare", "-b", "main", str(remote))
        git(base, "clone", "-q", str(remote), str(self.writer))
        (self.writer / "tools").mkdir()
        for filename in ["git-sync.sh", "native-macos.py"]:
            shutil.copyfile(SOURCE / "tools" / filename, self.writer / "tools" / filename)
        (self.writer / GAME).mkdir(parents=True)
        self.track = GAME / "track.json"
        self.publish(self.track, "first")
        git(base, "clone", "-q", str(remote), str(self.reader))
        spec = importlib.util.spec_from_file_location("mac", self.reader / "tools/native-macos.py")
        self.mac = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.mac)
        self.mac.STORE = base / "build"
        self.mac.STORE.mkdir()
        self.mac.CURRENT = self.mac.STORE / "current"
        self.mac.export_game = Mock(side_effect=self.write_app)
        self.mac.update()
        self.first = self.mac.CURRENT.resolve()

    def publish(self, filename, text):
        (self.writer / filename).write_text(text)
        git(self.writer, "add", ".")
        git(self.writer, "commit", "-qm", text)
        git(self.writer, "push", "-q", "origin", "main")

    def write_app(self, folder):
        contents = folder / self.mac.GAME / "Contents"
        for path in ["MacOS/APEX Grand Prix", "Resources/APEX Grand Prix.pck"]:
            (contents / path).parent.mkdir(parents=True)
            (contents / path).write_text((self.reader / self.track).read_text())

    def test_update_switches_only_after_success_and_leaves_running_bundle_intact(self):
        self.publish("README.md", "doc")
        self.mac.update()
        self.assertEqual(self.mac.export_game.call_count, 1)
        self.publish(self.track, "second")
        self.mac.update()
        self.assertNotEqual(self.mac.CURRENT.resolve(), self.first)
        binary = Path(self.mac.GAME) / "Contents/MacOS/APEX Grand Prix"
        self.assertEqual((self.first / binary).read_text(), "first")
        self.assertEqual((self.mac.CURRENT / binary).read_text(), "second")
        self.mac.remove_old_builds()
        self.assertFalse(self.first.exists())
        self.assertTrue(self.mac.installed())

    def test_dirty_checkout_and_failed_export_preserve_installed_game(self):
        self.publish(self.track, "next")
        local = self.reader / self.track
        local.write_text("work in progress")
        with self.assertRaises(subprocess.CalledProcessError):
            self.mac.update()
        self.assertEqual(local.read_text(), "work in progress")
        local.write_text("first")
        self.mac.export_game.side_effect = RuntimeError("export failed")
        with self.assertRaisesRegex(RuntimeError, "export failed"):
            self.mac.update()
        self.assertEqual(self.mac.CURRENT.resolve(), self.first)
        self.assertTrue(self.mac.installed())

    def test_new_edits_during_export_are_not_installed(self):
        self.publish(self.track, "next")

        def edit(folder):
            self.write_app(folder)
            (self.reader / self.track).write_text("edited during export")

        self.mac.export_game.side_effect = edit
        with self.assertRaisesRegex(RuntimeError, "изменились"):
            self.mac.update()
        self.assertEqual(self.mac.CURRENT.resolve(), self.first)

    def test_offline_keeps_current_bundle(self):
        git(self.reader, "remote", "set-url", "origin", str(self.reader / "missing.git"))
        with self.assertRaises(subprocess.CalledProcessError):
            self.mac.update()
        self.assertEqual(self.mac.CURRENT.resolve(), self.first)
        self.assertTrue(self.mac.installed())


if __name__ == "__main__":
    unittest.main(verbosity=2)
