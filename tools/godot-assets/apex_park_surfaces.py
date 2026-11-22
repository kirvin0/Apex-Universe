"""Generate the tileable APEX Park surface maps. Requires NumPy."""
from pathlib import Path
import struct
import zlib

import numpy as np


OUT = Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot/assets/tracks"
RNG = np.random.default_rng(56308)


def png(name, pixels):
    pixels = np.rint(np.clip(pixels, 0, 255)).astype(np.uint8)
    if pixels.ndim == 2:
        pixels = np.repeat(pixels[:, :, None], 3, axis=2)
    h, w, _ = pixels.shape

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    rows = b"".join(b"\0" + row.tobytes() for row in pixels)
    (OUT / f"apex-park-{name}.png").write_bytes(
        b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(rows, 7)) + chunk(b"IEND", b"")
    )


def noise(size, frequency):
    grid = RNG.random((frequency, frequency)) - .5
    s = np.arange(size) * frequency / size
    a = s.astype(int)
    b = (a + 1) % frequency
    t = s - a
    t = t*t*(3-2*t)
    rows = grid[:, a]*(1-t) + grid[:, b]*t
    return rows[a, :]*(1-t[:, None]) + rows[b, :]*t[:, None]


def asphalt():
    size = 512
    broad = noise(size, 4)*9 + noise(size, 12)*8
    aggregate = noise(size, 69)*16 + noise(size, 155)*23 + noise(size, 256)*16
    pores = np.maximum(0, -noise(size, 219)-.27)*50
    base = 73 + broad + aggregate - pores
    png("paving", base[:, :, None] + np.array([2, 1, 0]))
    png("paving-rough", 226 + broad*.72 + aggregate*.76)
    height = aggregate*.011 - pores*.009
    dx = (np.roll(height, 1, axis=1) - np.roll(height, -1, axis=1))*0.5
    dy = (np.roll(height, 1, axis=0) - np.roll(height, -1, axis=0))*0.5
    normal = np.stack([dx, dy, np.ones_like(dx)], axis=2)
    normal /= np.linalg.norm(normal, axis=2)[:, :, None]
    png("paving-normal", normal*127.5+127.5)


def kerb():
    size = 256
    y, x = np.mgrid[:size, :size] / size
    red = np.array([183, 36, 30])
    white = np.array([229, 225, 212])
    stripes = np.where((y < .5)[:, :, None], red, white)
    wear = noise(size, 14)*13 + noise(size, 88)*17
    grooves = np.maximum(0, np.cos(y*2*np.pi*16)-.47)*22
    shoulder = ((x>.90) | (x<.045))*10
    joint = ((y<.007) | (y>.993) | (abs(y-.5)<.009))*19
    png("painted-kerb", stripes + (wear-grooves-shoulder-joint)[:, :, None])


def wall():
    size = 512
    y, x = np.mgrid[:size, :size] / size
    panels = np.zeros((size, size, 3)) + [51, 57, 61]
    panels[(y>.11)&(y<.19)] = [62, 69, 74]
    panels[(y>.25)&(y<.36)] = [30, 34, 38]
    panels[(y>.39)&(y<.70)] = [224, 139, 45]
    panels[(y>.47)&(y<.65)] = [242, 158, 52]
    panels[(y>.76)&(y<.79)] = [110, 117, 119]
    stripe_area = (x % .25) + .011*y
    panels[(y>.39)&(y<.70)&(stripe_area>.20)&(stripe_area<.245)] = [40, 45, 50]
    shade = noise(size, 27)*4 + noise(size, 184)*5 - ((x % .125) < .0019)*11
    png("barrier-rail", panels+shade[:, :, None])


def turf():
    size = 512
    y, x = np.mgrid[:size, :size] / size
    turf = 224 + noise(size, 8)*25 + noise(size, 48)*13 + noise(size, 169)*20
    # Very little directional streaking in the texture. The world-scale variation
    # already comes from the terrain's vertex colours.
    blades = np.sin((x*97+y*61)*2*np.pi) * np.maximum(0, noise(size, 107)) * 13
    png("turf-detail", turf+blades)


