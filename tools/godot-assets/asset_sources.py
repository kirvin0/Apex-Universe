"""Keep authored .blend masters separate from generated candidates.

Promotion is explicit, hash guarded, staged on the master's filesystem, and
retains a verified content-addressed prior .blend. Use an uncompressed candidate
(``bpy.ops.wm.save_as_mainfile(..., compress=False)``), or legacy gzip. Structural
container validation is not a Blender load/geometry/visual acceptance check.
Cooperating promoters are locked; do not save from Blender during promotion's
final compare/rename window. No portable filesystem offers a CAS rename against
an unrelated application's simultaneous save.
"""
import argparse
from contextlib import contextmanager, suppress
from datetime import datetime, timezone
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import sys
import tempfile


def sha256(path):
    """Hash actual file bytes without loading the entire source into memory."""
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _json_bytes(value):
    try:
        return json.dumps(value, sort_keys=True, separators=(",", ":"),
                          ensure_ascii=False, allow_nan=False).encode("utf-8")
    except (TypeError, ValueError) as error:
        raise ValueError("Source metadata must be finite JSON data") from error


def generator_params_sha256(params):
    """Canonical JSON hash; nested object key order does not change provenance."""
    return hashlib.sha256(_json_bytes(params)).hexdigest()


def select_source(master, candidate=None, regenerate=False):
    """Choose input only; a normal build always keeps an existing authored master."""
    master = Path(master).resolve()
    if master.is_file() and not regenerate:
        return master
    if master.exists() and not master.is_file():
        raise ValueError("Master is not a regular file")
    if candidate is None:
        raise FileNotFoundError("A readable candidate is required when no master is selected")
    candidate = Path(candidate).resolve()
    if candidate == master or (master.exists() and candidate.exists()
                               and os.path.samefile(master, candidate)):
        raise ValueError("Regeneration candidate must be separate from the master")
    if not candidate.is_file():
        raise FileNotFoundError(candidate)
    return candidate


def _validate_blend(path):
    # Blender's published v0/v1 header and BHead layouts, not third-party code:
    # source/blender/blenloader_core/BLO_core_{blend_header,bhead}.hh (v5.3.0).
    with path.open("rb") as raw:
        magic = raw.read(4)
    if magic == b"\x28\xb5\x2f\xfd":
        raise ValueError("Zstd candidates require Blender validation; save with compress=False")
    opener = gzip.open if magic[:2] == b"\x1f\x8b" else open
    try:
        with opener(path, "rb") as stream:
            first = stream.read(12)
            if (len(first) == 12 and first[:7] == b"BLENDER" and first[7:8] in (b"_", b"-")
                    and first[8:9] in (b"v", b"V") and first[9:].isdigit()):
                order = "<" if first[8:9] == b"v" else ">"
                block = struct.Struct(order + ("4siIii" if first[7:8] == b"_" else "4siQii"))
                modern = False
            elif first == b"BLENDER17-01":
                rest = stream.read(5)
                if len(rest) != 5 or rest[:1] != b"v" or not rest[1:].isdigit():
                    raise ValueError("Invalid Blender v1 header")
                block, modern = struct.Struct("<4siQqq"), True
            else:
                raise ValueError("Invalid or unsupported Blender file header")
            seen = set()
            while True:
                header = stream.read(block.size)
                if len(header) != block.size:
                    raise ValueError("Truncated Blender block header or missing ENDB")
                code, a, _address, b, count = block.unpack(header)
                length, dna_index = (b, a) if modern else (a, b)
                if length < 0 or count < 0 or dna_index < 0:
                    raise ValueError("Invalid Blender block dimensions")
                if code == b"ENDB":
                    if length or stream.read(1) or not {b"GLOB", b"DNA1"}.issubset(seen):
                        raise ValueError("Incomplete Blender container")
                    return
                remaining = length
                if code == b"DNA1":
                    if remaining < 4 or stream.read(4) != b"SDNA":
                        raise ValueError("Invalid Blender DNA block")
                    remaining -= 4
                while remaining:
                    chunk = stream.read(min(remaining, 1024 * 1024))
                    if not chunk:
                        raise ValueError("Truncated Blender block payload")
                    remaining -= len(chunk)
                seen.add(code)
    except (EOFError, struct.error, gzip.BadGzipFile) as error:
        raise ValueError("Unreadable Blender container") from error


