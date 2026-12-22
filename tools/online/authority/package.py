"""Build a small, headless project from the exact game physics dependency tree."""
from pathlib import Path
import re
import sys
import tarfile

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[2] / "games/apex-grand-prix-godot"


def build(dest):
    dest.mkdir(parents=True, exist_ok=True)
    pending = {"server.gd", "data/catalog.json"}
    files = set()
    while pending:
        name = pending.pop()
        if name in files:
            continue
        path = HERE / name if name == "server.gd" else GAME / name
        raw = path.read_bytes().replace(b"\r\n", b"\n")
        (dest / name).parent.mkdir(parents=True, exist_ok=True)
        (dest / name).write_bytes(raw)
        files.add(name)
        if name.endswith(".gd"):
            pending.update(re.findall(r'"res://([\w/-]+\.(?:gd|json))"', raw.decode()))
    (dest/"project.godot").write_text('''config_version=5
[application]
config/name="MoterrainRace"
[rendering]
renderer/rendering_method="gl_compatibility"
''', encoding="utf-8")
    files.add("project.godot")
    with tarfile.open(dest.with_suffix(".tar.gz"), "w:gz") as archive:
        for name in sorted(files):
            archive.add(dest/name, arcname=name)
    print("Race package:", len(files), "files")


if __name__ == "__main__":
    build(Path(sys.argv[1]))
