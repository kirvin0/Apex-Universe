"""One filtered bounce + sky visibility, sampled at car height, 4 m spacing.

Only use already exported survey cells. No second placement pass for trees,
obstacles or terrain. Keep tunnel interiors out of this upper envelope: the
runtime spline resolves heights at multi-level crossings.
"""
from pathlib import Path
import math
import hashlib
import cv2
import numpy as np
import zstandard as zstd

ROOT = Path(__file__).resolve().parents[3] / "games/apex-grand-prix-godot/assets/blackstone"
def field(key, n, c=4):
    data = (ROOT / (key+".bsv")).read_bytes()
    print(key, hashlib.sha256(data).hexdigest()[:16])
    buf = zstd.ZstdDecompressor().decompress(data, n*n*4)
    if c == 1:
        return np.frombuffer(buf,"<f4").reshape(n,n)
    return np.frombuffer(buf,"u1").reshape(n,n,4)

def blur(x, r):
    return cv2.GaussianBlur(x,(0,0),r,borderType=cv2.BORDER_REPLICATE)

def build():
    # Keep the atlas origin at sample 0 (not at 1.5 m). The shaders use
    # (world.xz + 2048) / 4096 + half a texel.
    h = field('altitude',4096,1)
    survey = field('survey',4096)
    paint = field('ground',4096)
    occluder = survey[...,3].astype('f')**2 * (82./255**2)
    top = cv2.dilate(h+occluder, np.ones((3,3),'u1'))[::4,::4].copy()
    floor = h[::4,::4]
    # Cosine-weighted, split the hemisphere into 16 horizon wedges.
    # Ground reflectance and the bounce from the first blocking volume
    # are weighted by solar access, projected solid angle and distance.
    tint = blur(paint[::2,::2,:3].astype('f')/255.,1.4)[::2,::2]
    lit = 1. - survey[::4,::4,1].astype('f')/255.
    direct = blur(lit,1.)
    green = np.clip((tint[:,:,1]-tint[:,:,2])*8.5,0.,1.)*np.clip((tint[:,:,1]-tint[:,:,0]+.024)*19,0.,1.)
    vertical = np.clip((top-floor-1.0)*.31,0.,1.)[...,None]
    grey = np.float32([.33,.326,.31])
    pine = np.float32([.093,.138,.049])
    albedo = tint**2.2*(1-vertical)+(grey+(pine-grey)*green[...,None])*vertical
    reflected = albedo*(.42+.58*direct)[...,None]
    y,x = np.mgrid[:1024,:1024]
    sky = np.zeros_like(top)
    wall = np.zeros_like(albedo)
    for sector in range(16):
        slope = np.zeros_like(top)
        a = sector*math.pi/8
        for metres in [4,8,13,22,36,64,112]:
            i=(y+round(math.cos(a)*metres/4)).clip(0,1023)
            j=(x+round(math.sin(a)*metres/4)).clip(0,1023)
            rise = np.maximum(0,(top[i,j]-floor-1.2)/metres)
            solid = rise**2/(1.+rise**2)
            step = np.maximum(0.,solid-slope)
            wall += reflected[i,j]*(step*(30./(metres+30.)))[...,None]
            slope = np.maximum(solid,slope)
        sky += (1.-slope)/16.
    daylight = blur(tint**2.2*(.28+direct*.72)[...,None],2.)
    bounce = blur(wall*(.75/16.) + daylight*.18,.95)
    # Terrain-only horizon, beyond the driver's dynamic shadow frustum.
    # No tree/building double silhouettes (survey.g carries those).
    horizon = floor.copy()
    for distance in np.geomspace(60,3000,70):
        i = (y+round(.682*distance/4)).clip(0,1023)
        j = (x+round(.731*distance/4)).clip(0,1023)
        horizon = np.maximum(horizon, floor[i,j]-distance*math.tan(math.radians(19.16)))
    blocked = np.clip((horizon-floor-1.)/6.,0.,1.)
    out = np.dstack((np.sqrt(np.clip(1.7*bounce[:,:,:2],0.,1.)),blur(blocked,.62),blur(sky,.69)))
    raw = np.rint(255*out).clip(0,255).astype('u1')
    for x,z in [(-492,548),(116,615),(284,-958),(563,-430),(-585,-1540),(630,860)]:
        print(x,z, raw[512+z//4,512+x//4])
    (ROOT/"irradiance.bsv").write_bytes(zstd.ZstdCompressor(level=10).compress(raw.tobytes()))

if __name__=="__main__":
    cv2.setNumThreads(2)
    build()
