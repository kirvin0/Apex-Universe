"""Build and launch the shared Godot game on macOS, with a receive-only update per launch."""
import argparse
import fcntl
import hashlib
import json
import os
from contextlib import contextmanager
from pathlib import Path
import plistlib
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "games/apex-grand-prix-godot"
VERIFY = ROOT / "tools/godot-release/verify_package.gd"
GAME = "MOTERRAIN.app"
# A File Provider (e.g. Documents in iCloud) can add FinderInfo mid-signature.
# Keep bundles outside the checkout and never mix different checkouts or player data.
CLONE = hashlib.sha256(os.fsencode(ROOT)).hexdigest()[:16]
STORE = Path.home() / "Library/Application Support/APEX Grand Prix/Builds" / CLONE
CURRENT = STORE / "current"
LOG = STORE / "launcher.log"
ERRORS = (OSError, RuntimeError, subprocess.SubprocessError)


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True, timeout=60).strip()


def synced_revision(check_only=False, checked=None):
    if git("branch", "--show-current") != "main" or git("rev-parse", "--abbrev-ref", "@{u}") != "origin/main":
        raise RuntimeError("Обновление доступно на main с источником origin/main.")
    flags = ["--check-only" if check_only else "--receive-only"]
    if checked:
        flags = ["--apply-checked", checked]
    subprocess.run(["sh", "tools/git-sync.sh", *flags], cwd=ROOT, check=True,
                   env=dict(os.environ, GIT_HTTP_LOW_SPEED_LIMIT="256", GIT_HTTP_LOW_SPEED_TIME="45"))
    if check_only:
        return git("rev-parse", "origin/main")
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


@contextmanager
def build_project(folder):
    """Keep the editor's platform-specific .import rewrites out of the Git checkout."""
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        project = Path(temp) / PROJECT.name
        # Clone on APFS, including the incremental import cache. Neither hard
        # links nor restoring tracked files after export are safe during edits.
        if sys.platform == "darwin":
            subprocess.run(["/bin/cp", "-cRp", PROJECT, project], check=True)
        else:
            shutil.copytree(PROJECT, project)
        yield project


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
    with build_project(folder) as project:
        godot("import", "--editor", "--path", project, "--import", "--quit")
        godot("export", "--path", project, "--export-release", "macOS", app)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    binary = app / "Contents/MacOS/MOTERRAIN"
    archs = subprocess.check_output(["lipo", "-archs", binary], text=True).split()
    if not {"arm64", "x86_64"}.issubset(archs):
        raise RuntimeError("В сборке должны быть обе архитектуры Apple Silicon и Intel.")
    pack = app / "Contents/Resources/MOTERRAIN.pck"
    output = godot("package", "--main-pack", pack, "--script", VERIFY)
    if not re.search(r"^PACKAGE: [1-9]\d* checks, 0 failures$", output, re.M):
        raise RuntimeError("Проверка игровых ресурсов не завершилась.")
    print(output.strip())


def installed():
    contents = CURRENT / GAME / "Contents"
    return ((contents / "MacOS/MOTERRAIN").is_file()
            and (contents / "Resources/MOTERRAIN.pck").is_file())


def changed_files(revision):
    """Count paths from tree metadata only, without materializing old assets."""
    marker = CURRENT / "revision.txt"
    if not installed() or not marker.is_file():
        return None
    old = marker.read_text().strip()
    if old == revision:
        return 0
    if not re.fullmatch(r"[a-f0-9]{40,64}", old):
        return None
    result = subprocess.run(["git", "diff", "--no-renames", "--name-only", "-z", old, revision, "--",
                             "games/apex-grand-prix-godot", "tools/native-macos.py", "tools/git-sync.sh",
                             "tools/godot-release/verify_package.gd",
                             ":(exclude)games/apex-grand-prix-godot/README.md"],
                            cwd=ROOT, stdout=subprocess.PIPE)
    return result.stdout.count(b"\0") if result.returncode == 0 else None


def is_current(revision):
    return changed_files(revision) == 0


