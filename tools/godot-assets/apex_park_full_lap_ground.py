"""Bake safe Park-only grounds and service-lane paint, independent of track geometry.

blender -b --python tools/godot-assets/apex_park_full_lap_ground.py
RGB: stone, sealed service aprons, verge disturbance. Coordinates are terrain-only.
"""
import json
from pathlib import Path
import math
import struct
import zlib
import numpy as np

ROOT=Path(__file__).resolve().parents[2]/"games/apex-grand-prix-godot/assets/tracks"
track=json.loads((ROOT/"apex-park.json").read_text())
N=1024
X0,Z0=-800.,-620.
DX,DZ=1600./N,1080./N
canvas=np.zeros((N,N,3),dtype=np.float32)
# Track station interval, lateral distance, nominal half width, stone or sealed.
# Width tapers gradually; the centre meanders with a period longer than a car.
routes=[
    (276,350,26.,2.8,1),
    (635,711,-27.,2.65,0),
    (1088,1155,25.9,2.7,0),
    (1469,1560,-25.,2.65,1),
    (1638,1697,25.,2.38,1),
    (1979,2044,-30.,2.55,0),
    (2417,2511,25.,2.8,1),
]
pads=[(315,23.8,8.5,5.25,1),(665,-25.,7.65,5.4,0),(1110,24.5,9.2,5.5,0),
      (1515,-23.8,8.15,5.4,1),(2010,-29.5,7.65,5.4,0),(2453,23.,8.1,5.3,1)]

def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)

def at(s,off):
    i=round(s)%track["n"]
    return np.array([track["px"][i]+track["rx"][i]*off,track["pz"][i]+track["rz"][i]*off])

def patch(lo,hi):
    xx0=max(0,int((lo[0]-X0)/DX)); xx1=min(N,math.ceil((hi[0]-X0)/DX))
    zz0=max(0,int((lo[1]-Z0)/DZ)); zz1=min(N,math.ceil((hi[1]-Z0)/DZ))
    xx=X0+DX*(np.arange(xx0,xx1)+.5)
    zz=Z0+DZ*(np.arange(zz0,zz1)+.5)
    return np.meshgrid(xx,zz),canvas[zz0:zz1,xx0:xx1,:]

for start,end,lateral,width,channel in routes:
    pts=[]
    for s in range(start,end+2,2):
        t=(s-start)/(end-start)
        off=lateral+2.25*math.sin(math.pi*t)*math.sin(t*5.1+start*.037)
        w=width*(.32+.68*min(1.0,5.*t,5.*(1-t)))
        pts.append((at(s,off),max(.4,w)))
    for (a,wa),(b,wb) in zip(pts,pts[1:]):
        edge=max(wa,wb)+3.6
        (x,z),region=patch(np.minimum(a,b)-edge,np.maximum(a,b)+edge)
        dx,dz=b-a
        u=np.clip(((x-a[0])*dx+(z-a[1])*dz)/max(.001,dx*dx+dz*dz),0.,1.)
        dist=np.hypot(x-(a[0]+u*dx),z-(a[1]+u*dz))
        radius=wa+u*(wb-wa)
        target=1.-smooth(np.minimum(radius*.53,radius-.4),radius+.62,dist)
        scar=(1.-smooth(radius*.72,radius+2.0,dist))*.76
        np.maximum(region[:,:,channel],target,out=region[:,:,channel])
        np.maximum(region[:,:,2],scar,out=region[:,:,2])

for s,off,along,across,channel in pads:
    c=at(s,off)
    (x,z),region=patch(c-along-3.,c+along+3.)
    i=s%track["n"]
    p=((x-c[0])*track["tx"][i]+(z-c[1])*track["tz"][i])/along
    q=((x-c[0])*track["rx"][i]+(z-c[1])*track["rz"][i])/across
    dist=np.sqrt(p*p+q*q)
    target=(1.-smooth(.78,1.12,dist))*.94
    np.maximum(region[:,:,channel],target,out=region[:,:,channel])
    np.maximum(region[:,:,2],.80*(1.-smooth(.83,1.30,dist)),out=region[:,:,2])

def chunk(kind,payload):
    return struct.pack(">I",len(payload))+kind+payload+struct.pack(">I",zlib.crc32(kind+payload)&0xffffffff)

# Neighbouring road sections may be much nearer than the path's own station.
# Erase on every road sample, not just against its nominal lateral offset.
iz, ix=np.nonzero(canvas[:,:,2])
px=np.array(track["px"],dtype=np.float32)
pz=np.array(track["pz"],dtype=np.float32)
for cut in range(0,len(ix),512):
    xs=ix[cut:cut+512]
    zs=iz[cut:cut+512]
    qx=(X0+DX*(xs+.5)).astype(np.float32)
    qz=(Z0+DZ*(zs+.5)).astype(np.float32)
    safe=np.min((qx[:,None]-px)**2+(qz[:,None]-pz)**2,axis=1)>(track["apron"]+3.0)**2
    canvas[zs[~safe],xs[~safe],:]=0.
pixels=np.uint8(np.clip(canvas*255+.5,0,255))
payload=b"".join(b"\0"+pixels[i].tobytes() for i in range(N))
png=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",N,N,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(payload,9))+chunk(b"IEND",b"")
(ROOT/"apex-park-full-lap-ground.png").write_bytes(png)
print("Whole-lap trackside palette: seven paths, six building grounds; %d mask pixels"%(np.count_nonzero(pixels[:,:,2])))
