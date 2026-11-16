"""Source promotion must preserve authored files on refusal or I/O failure."""
import hashlib
import gzip
import importlib.util
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


MODULE = Path(__file__).resolve().parents[1] / "asset_sources.py"
if MODULE.exists():
    SPEC = importlib.util.spec_from_file_location("asset_sources", MODULE)
    SOURCES = importlib.util.module_from_spec(SPEC)
    SPEC.loader.exec_module(SOURCES)
else:
    SOURCES = None


def blend_bytes(label=b"generated", modern=True):
    """Independent block-framing fixture for the two published Blender layouts."""
    if modern:
        header = b"BLENDER17-01v0503"
        block = lambda code, data: struct.pack("<4siQqq", code, 0, 0, len(data), 1) + data
    else:
        header = b"BLENDER-v405"
        block = lambda code, data: struct.pack("<4siQii", code, len(data), 0, 0, 1) + data
    return (header + block(b"GLOB", label) + block(b"DNA1", b"SDNA" + label)
            + block(b"ENDB", b""))


class AssetSourceTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(SOURCES, "Authored .blend source protection is missing")
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.master = self.root / "source" / "master.blend"
        self.master.parent.mkdir()
        self.candidate = self.root / "candidate.blend"
        self.candidate.write_bytes(blend_bytes())
        self.history = self.root / "history"
        self.manifest = self.root / "source.json"

    def promote(self, expected=None, **kwargs):
        return SOURCES.promote_candidate(
            self.candidate, self.master, expected, self.history,
            source_manifest_path=self.manifest, **kwargs)

    def authored(self):
        self.master.write_bytes(blend_bytes(b"hand-authored", modern=False))
        return hashlib.sha256(self.master.read_bytes()).hexdigest()

    def test_sha256_streams_real_file_content(self):
        path = self.root / "hash.bin"
        path.write_bytes(b"abc")
        self.assertEqual(SOURCES.sha256(path),
                         "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")

    def test_ordinary_build_keeps_manually_edited_master_over_candidate(self):
        self.authored()
        before = self.master.read_bytes()
        self.assertEqual(SOURCES.select_source(self.master, self.candidate), self.master)
        self.assertEqual(self.master.read_bytes(), before)

    def test_explicit_regeneration_selects_candidate_without_promoting_it(self):
        self.authored()
        before = self.master.read_bytes()
        self.assertEqual(SOURCES.select_source(self.master, self.candidate, regenerate=True),
                         self.candidate)
        self.assertEqual(self.master.read_bytes(), before)

    def test_missing_master_uses_candidate_but_missing_regeneration_candidate_refuses(self):
        self.assertEqual(SOURCES.select_source(self.master, self.candidate), self.candidate)
        with self.assertRaises((ValueError, FileNotFoundError)):
            SOURCES.select_source(self.master, regenerate=True)

    def test_initial_install_writes_verified_master_and_manifest(self):
        result = self.promote(metadata={"generator": "test", "generator_params": {"seat": 2}})
        self.assertTrue(result["ok"])
        self.assertEqual(self.master.read_bytes(), self.candidate.read_bytes())
        manifest = json.loads(self.manifest.read_text(encoding="utf-8"))
        self.assertEqual(manifest["master_sha256"], hashlib.sha256(self.master.read_bytes()).hexdigest())
        self.assertEqual(manifest["metadata"]["generator"], "test")
        self.assertIsNone(result["previous_master_sha256"])
        self.assertFalse(list(self.history.glob("*.blend")))

    def test_safe_upgrade_keeps_hash_verified_previous_blend_in_history(self):
        expected = self.authored()
        before = self.master.read_bytes()
        result = self.promote(expected)
        backup = Path(result["history_path"])
        self.assertEqual(backup.parent, self.history)
        self.assertEqual(backup.suffix, ".blend")
        self.assertEqual(backup.read_bytes(), before)
        self.assertEqual(hashlib.sha256(backup.read_bytes()).hexdigest(), expected)
        self.assertEqual(self.master.read_bytes(), self.candidate.read_bytes())

    def test_edited_master_rejects_stale_expected_hash_without_any_replacement(self):
        expected = self.authored()
        edited = blend_bytes(b"manual edit after expected hash")
        self.master.write_bytes(edited)
        with self.assertRaises(ValueError):
            self.promote(expected)
        self.assertEqual(self.master.read_bytes(), edited)
        self.assertFalse(self.manifest.exists())

    def test_existing_master_rejects_missing_expected_hash(self):
        self.authored()
        before = self.master.read_bytes()
        with self.assertRaises(ValueError):
            self.promote()
        self.assertEqual(self.master.read_bytes(), before)

    def test_expected_existing_master_cannot_silently_be_missing(self):
        with self.assertRaises(ValueError):
            self.promote("a" * 64)
        self.assertFalse(self.master.exists())

    def test_invalid_or_truncated_candidate_never_replaces_master(self):
        expected = self.authored()
        before = self.master.read_bytes()
        for data in (b"", b"not a blend", b"BLENDER17-01v0503",
                     blend_bytes()[:-4], b"BLENDER-v405" + b"GLOB"):
            with self.subTest(data=data[:20]):
                self.candidate.write_bytes(data)
                with self.assertRaises(ValueError):
                    self.promote(expected)
                self.assertEqual(self.master.read_bytes(), before)

    def test_unreadable_candidate_never_replaces_master(self):
        expected = self.authored()
        before = self.master.read_bytes()
        original = Path.open

        def denied(path, *args, **kwargs):
            if path == self.candidate:
                raise PermissionError("synthetic OS read refusal")
            return original(path, *args, **kwargs)

        with patch.object(Path, "open", denied):
            with self.assertRaises(PermissionError):
                self.promote(expected)
        self.assertEqual(self.master.read_bytes(), before)

    def test_failed_manifest_staging_leaves_existing_master_untouched(self):
        expected = self.authored()
        before = self.master.read_bytes()
        self.manifest.parent.joinpath("blocked").write_bytes(b"a file")
        self.manifest = self.root / "blocked" / "source.json"
        with self.assertRaises(OSError):
            self.promote(expected)
        self.assertEqual(self.master.read_bytes(), before)

    def test_failed_atomic_master_replace_restores_previous_manifest(self):
        expected = self.authored()
        before = self.master.read_bytes()
        old_manifest = b'{"master_sha256":"previous","note":"keep exact bytes"}'
        self.manifest.write_bytes(old_manifest)
        original = SOURCES.os.replace

        def denied(src, dst):
            if Path(dst) == self.master:
                raise PermissionError("synthetic atomic replace refusal")
            return original(src, dst)

        with patch.object(SOURCES.os, "replace", denied):
            with self.assertRaises(PermissionError):
                self.promote(expected)
        self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(self.manifest.read_bytes(), old_manifest)
        self.assertFalse(list(self.master.parent.glob("*.tmp")))

    def test_generator_parameter_hash_is_order_independent_but_content_sensitive(self):
        a = {"seat": 2, "wheel": {"width": 4, "radius": 3}}
        b = {"wheel": {"radius": 3, "width": 4}, "seat": 2}
        first = self.promote(metadata={"generator_params": a})
        second = self.promote(first["master_sha256"], metadata={"generator_params": b})
        canonical = b'{"seat":2,"wheel":{"radius":3,"width":4}}'
        self.assertEqual(first["generator_params_sha256"], hashlib.sha256(canonical).hexdigest())
        self.assertEqual(first["generator_params_sha256"], second["generator_params_sha256"])
        third = self.promote(second["master_sha256"], metadata={"generator_params": {"seat": 3}})
        self.assertNotEqual(second["generator_params_sha256"], third["generator_params_sha256"])

    def test_invalid_metadata_cannot_touch_master(self):
        expected = self.authored()
        before = self.master.read_bytes()
        with self.assertRaises(ValueError):
            self.promote(expected, metadata={"generator_params": {"radius": float("nan")}})
        self.assertEqual(self.master.read_bytes(), before)

    def test_master_alias_cannot_be_used_as_regeneration_candidate(self):
        expected = self.authored()
        with self.assertRaises(ValueError):
            SOURCES.promote_candidate(self.master, self.master, expected, self.history)
        with self.assertRaises(ValueError):
            SOURCES.select_source(self.master, self.master, regenerate=True)

    def test_manifest_cannot_overwrite_the_verified_history_blend(self):
        expected = self.authored()
        before = self.master.read_bytes()
        self.manifest = self.history / (self.master.stem + "." + expected + ".blend")
        with self.assertRaises(ValueError):
            self.promote(expected)
        self.assertEqual(self.master.read_bytes(), before)
        if self.manifest.exists():
            self.assertEqual(self.manifest.read_bytes(), before)

    def test_corrupted_existing_history_is_never_overwritten_or_accepted(self):
        expected = self.authored()
        before = self.master.read_bytes()
        self.history.mkdir()
        backup = self.history / (self.master.stem + "." + expected + ".blend")
        backup.write_bytes(b"corrupted archive")
        with self.assertRaises(ValueError):
            self.promote(expected)
        self.assertEqual(backup.read_bytes(), b"corrupted archive")
        self.assertEqual(self.master.read_bytes(), before)

    def test_supplied_generator_hash_is_preserved_and_conflicting_parameters_refuse(self):
        supplied = "a" * 64
        result = self.promote(metadata={"generator_params_sha256": supplied})
        self.assertEqual(result["generator_params_sha256"], supplied)
        before = self.master.read_bytes()
        with self.assertRaises(ValueError):
            self.promote(result["master_sha256"], metadata={
                "generator_params_sha256": supplied, "generator_params": {"seat": 2}})
        self.assertEqual(self.master.read_bytes(), before)

    def test_gzip_container_is_validated_and_zstd_candidate_fails_safely(self):
        self.candidate.write_bytes(gzip.compress(blend_bytes()))
        result = self.promote()
        self.assertEqual(self.master.read_bytes(), self.candidate.read_bytes())
        before = self.master.read_bytes()
        self.candidate.write_bytes(b"\x28\xb5\x2f\xfd" + b"unverified compressed data")
        with self.assertRaises(ValueError):
            self.promote(result["master_sha256"])
        self.assertEqual(self.master.read_bytes(), before)

    def test_existing_promotion_lock_refuses_without_deleting_another_lock(self):
        expected = self.authored()
        before = self.master.read_bytes()
        lock = self.master.with_name(self.master.name + ".promotion.lock")
        lock.write_bytes(b"another promoter")
        with self.assertRaises(FileExistsError):
            self.promote(expected)
        self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(lock.read_bytes(), b"another promoter")

    def test_manifest_cannot_alias_promotion_lock(self):
        expected = self.authored()
        before = self.master.read_bytes()
        self.manifest = self.master.with_name(self.master.name + ".promotion.lock")
        with self.assertRaises(ValueError):
            self.promote(expected)
        self.assertEqual(self.master.read_bytes(), before)

    def test_cli_initial_install_then_stale_update_returns_failure_without_overwrite(self):
        command = [sys.executable, str(MODULE), "promote", str(self.candidate), str(self.master),
                   "--history-dir", str(self.history), "--source-manifest", str(self.manifest)]
        first = subprocess.run(command, text=True, capture_output=True)
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertTrue(json.loads(first.stdout)["ok"])
        edited = blend_bytes(b"manual CLI edit")
        self.master.write_bytes(edited)
        second = subprocess.run(command + ["--expected-master-sha256", "0" * 64],
                                text=True, capture_output=True)
        self.assertNotEqual(second.returncode, 0)
        self.assertEqual(self.master.read_bytes(), edited)
        self.assertFalse(json.loads(second.stderr)["ok"])


if __name__ == "__main__":
    unittest.main()
