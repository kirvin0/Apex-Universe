"""Build the allowlisted companion bundle for the verified Windows release."""
import hashlib
import json
import os
from pathlib import Path
import re
import zipfile

base = Path(__file__).resolve().parents[2]
game = base / "games/apex-grand-prix"
online = base / "tools/online"
launcher = base / "tools/windows-update/launcher"


def bundle(path, sha, build):
    if not re.fullmatch("[a-f0-9]{40}", sha):
        raise ValueError("unversioned build")
    files = [game / name for name in ("server.py", "qr.py", "valley_ground.py")] + [online/"relay.py", online/"cloud.py"]
    sources = [*launcher.glob("*.go"), *launcher.glob("*.cs"), *launcher.glob("*.iss"),
               *launcher.glob("*.xaml"), *launcher.glob("build.ps1"),
               *launcher.parent.glob("internal/delta/*.go"), *launcher.parent.glob("internal/delivery/*.go"),
               base/"art/installer/fleet/cars.json", *(base/"art/installer/fleet").glob("*.jpg")]
    fingerprint = hashlib.sha256()
    for item in sorted(sources):
        if not item.name.endswith("_test.go"):
            fingerprint.update(item.name.encode()+b"\0"+item.read_bytes())
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for item in files:
            raw = item.read_bytes().replace(b"\r\n",b"\n")
            compile(raw, item.name, "exec")
            z.writestr(item.name,raw)
        z.write(launcher/"build/APEX-Launcher.exe","APEX-Launcher.exe")
        z.writestr("release.json",json.dumps(dict(revision=sha, build=build, launcher=fingerprint.hexdigest())))


if __name__ == "__main__":
    bundle(base/"build/APEX-services.zip",os.environ["GITHUB_SHA"],int(os.environ["APEX_LAUNCHER_BUILD"]))
