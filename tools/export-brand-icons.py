"""Export Windows/browser icons from the approved square APEX artwork.

Developer utility: requires Pillow. Source art remains unchanged.
"""
from pathlib import Path
from shutil import copyfile

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
BRAND = ROOT / "shared" / "brand"
ASSETS = ROOT / "games" / "apex-grand-prix" / "assets"


def main():
    app = BRAND / "apex-grand-prix-app-icon.png"
    favicon = BRAND / "apex-grand-prix-favicon.png"
    with Image.open(app) as image:
        if image.width != image.height or image.width < 256:
            raise ValueError("Application artwork must be square and at least 256px")
        image.convert("RGBA").save(
            BRAND / "apex-grand-prix-desktop.ico",
            sizes=[(size, size) for size in (16, 24, 32, 48, 64, 128, 256)],
        )
    copyfile(BRAND / "apex-grand-prix-desktop.ico", ASSETS / "apex-grand-prix-desktop.ico")
    with Image.open(favicon) as image:
        if image.size != (32, 32):
            raise ValueError("Browser artwork must be 32x32px")
        image.convert("RGBA").save(
            ASSETS / "apex-grand-prix.ico", sizes=[(16, 16), (32, 32)]
        )
    for source in (app, favicon):
        copyfile(source, ASSETS / "brand" / source.name)
    print("Exported application ICO (7 sizes) and browser ICO (2 sizes)")


if __name__ == "__main__":
    main()