def clouds():
    """Project softly shaded cumulus clusters onto a static sky map.

    Density and brightness are separate channels. The runtime sky shader
    uses one mip-filtered read instead of raymarching clouds every frame.
    """
    width, height = 2048, 1024
    azimuth = (np.arange(width, dtype=np.float32)+.5)/width * 2*np.pi
    elevation = np.pi/2-(np.arange(height//2, dtype=np.float32)+.5)/height*np.pi
    camera_y = np.sin(elevation[:, None])
    horiz = np.cos(elevation[:, None])
    edge_noise = .58*noise(512, 28)+.28*noise(512, 76)+.14*noise(512, 158)
    edge_noise = edge_noise[:, np.arange(width)%512]
    masks = np.zeros((height, width), dtype=np.float32)
    weights = np.zeros_like(masks)
    rng = np.random.default_rng(3872)
    sun_angle = .88
    clouds_to_draw = []
    # Low, compressed banks at the horizon, broken cumulus at mid altitude,
    # and a few broad thin clouds high in the sky.
    for count, distance_range, altitude_range, spans, profile in (
        (17, (1950, 4500), (210, 410), (110, 270), .53),
        (13, (900, 2130), (190, 410), (75, 185), .96),
        (5, (540, 1200), (315, 560), (67, 145), .66),
    ):
        spin = rng.uniform(0, 6.28)
        for index in range(count):
            angle = spin+index/count*2*np.pi+rng.uniform(-.135, .135)
            clouds_to_draw.append((rng.uniform(*distance_range), angle, rng.uniform(*altitude_range),
                                   rng.uniform(*spans), profile*rng.uniform(.72,1.28)))
    for dist, angle, altitude, spread, profile in sorted(clouds_to_draw, reverse=True):
        relative = azimuth-angle
        direction_x = horiz*np.sin(relative)
        direction_z = horiz*np.cos(relative)
        sun_x = np.sin(sun_angle-angle)
        sun_z = -np.cos(sun_angle-angle)
        puffs = []
        for i in range(rng.integers(10, 17)):
            along = rng.uniform(-1.26, 1.26)
            size = rng.uniform(.15, .43) * spread
            y = altitude + (1-abs(along))*spread*.39*profile + rng.uniform(-.21,.28)*spread*profile
            puffs.append((dist+rng.uniform(-.64,.64)*spread, along*spread, y, size))
        puffs += [(dist+4, 0, altitude-spread*.16*profile, spread*.65),
                  (dist-8, -spread*.22, altitude+spread*.28*profile, spread*.45)]
        for z, x, y, size in sorted(puffs, reverse=True):
            # Solve the ray/ellipsoid intersection in normalized puff space.
            rx, ry, rz = size*(1.56-.25*profile), size*.89*profile, size*1.33
            dx, dy, dz = direction_x/rx, camera_y/ry, direction_z/rz
            a = dx*dx+dy*dy+dz*dz
            b = dx*x/rx+dy*y/ry+dz*z/rz
            c = (x/rx)**2+(y/ry)**2+(z/rz)**2
            inside = 1.0-c+b*b/a + edge_noise*1.48
            covered = np.clip((inside+.045)*2.35, 0, 1) * (b > 0)
            opacity = covered*covered*(3-2*covered)*.98
            t = (b - np.sqrt(np.maximum(0, a*inside)))/a
            nx, ny, nz = dx*t-x/rx, dy*t-y/ry, dz*t-z/rz
            light = np.clip(.53 + nx*sun_x*.22 + ny*.35 + nz*sun_z*.12, 0, 1)
            light = np.clip(light + edge_noise*.18, 0, 1)
            weights[:height//2] = weights[:height//2]*(1-opacity)+light*opacity
            masks[:height//2] = masks[:height//2]*(1-opacity)+opacity
    average = weights/np.maximum(masks, .001)
    png("cloud-noise", np.stack([masks, average, np.zeros_like(masks)], axis=2)*255)


if __name__ == "__main__":
    asphalt()
    kerb()
    wall()
    turf()
    clouds()
