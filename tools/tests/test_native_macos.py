"""Use two real Git clones, a disposable remote and small stand-ins for exported bundles."""
import configparser
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

SOURCE = Path(__file__).resolve().parents[2]
GAME = Path("games/apex-grand-prix-godot")


def git(path, *args):
    return subprocess.check_output(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                                    "-c", "core.hooksPath=/dev/null", *args], cwd=path, text=True).strip()


class PackageTest(unittest.TestCase):
    def test_import_metadata_and_cache_writes_stay_in_the_build(self):
        spec = importlib.util.spec_from_file_location("mac", SOURCE / "tools/native-macos.py")
        mac = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mac)
        with tempfile.TemporaryDirectory(prefix="MOTERRAIN test ") as temp:
            root = Path(temp)
            project = root / "checkout"
            project.mkdir()
            (project / "car.webp.import").write_text("s3tc")
            (project / ".godot").mkdir()
            (project / ".godot/cache").write_text("cached")
            build = root / "build"
            build.mkdir()
            with patch.object(mac, "PROJECT", project):
                with self.assertRaisesRegex(RuntimeError, "export failed"):
                    with mac.build_project(build) as isolated:
                        self.assertEqual((isolated / ".godot/cache").read_text(), "cached")
                        (isolated / "car.webp.import").write_text("s3tc, etc2")
                        (isolated / ".godot/cache").write_text("new")
                        raise RuntimeError("export failed")
            self.assertEqual((project / "car.webp.import").read_text(), "s3tc")
            self.assertEqual((project / ".godot/cache").read_text(), "cached")
            self.assertFalse(any(build.iterdir()))

    def test_native_metal_is_scoped_to_macos(self):
        project = configparser.ConfigParser(interpolation=None)
        project.read_string("[header]\n" + (SOURCE / GAME / "project.godot").read_text())
        graphics = project["rendering"]
        self.assertEqual(graphics["renderer/rendering_method.macos"], '"mobile"')
        self.assertEqual(graphics["rendering_device/driver.macos"], '"metal"')
        self.assertEqual(graphics["renderer/rendering_method"], '"forward_plus"')
        self.assertEqual(graphics["rendering_device/driver.windows"], '"vulkan"')
        self.assertEqual(graphics["renderer/rendering_method.mobile"], '"gl_compatibility"')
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
        self.assertIn("<key>LSSupportsGameMode</key><true/>", presets["preset.1.options"]["application/additional_plist_content"])
        self.assertNotIn("application/additional_plist_content", presets["preset.0.options"])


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
        for path in ["MacOS/MOTERRAIN", "Resources/MOTERRAIN.pck"]:
            (contents / path).parent.mkdir(parents=True)
            (contents / path).write_text((self.reader / self.track).read_text())

    def test_update_switches_only_after_success_and_leaves_running_bundle_intact(self):
        self.publish("README.md", "doc")
        self.mac.update()
        self.assertEqual(self.mac.export_game.call_count, 1)
        self.publish(self.track, "second")
        self.mac.update()
        self.assertNotEqual(self.mac.CURRENT.resolve(), self.first)
        binary = Path(self.mac.GAME) / "Contents/MacOS/MOTERRAIN"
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

    def session(self):
        folder = self.mac.STORE / ("apex-session-" + "a" * 32)
        folder.mkdir()
        return self.mac.GameSession(folder)

    def test_check_only_reports_incoming_version_without_switching_branch_or_game(self):
        session = self.session()
        self.publish(GAME / "project.godot", 'config/version="1.5.14"')
        old = git(self.reader, "rev-parse", "HEAD")
        session.refresh()
        result = json.loads((session.directory / "state.json").read_text())
        self.assertEqual(result["state"], "available")
        self.assertEqual(result["version"], "1.5.14")
        self.assertEqual(result["files"], 1)
        self.assertEqual(result["running"], old[:8])
        self.assertEqual(git(self.reader, "rev-parse", "HEAD"), old)
        self.assertEqual(self.mac.CURRENT.resolve(), self.first)
        session.refresh(install=True)
        self.assertEqual(session.state, "ready")
        self.assertEqual(json.loads((session.directory / "state.json").read_text())["files"], 1)
        self.assertNotEqual(self.mac.CURRENT.resolve(), session.running)
        self.assertTrue(session.running.exists())
        self.mac.GameSession(session.directory).refresh()
        self.assertEqual(json.loads((session.directory / "state.json").read_text())["state"], "current")

    def test_only_main_and_pinned_fast_forward(self):
        self.publish(self.track, "second")
        git(self.writer, "push", "-q", "origin", "HEAD:refs/heads/unused", "HEAD:refs/tags/unused")
        checked = self.mac.synced_revision(check_only=True)
        self.assertFalse(git(self.reader, "tag", "--list", "unused"))
        self.assertFalse(git(self.reader, "branch", "-r", "--list", "origin/unused"))
        self.assertEqual(self.mac.changed_files(checked), 1)
        self.publish(self.track, "third")
        updated = self.mac.synced_revision(check_only=True)
        with self.assertRaises(subprocess.CalledProcessError):
            self.mac.synced_revision(checked=checked)
        self.assertEqual((self.reader / self.track).read_text(), "first")
        # Simulate losing the connection after fetching all necessary objects.
        git(self.reader, "remote", "set-url", "origin", str(self.reader / "missing.git"))
        self.assertEqual(self.mac.synced_revision(checked=updated), updated)
        self.assertEqual((self.reader / self.track).read_text(), "third")

    def test_launcher_accepts_only_the_exact_unstaged_deletions_also_removed_upstream(self):
        # Regression: the two cabin_climate files were already absent on this Mac.
        paths = [GAME / "cabin_climate.gd", GAME / "cabin_climate.gd.uid"]
        for path in paths:
            self.publish(path, path.name)
        self.mac.update()
        session = self.session()
        for path in paths:
            (self.reader / path).unlink()
        git(self.writer, "rm", str(paths[0]))
        self.publish(self.track, "second")
        session.refresh(install=True)
        self.assertEqual(session.state, "blocked")
        self.assertEqual((self.reader / self.track).read_text(), "first")
        git(self.writer, "rm", str(paths[1]))
        self.publish(self.track, "third")
        git(self.reader, "add", str(paths[0]))
        session.refresh(install=True)
        self.assertEqual(session.state, "blocked")
        git(self.reader, "restore", "--staged", str(paths[0]))
        session.refresh()
        self.assertEqual(session.state, "available")
        session.refresh(install=True)
        self.assertEqual(session.state, "ready")
        self.assertEqual((self.reader / self.track).read_text(), "third")
        self.assertEqual(git(self.reader, "status", "--porcelain"), "")

    def test_session_reports_offline_dirty_and_failed_build_distinctly(self):
        session = self.session()
        self.publish(self.track, "second")
        url = git(self.reader, "remote", "get-url", "origin")
        git(self.reader, "remote", "set-url", "origin", str(self.reader / "missing.git"))
        session.refresh()
        self.assertEqual(session.state, "offline")
        git(self.reader, "remote", "set-url", "origin", url)
        local = self.reader / "untouched.txt"
        local.write_text("pending")
        session.refresh(install=True)
        self.assertEqual(session.state, "blocked")
        self.assertEqual(local.read_text(), "pending")
        local.unlink()
        self.mac.export_game.side_effect = RuntimeError("test failure")
        session.refresh(install=True)
        self.assertEqual(session.state, "failed")
        self.assertEqual(self.mac.CURRENT.resolve(), self.first)

    def test_relaunch_requires_explicit_request_and_another_ready_bundle(self):
        session = self.session()
        self.publish(self.track, "second")
        session.refresh(install=True)
        # Replace only the launch and wait, not Git or filesystem operations.
        with patch.object(session, "refresh"), patch.object(self.mac.subprocess, "Popen") as start:
            process = start.return_value.__enter__.return_value
            process.poll.return_value = process.returncode = 0
            session.refresh.side_effect = lambda install: session.publish("ready")
            self.assertFalse(session.play())
            self.assertEqual(start.call_args[0][0][-1], "--apex-session=" + session.directory.name)
            (session.directory / "restart").write_text("restart")
            self.assertTrue(session.play())
            session.refresh.side_effect = lambda install: session.publish("failed")
            self.assertFalse(session.play())

    def test_offline_keeps_current_bundle(self):
        git(self.reader, "remote", "set-url", "origin", str(self.reader / "missing.git"))
        with self.assertRaises(subprocess.CalledProcessError):
            self.mac.update()
        self.assertEqual(self.mac.CURRENT.resolve(), self.first)
        self.assertTrue(self.mac.installed())


if __name__ == "__main__":
    unittest.main(verbosity=2)
