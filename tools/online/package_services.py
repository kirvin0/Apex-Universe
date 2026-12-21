"""Build the allowlisted companion bundle for the verified Windows release."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

base = Path(__file__).resolve().parents[2]
game = base / "games/apex-grand-prix"
online = base / "tools/online"
launcher = base / "tools/windows-update/launcher"


def launcher_fingerprint(sources):
    # Match the existing Windows publication on every checkout. Newlines in
    # scripts and JSON are not a reason to redistribute the Windows installer.
    fingerprint = hashlib.sha256()
    for item in sorted(sources, key=lambda path: path.as_posix().lower()):
        if item.name.endswith("_test.go"):
            continue
        data = item.read_bytes()
        if item.suffix.lower() in {".go", ".cs", ".iss", ".xaml", ".ps1", ".json", ".sha1"}:
            data = data.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
        fingerprint.update(item.name.encode() + b"\0" + data)
    return fingerprint.hexdigest()


def installer_for_release(staging, sources):
    # The reviewed, public thumbprint doubles as the opt-in. If the private key
    # later goes missing, release packaging must fail instead of going unsigned.
    signing = launcher / "signing"
    policy = signing / "publisher.sha1"
    if not policy.is_file():
        return launcher / "build/APEX-Launcher.exe"
    thumbprint = policy.read_text(encoding="ascii").strip()
    if not re.fullmatch(r"[a-fA-F0-9]{40}", thumbprint):
        raise ValueError("Invalid launcher publisher thumbprint")
    build_script = signing / "build-signed.ps1"
    sources.extend([policy, build_script, signing / "signed.iss"])
    target = Path(staging) / "signed"
    subprocess.run(["pwsh", "-NoProfile", "-NonInteractive", "-File", str(build_script),
                    "-Thumbprint", thumbprint, "-OutputDirectory", str(target)], check=True)
    return target / "MOTERRAIN-Launcher.exe"


def bundle(path, sha, build):
    if not re.fullmatch("[a-f0-9]{40}", sha):
        raise ValueError("unversioned build")
    files = [game / name for name in ("server.py", "qr.py", "valley_ground.py")] + [online/"relay.py", online/"cloud.py"]
    sources = [*launcher.glob("*.go"), *launcher.glob("*.cs"), *launcher.glob("*.iss"),
               *launcher.glob("*.xaml"), *launcher.glob("build.ps1"),
               *launcher.parent.glob("internal/delta/*.go"), *launcher.parent.glob("internal/delivery/*.go"),
               base/"art/installer/fleet/cars.json", *(base/"art/installer/fleet").glob("*.jpg")]
    with tempfile.TemporaryDirectory() as staging:
        installer = installer_for_release(staging, sources).read_bytes()
    fingerprint = launcher_fingerprint(sources)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for item in files:
            raw = item.read_bytes().replace(b"\r\n",b"\n")
            compile(raw, item.name, "exec")
            z.writestr(item.name,raw)
        z.writestr("APEX-Launcher.exe", installer)
        z.writestr("release.json",json.dumps(dict(revision=sha, build=build, launcher=fingerprint)))


if __name__ == "__main__":
    bundle(base/"build/APEX-services.zip",os.environ["GITHUB_SHA"],int(os.environ["APEX_LAUNCHER_BUILD"]))
