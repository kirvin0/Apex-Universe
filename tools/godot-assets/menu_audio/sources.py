"""Prepare the CC0 source materials for the offline renderer in a scratch directory."""

import hashlib
import json
import subprocess
import sys
import urllib.request
from pathlib import Path


def main(folder):
    for item in json.loads(Path(__file__).with_name("sources.json").read_text()):
        path = folder / item["file"]
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.exists():
            with urllib.request.urlopen(item["url"], timeout=45) as response:
                data = response.read()
        else:
            data = path.read_bytes()
        if hashlib.sha256(data).hexdigest() != item["sha256"]:
            raise ValueError(f"Recording does not match the reference: {path.name}")
        if not path.exists():
            path.write_bytes(data)
        if path.suffix == ".mp3":
            subprocess.run(
                [
                    "ffmpeg",
                    "-v",
                    "error",
                    "-y",
                    "-i",
                    path,
                    "-ar",
                    "44100",
                    "-ac",
                    "2",
                    "-c:a",
                    "pcm_f32le",
                    path.with_suffix(".wav"),
                ],
                check=True,
            )


if __name__ == "__main__":
    main(Path(sys.argv[1]))
