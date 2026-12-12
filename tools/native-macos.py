"""Build and launch the shared Godot game on macOS, with a receive-only update per launch."""
import argparse
import fcntl
import hashlib
import os
from pathlib import Path
import plistlib
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "games/apex-grand-prix-godot"
VERIFY = ROOT / "tools/godot-release/verify_package.gd"
GAME = "APEX Grand Prix.app"
# A File Provider (e.g. Documents in iCloud) can add FinderInfo mid-signature.
# Keep bundles outside the checkout and never mix different checkouts or player data.
CLONE = hashlib.sha256(os.fsencode(ROOT)).hexdigest()[:16]
STORE = Path.home() / "Library/Application Support/APEX Grand Prix/Builds" / CLONE
CURRENT = STORE / "current"
LOG = STORE / "launcher.log"
ERRORS = (OSError, RuntimeError, subprocess.SubprocessError)


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True, timeout=60).strip()


def synced_revision():
    if git("branch", "--show-current") != "main" or git("rev-parse", "--abbrev-ref", "@{u}") != "origin/main":
        raise RuntimeError("Обновление доступно на main с источником origin/main.")
    subprocess.run(["sh", "tools/git-sync.sh", "--receive-only"], cwd=ROOT, check=True)
    revision = git("rev-parse", "HEAD")
    if revision != git("rev-parse", "origin/main"):
        raise RuntimeError("Есть локальные коммиты. Выполните git sync.")
    return revision


def find_godot():
    candidates = [os.getenv("GODOT_BIN"), Path.home() / "Applications/Godot.app/Contents/MacOS/Godot",
                  "/Applications/Godot.app/Contents/MacOS/Godot", shutil.which("godot")]
    for path in candidates:
        if path and os.access(path, os.X_OK):
            version = subprocess.check_output([path, "--version"], text=True, timeout=30)
            if version.strip().startswith("4.7.2.stable"):
                return path
    raise RuntimeError("Нужен Godot 4.7.2 с шаблоном macOS. Укажите путь к исполняемому файлу в GODOT_BIN.")


def export_game(folder):
    engine = find_godot()

    def godot(step, *args):
        path = STORE / (step + ".log")
        print(step, flush=True)
        with path.open("wb") as stream:
            result = subprocess.run([engine, "--headless", *args], cwd=ROOT, stdout=stream,
                                    stderr=subprocess.STDOUT, timeout=900)
        output = path.read_text(errors="replace")
        if result.returncode or re.search(r"^(SCRIPT ERROR:|ERROR:)", output, re.M):
            raise RuntimeError(f"Ошибка Godot. Журнал {path}")
        return output

    app = folder / GAME
    godot("import", "--editor", "--path", PROJECT, "--import", "--quit")
    godot("export", "--path", PROJECT, "--export-release", "macOS", app)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    binary = app / "Contents/MacOS/APEX Grand Prix"
    archs = subprocess.check_output(["lipo", "-archs", binary], text=True).split()
    if not {"arm64", "x86_64"}.issubset(archs):
        raise RuntimeError("В сборке должны быть обе архитектуры Apple Silicon и Intel.")
    pack = app / "Contents/Resources/APEX Grand Prix.pck"
    output = godot("package", "--main-pack", pack, "--script", VERIFY)
    if not re.search(r"^PACKAGE: [1-9]\d* checks, 0 failures$", output, re.M):
        raise RuntimeError("Проверка игровых ресурсов не завершилась.")
    print(output.strip())


def installed():
    contents = CURRENT / GAME / "Contents"
    return ((contents / "MacOS/APEX Grand Prix").is_file()
            and (contents / "Resources/APEX Grand Prix.pck").is_file())


def is_current(revision):
    marker = CURRENT / "revision.txt"
    if not installed() or not marker.is_file():
        return False
    old = marker.read_text().strip()
    if old == revision:
        return True
    if not re.fullmatch(r"[a-f0-9]{40,64}", old):
        return False
    # Ignore changes to the manager, web version and documentation.
    return subprocess.run(["git", "diff", "--quiet", old, revision, "--",
                           "games/apex-grand-prix-godot", "tools/native-macos.py",
                           "tools/godot-release/verify_package.gd",
                           ":(exclude)games/apex-grand-prix-godot/README.md"], cwd=ROOT).returncode == 0


