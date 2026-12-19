"""Replay the same test scripts against a pinned production tree and the working tree.

No editor/import, launcher, account code, production scenes or network. With no
--run/--check this only stages source files. Run simulation only in a free window.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess as sp
import sys

BASE = "8ed18c2363b6c5487d258243d6a4a01bff1f971a"
RELEASE = "9eea64323c9333a8519fa1291a80a88fa24be632"  # MOTERRAIN 2.1.1
HOOKS = ("scripts/driving/native_race.gd", "scripts/driving/native_vehicle.gd",
         "scripts/roam/drive.gd", "scripts/roam/valley_vehicle.gd")
HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
ROOT = PROJECT.parents[1]
LAB = ROOT / "work" / "06a"
PREFIX = PROJECT.relative_to(ROOT).as_posix() + "/"
SUITES = {
    "control": "tests/physics_06a/control.gd",
    "flows": "tests/physics_06a/flows.gd",
    "drive": "tests/physics_06a/drive.gd",
    "impact": "tests/physics_06a/impact.gd",
    "surfaces": "tests/physics_06a/surfaces.gd",
    "limits": "tests/physics_06a/limits.gd",
    "handling": "tests/vehicle_handling_test.gd",
    "tyres": "scripts/driving/tests/test_wheel_tyres.gd",
    "stock": "scripts/driving/tests/test_source_parity.gd",
    "valley": "tests/valley_physics_test.gd",
    "network": "scripts/network/tests/test_network.gd",  # in-memory FakeLink
    "race": "scripts/driving/tests/test_driving.gd",
}
DATA = ("data/catalog.json", "data/blackstone_axles.json", "data/source-fixtures.json")
DEP = re.compile(r'''(?:preload\(|load\(|extends\s+)["']res://([^"']+\.gd)["']''')
def protect(root, path):
    if not path.resolve().is_relative_to(root.resolve()) or path.is_symlink() or (
            hasattr(path, "is_junction") and path.is_junction()):
        raise RuntimeError(f"Outside the isolated lab: {path}")
    return path

def save(path, payload):
    protect(LAB, path)
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_bytes() == payload:
        return
    if path.exists() and path.stat().st_nlink > 1:
        raise RuntimeError("Not writing to a hard link")
    path.write_bytes(payload)

def stage(which, suite):
    protect(ROOT, LAB)
    folder = protect(LAB, LAB / which)
    tree = folder / "fixture"
    source = SUITES[suite]
    # Rehearse integration against committed dependencies only. Do not copy
    # a parallel worktree or paper over integration conflicts.
    ref = RELEASE if which == "release" else BASE
    if which == "release":
        sp.run(["git", "diff", "--quiet", BASE, RELEASE, "--", *[PREFIX + f for f in HOOKS]],
               cwd=ROOT, check=True)
    toc, classes = {}, []
    todo = [source, *DATA]
    if suite=="stock":
        todo += ["scripts/driving/tests/reference.json", "scripts/driving/tests/driver-inputs.json"]
    proc = sp.Popen(["git", "cat-file", "--batch"], cwd=ROOT, stdin=sp.PIPE, stdout=sp.PIPE)
    try:
        while todo:
            name = todo.pop()
            if name in toc:
                continue
            if not name.startswith(("tests/", "scripts/", "data/")) or ".." in name:
                raise RuntimeError(name)
            overlay = name.startswith("scripts/driving/physics/") or name in HOOKS
            if (which == "base" or (which == "release" and not overlay)) and not name.startswith("tests/physics_06a/"):
                proc.stdin.write(f"{ref}:{PREFIX}{name}\n".encode())
                proc.stdin.flush()
                meta = proc.stdout.readline().split()
                if len(meta) != 3 or meta[1] != b'blob':
                    raise RuntimeError(meta)
                payload = proc.stdout.read(int(meta[2]))
                assert proc.stdout.read(1) == b"\n"
            else:
                payload = protect(PROJECT, PROJECT / name).read_bytes()
            if name.endswith(".gd"):
                code = payload.decode("utf-8-sig")
                todo.extend(DEP.findall(code))
                klass = re.search(r"^class_name (\w+)", code, re.M)
                if klass:
                    classes.append({"base":"RefCounted", "class":klass[1], "icon":"",
                                    "is_abstract":False, "is_tool":False,
                                    "language":"GDScript", "path":"res://" + name})
            toc[name] = hashlib.sha256(payload).hexdigest()
            save(tree / name, payload)
    finally:
        proc.stdin.close()
        proc.wait()
    # This scratch-only project never contains the game's main scene or plugins.
    save(tree / "project.godot", b'config_version=5\n[application]\nconfig/name="MoterrainPhysics06A"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="MoterrainPhysics06A"\n[debug]\nfile_logging/enable_file_logging=false\n')
    save(tree / ".godot/global_script_class_cache.cfg", ("list=" + json.dumps(classes) + "\n").encode())
    save(folder / (suite + "-sources.json"), json.dumps(toc, sort_keys=True, indent=1).encode())
    return folder, tree, source

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", choices=SUITES)
    parser.add_argument("version", choices=("base", "new", "release", "both"), default="both", nargs="?")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--check", action="store_true", help="parse scripts only")
    action.add_argument("--run", action="store_true", help="fixed-step, headless, only when benchmarks are idle")
    parser.add_argument("--godot", default=os.environ.get("GODOT4", "godot"))
    parser.add_argument("--quick", action="store_true")
    args = parser.parse_args()
    if args.suite=="limits" and args.version not in ("new","release"):
        parser.error("limits tests the new solver API, use: limits new")
    for which in (["base", "new"] if args.version == "both" else [args.version]):
        folder, tree, source = stage(which, args.suite)
        env = os.environ.copy()
        for key in ("APPDATA","LOCALAPPDATA","TEMP","TMP","HOME","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME"):
            directory = protect(LAB, folder / key)
            directory.mkdir(exist_ok=True)
            env[key] = str(directory)
        profile = Path(env["APPDATA"] if os.name == "nt" else env["XDG_DATA_HOME"]) / "MoterrainPhysics06A"
        env["APEX_ISOLATED_ROOT"] = str(folder)
        env["PHYSICS_PROFILE"] = str(protect(LAB, profile))
        print(which, source, "profile", profile, flush=True)
        if not (args.check or args.run):
            continue
        options = dict(cwd=tree, env=env, stdout=sp.PIPE, stderr=sp.STDOUT, timeout=90)
        if os.name == "nt":
            options["creationflags"] = sp.CREATE_NO_WINDOW | sp.IDLE_PRIORITY_CLASS
        cmd = [args.godot, "--headless", "--audio-driver", "Dummy", "--max-fps", "60",
               "--path",str(tree),"--log-file",str(protect(LAB,folder / "engine.log")), "--single-threaded-scene"]
        if args.check:
            cmd.append("--check-only")
        else:
            # First actual execution is an isolated path probe with no game code.
            save(tree / "guard.gd", b'extends SceneTree\nfunc _initialize():\n\tprint("PROFILE ", ProjectSettings.globalize_path("user://"))\n\tquit()\n')
            res = sp.run(cmd + ["--script", "res://guard.gd"], **options)
            actual = next((Path(t[8:]) for t in res.stdout.decode("utf-8","replace").splitlines() if t.startswith("PROFILE ")), None)
            if res.returncode or not actual or actual.resolve() != profile.resolve():
                raise RuntimeError("Profile mismatch " + str(actual) + " " + str(res.stdout[:600]))
            print("Verified user://", actual, flush=True)
        tag = args.suite + ("-syntax" if args.check else "-quick" if args.quick else "")
        res = sp.run(cmd + ["--script", "res://" + source, "--", which] + (["quick"] if args.quick else []), **options)
        save(folder / (tag + ".log"), res.stdout)
        output = res.stdout.decode("utf-8", "replace")
        print(output[:1200] if "ERROR" in output else output.split("RESULT ",1)[0][-600:] + (output.splitlines()[-1] if "RESULT " in output else ""))
        if args.run and source.startswith("tests/physics_06a/"):
            row = next((line[7:] for line in output.splitlines() if line.startswith("RESULT ")), None)
            if not row:
                raise RuntimeError("Missing summary")
            result = json.loads(row)
            result["dependencies"] = RELEASE if which == "release" else BASE
            result["source_index"] = suite_index = tag + "-sources.json"
            if tag != args.suite:
                save(folder / suite_index, (folder / (args.suite + "-sources.json")).read_bytes())
            save(folder / (tag + ".json"), json.dumps(result, indent=1).encode())
        if res.returncode or "SCRIPT ERROR" in output or "ERROR:" in output:
            sys.exit(res.returncode or 1)

if __name__ == "__main__":
    main()
