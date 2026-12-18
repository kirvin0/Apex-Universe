"""Export Godot, installer and browser icons from the approved square MOTERRAIN artwork.

Developer utility: requires Pillow. Source art remains unchanged.
"""
from pathlib import Path
from shutil import copyfile

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
BRAND = ROOT / "shared" / "brand"
ASSETS = ROOT / "games" / "apex-grand-prix" / "assets"
DESKTOP_SIZES = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)


def main():
    app = BRAND / "apex-grand-prix-app-icon.png"
    favicon = BRAND / "apex-grand-prix-favicon.png"
    with Image.open(app) as image:
        if image.width != image.height or image.width < 256:
            raise ValueError("Application artwork must be square and at least 256px")
        image.convert("RGBA").save(
            BRAND / "apex-grand-prix-desktop.ico",
            sizes=[(size, size) for size in DESKTOP_SIZES],
        )
    with Image.open(favicon) as image:
        if image.size != (32, 32):
            raise ValueError("Browser artwork must be 32x32px")
        image.convert("RGBA").save(
            ASSETS / "apex-grand-prix.ico", sizes=[(16, 16), (32, 32)]
        )
    copyfile(app, ROOT / "games/apex-grand-prix-godot/assets/brand/icon.png")
    copyfile(BRAND / "apex-grand-prix-desktop.ico", ROOT / "art/installer/apex.ico")
    copyfile(BRAND / "apex-grand-prix-desktop.ico", ASSETS / "apex-grand-prix-desktop.ico")
    for source in (app, favicon):
        copyfile(source, ASSETS / "brand" / source.name)
    print(f"Exported Godot PNG, application ICO ({len(DESKTOP_SIZES)} sizes) and browser ICO (2 sizes)")


if __name__ == "__main__":
    main()