def update(local=False):
    revision = "local" if local else synced_revision()
    if not local and is_current(revision):
        print(f"APEX Grand Prix соответствует main {revision[:8]}.")
        return
    folder = Path(tempfile.mkdtemp(prefix="release-", dir=STORE))
    try:
        export_game(folder)
        if not local and (git("rev-parse", "HEAD") != revision or git("status", "--porcelain")):
            raise RuntimeError("Во время сборки изменились файлы. Установленная игра сохранена.")
        (folder / "revision.txt").write_text(revision + "\n")
        # A running game keeps its resolved bundle. Switch future launches atomically.
        link = STORE / "next"
        link.unlink(missing_ok=True)
        link.symlink_to(folder.name, target_is_directory=True)
        os.replace(link, CURRENT)
    except BaseException:
        if CURRENT.resolve() != folder:
            shutil.rmtree(folder, ignore_errors=True)
        raise
    print(f"Готово ({revision[:8]}) — {CURRENT / GAME}")


def remove_old_builds():
    # Only retire packages from this launcher, while holding the lock with no game open.
    current = CURRENT.resolve()
    if not installed():
        return
    for folder in STORE.glob("release-*"):
        if folder != current and not folder.is_symlink() and (folder / "revision.txt").is_file():
            shutil.rmtree(folder, ignore_errors=True)


def install_shortcut(destination):
    """Create a Finder entry pointing to this checkout, without embedding a second game."""
    app = destination.expanduser().resolve() / GAME
    if app.exists():
        raise RuntimeError(f"Файл уже существует — {app}")
    contents = app / "Contents"
    (contents / "MacOS").mkdir(parents=True)
    (contents / "Resources").mkdir()
    shutil.copyfile(CURRENT / GAME / "Contents/Resources/icon.icns", contents / "Resources/icon.icns")
    with (contents / "Info.plist").open("wb") as stream:
        plistlib.dump({"CFBundleName": "APEX Grand Prix", "CFBundlePackageType": "APPL",
                       "CFBundleIdentifier": "com.apexuniverse.grandprix.launcher",
                       "CFBundleExecutable": "launch", "CFBundleIconFile": "icon.icns",
                       "LSBackgroundOnly": True}, stream)
    executable = contents / "MacOS/launch"
    command = shlex.join([sys.executable, str(Path(__file__).resolve())])
    executable.write_text(f"""#!/bin/sh
if ! {command} > {shlex.quote(str(LOG))} 2>&1; then
    /usr/bin/open -t {shlex.quote(str(LOG))}
fi
""")
    executable.chmod(0o755)
    subprocess.run(["codesign", "--sign", "-", app], check=True)
    print(app)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--build-only", action="store_true", help="Собрать текущие файлы без Git")
    mode.add_argument("--update-only", action="store_true", help="Получить и проверить main без запуска")
    mode.add_argument("--shortcut", type=Path, help="Создать ярлык в указанной папке")
    args = parser.parse_args()
    STORE.mkdir(parents=True, exist_ok=True)
    with (STORE / "launch.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            if args.build_only or args.update_only or args.shortcut:
                raise RuntimeError("Закройте игру или дождитесь окончания обновления.")
            print("Игра или обновление уже запущены.")
            return
        if args.build_only or args.update_only:
            update(local=args.build_only)
            remove_old_builds()
            return
        first = not installed()
        if first:
            update()
        if args.shortcut:
            install_shortcut(args.shortcut)
            return
        # The launch lock stays held until the game exits, including double clicks.
        active = CURRENT.resolve()
        with subprocess.Popen(["/usr/bin/open", "-W", active / GAME]) as game:
            if not first:
                try:
                    update()
                except ERRORS as error:
                    print(f"Обновление отложено. {error}", file=sys.stderr)
            if game.wait() != 0:
                raise RuntimeError("macOS не удалось открыть игру.")
        remove_old_builds()


if __name__ == "__main__":
    try:
        main()
    except ERRORS as exc:
        sys.exit(f"APEX Grand Prix — {exc}")