def _stage_bytes(data, directory):
    fd, name = tempfile.mkstemp(prefix=".asset-source-", suffix=".tmp", dir=directory)
    path = Path(name)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        return path
    except BaseException:
        with suppress(OSError):
            path.unlink()
        raise


def _stage_copy(source, directory):
    fd, name = tempfile.mkstemp(prefix=".asset-source-", suffix=".tmp", dir=directory)
    path = Path(name)
    try:
        digest = hashlib.sha256()
        with os.fdopen(fd, "wb") as output, source.open("rb") as stream:
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                output.write(chunk)
                digest.update(chunk)
            output.flush()
            os.fsync(output.fileno())
        copied = digest.hexdigest()
        if sha256(path) != copied or sha256(source) != copied:
            raise ValueError("Source changed during staging or staged copy verification failed")
        return path, copied
    except BaseException:
        with suppress(OSError):
            path.unlink()
        raise


def _master_hash(master, expected):
    if master.exists():
        if not master.is_file():
            raise ValueError("Master is not a regular file")
        if not isinstance(expected, str) or not re.fullmatch(r"[0-9a-fA-F]{64}", expected):
            raise ValueError("Existing master requires its expected SHA256")
        actual = sha256(master)
        if actual != expected.lower():
            raise ValueError("Master SHA256 mismatch; authored source was preserved")
        return actual
    if expected is not None:
        raise ValueError("Expected master is missing; refusing an unguarded initial install")
    return None


