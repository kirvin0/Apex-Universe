"""Small, serial native simulation checks; no browser suite or renderer involved."""
from pathlib import Path
import os
import subprocess
import sys

project = Path(__file__).resolve().parents[3]
engine = os.environ.get("GODOT_EXE", r"D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe")
scripts = [
    "res://scripts/driving/tests/test_driving.gd",
    "res://scripts/driving/tests/test_source_parity.gd",
    "res://scripts/network/tests/test_network.gd",
]
for script in scripts:
    result = subprocess.run([engine, "--headless", "--path", str(project), "--script", script], capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=40)
    print(result.stdout, end="")
    print(result.stderr, end="", file=sys.stderr)
    if result.returncode or "SCRIPT ERROR" in result.stderr or "ERROR:" in result.stderr:
        raise SystemExit(result.returncode or 1)
result = subprocess.run([sys.executable, str(project / "scripts/network/tests/test_relay.py")], timeout=40)
raise SystemExit(result.returncode)
