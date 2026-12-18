"""Bake only the aeolian increment. Leave the surveyed elevations intact."""
from pathlib import Path
import json
import numpy as np
from scipy.ndimage import distance_transform_edt
import zstandard as zstd

ROOT = Path(__file__).resolve().parents[3] / "games/apex-grand-prix-godot/assets/blackstone"
N = 4096


def grid(key, dtype, channels):
    raw = zstd.ZstdDecompressor().decompress(
        (ROOT / f"{key}.bsv").read_bytes(), max_output_size=4*N*N)
    return np.frombuffer(raw, dtype).reshape(N, N, channels)


def bake():
    soil = grid("soil", np.uint8, 4)
    h = grid("altitude", "<f4", 1)[:, :, 0]
    bed = np.where(soil[:, :, 1] > 127, soil[:, :, 0] >> 4, soil[:, :, 0] & 15)
    dry = (bed == 9) & (soil[:, :, 2] == 0)
    # Keep the compacted pads under parked vehicles and machinery.
    lots = json.loads((ROOT.parents[1] / "data/blackstone_sites.json").read_text(encoding="utf-8"))
    for label in ("Hauler", "Digger", "Tractor", "Forklift", "Tanker", "Trainer", "Marshal"):
        for wx, _, wz, *_ in lots.get(label, []):
            i, j = round(wx)+N//2, round(wz)+N//2
            dry[j-9:j+10, i-9:i+10] = False
    y, x = np.where(dry)
    shelter = np.clip((distance_transform_edt(dry)[y, x]-1.)/8., 0, 1)
    wear = grid("ribbon", np.uint8, 2).reshape(2, N, N)[1, y, x] / 255.
    exposure = (1.-.94*wear)*shelter*np.clip((soil[y,x,3]/160.)**2, .5, 1.16)
    aspect = np.arctan2(h[y+1, x]-h[y-1, x], h[y, x+1]-h[y, x-1])
    phase = x*.64+y*.36+1.6*np.sin(y*.092)+.94*np.sin(x*.17-y*.031)
    lee = .58+.33*np.cos(aspect-.57)+.1*np.sin(x*.07+y*.04)
    rise = exposure*lee*(.054*np.sin(phase)+.014*np.cos(phase*2.08)+.026*np.sin(x*.17-y*.15))
    millimetres = np.rint(1000.*rise).astype(np.int32)
    live = millimetres != 0
    data = (((y[live]*N+x[live]) << 8)+(millimetres[live]+128)).astype("<u4")
    (ROOT / "drift.bsv").write_bytes(data.nbytes.to_bytes(4, "little") + zstd.ZstdCompressor(level=12).compress(data.tobytes()))
    print("Drift samples",len(data),"interval mm",millimetres.min(),millimetres.max())


if __name__ == "__main__":
    bake()