@contextmanager
def _promotion_lock(master):
    lock = master.with_name(master.name + ".promotion.lock")
    fd = os.open(lock, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        os.close(fd)
        yield
    finally:
        with suppress(OSError):
            lock.unlink()


def promote_candidate(candidate, master, expected_master_sha256, history_dir,
                      source_manifest_path=None, metadata=None):
    """Promote only a structurally valid staged candidate with an exact master guard.

    ``metadata`` may contain ``generator_params`` and/or a precomputed
    ``generator_params_sha256``; conflicting hashes are refused. JSON metadata is
    preserved under its own key and cannot overwrite authoritative file hashes.
    Manifest staging/rename finishes before the final atomic master rename. If
    that rename fails, the previous manifest bytes are restored. An interruption
    or power loss between these two renames can leave a manifest/master mismatch,
    which must be handled as a refusal by the next caller, never regeneration.
    """
    candidate, master = Path(candidate).resolve(), Path(master).resolve()
    history_dir = Path(history_dir).resolve()
    manifest = Path(source_manifest_path).resolve() if source_manifest_path is not None else None
    if manifest == master.with_name(master.name + ".promotion.lock"):
        raise ValueError("Manifest must be separate from the promotion lock")
    if candidate == master or (candidate.exists() and master.exists()
                               and os.path.samefile(candidate, master)):
        raise ValueError("Candidate must be separate from the authored master")
    if manifest in (master, candidate) or (manifest and manifest.exists() and any(
            p.exists() and os.path.samefile(manifest, p) for p in (master, candidate))):
        raise ValueError("Manifest must be separate from source files")
    if not candidate.is_file():
        raise FileNotFoundError(candidate)
    metadata = {} if metadata is None else metadata
    if not isinstance(metadata, dict):
        raise ValueError("Source metadata must be a JSON object")
    metadata = json.loads(_json_bytes(metadata))
    params_hash = metadata.get("generator_params_sha256")
    if params_hash is not None:
        if not isinstance(params_hash, str) or not re.fullmatch(r"[0-9a-fA-F]{64}", params_hash):
            raise ValueError("Invalid generator parameter SHA256")
        params_hash = params_hash.lower()
    if "generator_params" in metadata:
        computed = generator_params_sha256(metadata["generator_params"])
        if params_hash is not None and computed != params_hash:
            raise ValueError("Generator parameters do not match their supplied SHA256")
        params_hash = computed
    # Refuse stale/missing guards before creating even staging/lock files.
    _master_hash(master, expected_master_sha256)
    master.parent.mkdir(parents=True, exist_ok=True)
    temporary = []
    with _promotion_lock(master):
        previous = _master_hash(master, expected_master_sha256)
        manifest_changed = False
        manifest_rollback = None
        try:
            staged, candidate_hash = _stage_copy(candidate, master.parent)
            temporary.append(staged)
            _validate_blend(staged)
            backup = None
            if previous:
                history_dir.mkdir(parents=True, exist_ok=True)
                backup = history_dir / (master.stem + "." + previous + ".blend")
                if manifest == backup or (manifest and manifest.exists() and backup.exists()
                                          and os.path.samefile(manifest, backup)):
                    raise ValueError("Manifest must not replace the prior source history")
                if backup.exists():
                    if sha256(backup) != previous:
                        raise ValueError("Existing history copy failed SHA256 verification")
                else:
                    prior_stage, prior_hash = _stage_copy(master, history_dir)
                    temporary.append(prior_stage)
                    if prior_hash != previous:
                        raise ValueError("Master changed while its history copy was staged")
                    os.replace(prior_stage, backup)
                    if sha256(backup) != previous:
                        raise ValueError("History copy failed SHA256 verification")
            record = {"ok": True, "schema_version": 1, "master": str(master),
                      "master_sha256": candidate_hash, "candidate_sha256": candidate_hash,
                      "previous_master_sha256": previous,
                      "history_path": str(backup) if backup else None,
                      "generator_params_sha256": params_hash, "metadata": metadata,
                      "promoted_utc": datetime.now(timezone.utc).isoformat()}
            if manifest:
                manifest.parent.mkdir(parents=True, exist_ok=True)
                staged_manifest = _stage_bytes(_json_bytes(record) + b"\n", manifest.parent)
                temporary.append(staged_manifest)
                if manifest.exists():
                    manifest_rollback = _stage_bytes(manifest.read_bytes(), manifest.parent)
                    temporary.append(manifest_rollback)
                _master_hash(master, expected_master_sha256)
                os.replace(staged_manifest, manifest)
                manifest_changed = True
            _master_hash(master, expected_master_sha256)
            os.replace(staged, master)
            return record
        except BaseException:
            if manifest_changed:
                if manifest_rollback:
                    os.replace(manifest_rollback, manifest)
                else:
                    manifest.unlink()
            raise
        finally:
            for path in temporary:
                with suppress(OSError):
                    path.unlink(missing_ok=True)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    hash_parser = sub.add_parser("sha256")
    hash_parser.add_argument("path")
    select = sub.add_parser("select")
    select.add_argument("master")
    select.add_argument("--candidate")
    select.add_argument("--regenerate", action="store_true")
    promote = sub.add_parser("promote")
    promote.add_argument("candidate")
    promote.add_argument("master")
    promote.add_argument("--expected-master-sha256")
    promote.add_argument("--history-dir", required=True)
    promote.add_argument("--source-manifest")
    promote.add_argument("--metadata", default="{}", help="JSON object with generator provenance")
    args = parser.parse_args(argv)
    try:
        if args.command == "sha256":
            result = {"ok": True, "sha256": sha256(args.path)}
        elif args.command == "select":
            result = {"ok": True, "source": str(select_source(args.master, args.candidate, args.regenerate))}
        else:
            result = promote_candidate(args.candidate, args.master, args.expected_master_sha256,
                                       args.history_dir, args.source_manifest,
                                       metadata=json.loads(args.metadata))
        print(json.dumps(result, ensure_ascii=False))
        return 0
    except (OSError, ValueError) as error:
        print(json.dumps({"ok": False, "error": str(error)}, ensure_ascii=False), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
