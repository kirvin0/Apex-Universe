from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parent
target = root.parent / "apex-manager-html5.zip"
paths = [root / "index.html", root / "styles.css", root / "brand.css", root / "race-weekend.css", root / "theme.css"]
for directory in ("src", "vendor", "assets"):
    paths.extend((root / directory).rglob("*"))

with ZipFile(target, "w", ZIP_DEFLATED) as archive:
    for path in sorted(paths):
        if path.is_file():
            archive.write(path, path.relative_to(root))

print(f"archive: {target}; bytes: {target.stat().st_size}")
