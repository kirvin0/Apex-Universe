"""Install the signed native front end for this Mac's MOTERRAIN checkout."""
from pathlib import Path
import os
import plistlib
import runpy
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tools/native-macos.py"
ID = "ru.moterrain.launcher"


def main():
    data = runpy.run_path(str(SCRIPT))
    if not data["installed"]():
        subprocess.run(["/usr/bin/python3", SCRIPT, "--update-only"], check=True)
    icon = data["CURRENT"] / data["GAME"] / "Contents/Resources/icon.icns"
    destination = Path.home() / "Applications"
    destination.mkdir(exist_ok=True)
    final = destination / "MOTERRAIN Launcher.app"
    if final.exists():
        with (final / "Contents/Info.plist").open("rb") as src:
            if plistlib.load(src).get("CFBundleIdentifier") != ID:
                raise RuntimeError("Имя занято другим приложением")
    with tempfile.TemporaryDirectory(dir=destination) as tmp:
        app = Path(tmp) / final.name
        contents = app / "Contents"
        resources = contents / "Resources"
        resources.mkdir(parents=True)
        (contents / "MacOS").mkdir()
        shutil.copyfile(icon, resources / "icon.icns")
        shutil.copyfile(ROOT / "tools/macos/aurora-dusk.png", resources / "Aurora.png")
        shutil.copyfile(data["PROJECT"] / "assets/brand/logo.png", resources / "Wordmark.png")
        with (contents / "Info.plist").open("wb") as dst:
            plistlib.dump(dict(CFBundleName="MOTERRAIN Launcher", CFBundleIdentifier=ID,
                               CFBundleVersion="2", CFBundleShortVersionString="1.1",
                               CFBundlePackageType="APPL", CFBundleExecutable="Launcher",
                               CFBundleIconFile="icon.icns", NSHighResolutionCapable=True,
                               GameScript=str(SCRIPT), BuildStore=str(data["STORE"])), dst)
        subprocess.run(["/usr/bin/swiftc", "-O", ROOT / "tools/macos/Launcher.swift",
                        ROOT / "tools/macos/LauncherView.swift", "-o", contents / "MacOS/Launcher"], check=True)
        subprocess.run(["/usr/bin/codesign", "--force", "--sign", "-", app], check=True)
        subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "--deep", app], check=True)
        old = Path(tmp) / "previous.app"
        if final.exists():
            os.replace(final, old)
        try:
            os.replace(app, final)
        except OSError:
            if old.exists():
                os.replace(old, final)
            raise
    print(final)


if __name__ == "__main__":
    main()
