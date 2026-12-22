"""Measure each complete programme before setting a single transparent playback gain."""

import os
import re
import subprocess
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

from charts import SONGS

ff = os.getenv("FF", "ffmpeg")


def integrated(path):
    result = subprocess.run(
        [
            ff,
            "-hide_banner",
            "-nostats",
            "-i",
            str(path),
            "-af",
            "ebur128=framelog=verbose",
            "-f",
            "null",
            "-",
        ],
        capture_output=True,
        check=True,
    )
    return float(re.findall(r"I:\s+(-?[.0-9]+) LUFS", result.stderr.decode())[-1])


def render(i, work, bank, out):
    song = SONGS[i - 1]
    station = ["Blue Mile", "Tape Deck", "Redline"][(i - 1) // 5]
    src = work / "waves" / f"{i:02}.wav"

    y, sr = sf.read(src, dtype="float32")
    y *= 10 ** ((-16.8 - integrated(src)) / 20)
    loud = abs(y) > 0.72
    y[loud] = np.sign(y[loud]) * (0.72 + 0.158 * np.tanh((abs(y[loud]) - 0.72) / 0.158))
    master = work / "master.wav"
    sf.write(master, y, sr, subtype="PCM_24")
    dest = bank / f"{i:02}.ogg"
    tag = [
        "-metadata",
        "artist=MOTERRAIN",
        "-metadata",
        "title=" + song.title,
        "-metadata",
        "album=" + station,
        "-metadata",
        "track=" + str((i - 1) % 5 + 1),
    ]

    def encode(path, codec):
        subprocess.run(
            [ff, "-nostdin", "-v", "error", "-y", "-i", str(master), *codec, *tag, str(path)],
            check=True,
        )

    encode(dest, ["-c:a", "libvorbis", "-q:a", "4.75"])
    encode(out / f"{i:02} {song.title}.mp3", ["-c:a", "libmp3lame", "-b:a", "224k"])
    print(i, song.title, len(y) / sr, integrated(dest), float(loud.mean()), flush=True)
    master.unlink()


if __name__ == "__main__":
    work, bank, out = map(Path, sys.argv[1:4])
    for path in [bank, out]:
        path.mkdir(parents=True, exist_ok=True)
    for i in list(map(int, sys.argv[4:])) or range(1, 16):
        render(i, work, bank, out)
