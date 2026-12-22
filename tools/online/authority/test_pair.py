"""Loopback integration with actual native clients and a separate race process."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import socket
from package import build, GAME

godot = os.environ["GODOT_EXE"]
script = "res://scripts/network/tests/test_authority.gd"


def main():
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "authority"
        build(path)
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        args = [godot, "--headless", "--path", str(path)]
        subprocess.run(args + ["--import"], check=True, stdout=subprocess.DEVNULL, timeout=60)
        with (path / "server.log").open("w+") as log:
            child = subprocess.Popen(args + ["--script", "res://server.gd"],
                                     env=dict(os.environ, RACE_PORT=str(port)),
                                     stdout=log, stderr=subprocess.STDOUT)
            try:
                time.sleep(.8)
                run = subprocess.run([godot, "--headless", "--path", str(GAME), "--script", script,
                                "--", f"ws://127.0.0.1:{port}/online/race"], stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, encoding="utf-8", timeout=45)
                print(run.stdout[:3000])
                if run.returncode or "ERROR" in run.stdout or "Authority failures 0" not in run.stdout:
                    sys.exit(1)
            finally:
                child.terminate()
                child.wait(timeout=5)
                log.seek(0)
                output = log.read()
                print(output[:2000])
                if "ERROR" in output or "authority ready" not in output:
                    sys.exit(1)


if __name__ == "__main__":
    main()