def update(local=False, revision=None):
    revision = "local" if local else (revision or synced_revision())
    if not local and is_current(revision):
        print(f"MOTERRAIN соответствует main {revision[:8]}.")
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


def version_at(revision):
    if not re.fullmatch(r"[a-f0-9]{40,64}", revision):
        return ""
    try:
        config = git("show", revision + ":games/apex-grand-prix-godot/project.godot")
    except subprocess.CalledProcessError:
        return ""
    match = re.search(r'^config/version="([0-9.]+)"', config, re.M)
    return match[1] if match else ""


class GameSession:
    """Only the launcher owns Git, export and activation. The game sends fixed verbs."""
    def __init__(self, directory):
        self.directory = directory
        self.running = CURRENT.resolve()
        marker = self.running / "revision.txt"
        self.revision = marker.read_text().strip() if marker.is_file() else ""
        self.state = ""

    def publish(self, state, revision="", version="", files=None):
        payload = {"state": state, "running": self.revision[:8], "revision": revision[:8],
                   "version": version, "timestamp": int(time.time())}
        if files is not None:
            payload["files"] = files
        stage = self.directory / "state.tmp"
        stage.write_text(json.dumps(payload), encoding="utf-8")
        os.replace(stage, self.directory / "state.json")
        self.state = state

    def refresh(self, install=False):
        if self.state != "checking":
            self.publish("checking")
        try:
            revision = synced_revision(check_only=True)
            files = changed_files(revision)
            if files == 0:
                self.publish("current", revision)
                return
            if not install:
                self.publish("available", revision, version_at(revision), files)
                return
            self.publish("downloading", revision, files=files)
            # Apply only the commit fetched in this check, still enforcing
            # a clean tree and fast-forward ancestry before touching the clone.
            revision = synced_revision(checked=revision)
            if is_current(revision):
                self.publish("current", revision)
                return
            version = version_at(revision)
            self.publish("building", revision, version, files)
            update(revision=revision)
            self.publish("ready", revision, version, files)
        except ERRORS as error:
            print(f"Обновление отложено. {error}", file=sys.stderr, flush=True)
            code = getattr(error, "returncode", None)
            if self.state == "building":
                self.publish("failed")
            elif code == 3 or isinstance(error, subprocess.TimeoutExpired):
                self.publish("offline")
            elif code == 2 or isinstance(error, RuntimeError):
                self.publish("blocked")
            else:
                self.publish("failed")

    def play(self):
        self.publish("checking")
        command = ["/usr/bin/open", "-n", "-W", self.running / GAME, "--args", "--",
                   "--apex-session=" + self.directory.name]
        request = self.directory / "request.txt"
        with subprocess.Popen(command) as game:
            self.refresh(install=True)
            while game.poll() is None:
                if request.is_file():
                    action = request.read_text(encoding="utf-8").strip()
                    # Replace the preceding result before acknowledging the request.
                    if action in ("check", "install") and self.state != "ready":
                        self.publish("checking")
                        request.unlink()
                        self.refresh(install=action == "install")
                    else:
                        request.unlink()
                time.sleep(.35)
            if game.returncode != 0:
                raise RuntimeError("macOS не удалось открыть игру.")
        # A separate marker survives the race between quit and the next
        # poll. A check or a normal exit never requests a restart.
        return (self.state == "ready" and (self.directory / "restart").is_file()
                and installed() and CURRENT.resolve() != self.running)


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
        plistlib.dump({"CFBundleName": "MOTERRAIN", "CFBundlePackageType": "APPL",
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
        while True:
            directory = STORE / ("apex-session-" + uuid.uuid4().hex)
            directory.mkdir(mode=0o700)
            try:
                restart = GameSession(directory).play()
            finally:
                shutil.rmtree(directory, ignore_errors=True)
            remove_old_builds()
            if not restart:
                break


if __name__ == "__main__":
    try:
        main()
    except ERRORS as exc:
        sys.exit(f"MOTERRAIN — {exc}")
