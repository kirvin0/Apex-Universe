"""Bake the licensed 4K Radiance panoramas for the three circuits.

Usage: python tools/godot-assets/circuit_skies.py DIR_WITH_SOURCE_HDRS
Requires NumPy and opencv-python-headless. Source links in docs/apex-circuit-horizons.md.
"""
import argparse
import hashlib
from pathlib import Path

import cv2
import numpy as np

ASSETS = Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot/assets/tracks"
# Source, unchanged directional-light yaw/elevation, exposure and RGB grade.
PROFILES = {
    "apex-park": ("kloofendal_48d_partly_cloudy_puresky", -62, 32, 1.12, (.94, 1.13, 1.04), (.31, .49, .65)),
    "sierra-alta": ("kloofendal_38d_partly_cloudy_puresky", 62, 35, 1.30, (.96, 1.06, 1.08), (.35, .50, .64)),
    "port-aurora": ("table_mountain_2_puresky", -54, 22, 1.60, (1.12, 1.03, .94), (.47, .49, .51)),
}
WIDTH, HEIGHT = 3072, 1536


def bake(directory, track, output=ASSETS):
    name, yaw, elevation, exposure, grade, haze = PROFILES[track]
    path = directory / (name + ".hdr")
    source = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    if source is None or source.shape != (2048, 4096, 3) or source.dtype != np.float32:
        raise ValueError(f"{path}: expected the original 4096×2048 Radiance panorama")
    h, w, _ = source.shape
    sun_v, sun_u = np.unravel_index(source[:h // 2].mean(axis=2).argmax(), (h // 2, w))
    source_elevation = 90 - float(sun_v + .5) * 180 / h

    # Rotate yaw cyclically and remap elevation monotonically while preserving
    # both the horizontal plane and the zenith. Never tilt the horizon circle.
    u = (np.arange(WIDTH, dtype=np.float32) + .5) / WIDTH
    v = (np.arange(HEIGHT, dtype=np.float32) + .5) / HEIGHT
    target_sun_u = .5 + yaw / 360
    src_x = ((u + (sun_u + .5) / w - target_sun_u) % 1) * w - .5
    k = np.log(source_elevation / 90) / np.log(elevation / 90)
    high = np.clip(1 - 2 * v, 0, 1)
    if track == "apex-park":
        # Preserve the apparent height of low cumulus across the race view.
        # Move the photographed sun down without flattening the cloud bases.
        shift = (source_elevation - elevation) / (90 * np.sin(np.pi * elevation / 90) ** 2)
        projected = high + shift * np.sin(np.pi * high) ** 2
    else:
        projected = high ** k
    src_y = (.5 - .5 * projected) * h - .5

    panorama = cv2.remap(source, *np.meshgrid(src_x.astype(np.float32), src_y.astype(np.float32)), cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)
    panorama *= np.array(grade[::-1], dtype=np.float32) * exposure

    # The directional light already represents the sun. Roll off extreme
    # radiance instead of doubling its energy in the reflection cubemap.
    luminance = panorama @ np.array([.0722, .7152, .2126], dtype=np.float32)
    excess = np.maximum(0, luminance - 1.25)
    shoulder = np.minimum(luminance, 1.25) + 1.9 * excess / (1.9 + excess)
    panorama *= (shoulder / np.maximum(luminance, 1e-6))[..., None]

    # Add a smooth, horizon-matched airlight pedestal in scene-linear space.
    # This grades the entire photograph, not a second cloud/image overlay.
    airlight = (.40 * np.exp(-5.3 * high))[:, None, None]
    panorama = (1 - airlight) * panorama + airlight * np.array(haze[::-1], dtype=np.float32)

    # The photo has a retouched fake mirrored ground. Keep its atmospheric
    # horizon line, but below it use a gentle fog-colored continuation.
    fade = np.clip((v - .5) * 11, 0, 1)[:, None, None]
    fade = fade * fade * (3 - 2 * fade)
    flat_haze = panorama[HEIGHT // 2].mean(axis=0) * .78
    panorama = (1 - fade) * panorama + fade * flat_haze
    target = output / f"{track}-photographic-sky.hdr"
    if not cv2.imwrite(str(target), panorama):
        raise OSError(target)
    print(track, "source SHA256", hashlib.sha256(path.read_bytes()).hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("tracks", nargs="*", metavar="TRACK")
    args = parser.parse_args()
    for track_id in args.tracks or PROFILES:
        if track_id not in PROFILES:
            parser.error(f"unknown track: {track_id}")
        bake(args.source, track_id)
