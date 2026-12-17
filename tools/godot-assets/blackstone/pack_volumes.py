"""Pack the six 92 degree Godot captures of each probe into an independent
lat-long layer. Do not mix adjacent probes in mip levels. Source images are
sRGB-encoded linear exposures, before the game's filmic shoulder.
"""
from pathlib import Path
import cv2
import numpy as np
import zstandard as zstd
import json
import sys

def pack(folder, dest):
    bounds=json.loads((folder/"bounds.json").read_text())
    y,x=np.mgrid[:256,:512].astype('f')
    a=((x+.5)/512.-.5)*2*np.pi
    b=(.5-(y+.5)/256.)*np.pi
    ray=np.stack([np.cos(b)*np.cos(a),np.sin(b),np.cos(b)*np.sin(a)],axis=-1)
    scale=np.tan(np.deg2rad(46.))
    data=[]
    for box in bounds:
        result=np.zeros((256,512,3),'f')
        weight=np.zeros((256,512),'f')
        for filename,right,up,forward in box[-1]:
            depth=ray @ np.array(forward,'f')
            mul=1./(np.maximum(.001,depth)*scale)
            u=mul*(ray @ np.array(right,'f'))
            v=-mul*(ray @ np.array(up,'f'))
            w=np.clip((.996-np.maximum(abs(u),abs(v)))*22,0.,1.)*(depth>0.)
            img=cv2.imread(str(folder/filename))
            assert img.shape==(288,288,3)
            result += w[...,None]*cv2.remap(img,(144.*u+143.5).astype('f'),(144.*v+143.5).astype('f'),cv2.INTER_LINEAR)
            weight += w
        assert weight.min()>.15
        rgb=np.rint(result/weight[...,None]).clip(0,255).astype('u1')[:,:,::-1]
        print(box[0],np.round(rgb.mean((0,1)),2))
        data.append(rgb)
    assert len(data)==16
    dest.write_bytes(zstd.ZstdCompressor(level=10).compress(np.array(data).tobytes()))

if __name__=="__main__":
    pack(Path(sys.argv[1]), Path(__file__).resolve().parents[3]/"games/apex-grand-prix-godot/assets/blackstone/light_volumes.bsv")
