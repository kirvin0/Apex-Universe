"""Reconcile openings with the civil bake after town / furniture / forestry.

A stamped gate consumes the *whole* old fence span, its two intermediate
posts and the matching physics entry. The adjacent terminal posts stay.
Conservative, idempotent cuts permit a clean rebuild from a fresh checkout
without exchanging the game's collision grid for a different one.
"""
import numpy as np
import struct
import zstandard as zstd
from forge import ASSETS, packet, write_new

def load(key):
    raw=(ASSETS/(key+'.bsv')).read_bytes()
    b=zstd.ZstdDecompressor().decompress(raw[4:])
    assert len(b)==struct.unpack_from('<I',raw)[0]
    return b

def write(key,raw):
    write_new(ASSETS/(key+'.bsv'),struct.pack('<I',len(raw))+packet(raw))

def inside(p,x,z,w,d):
    return (np.abs(p[:,0]-x)<w*.5)&(np.abs(p[:,1]-z)<d*.5)

def openings(cuts):
    fence=[row for row in cuts if row[0]=='fence']
    trunks=[row for row in cuts if row[0]=='trunk']
    for group,keys in ((fence,('framework','fittings','fences')),(trunks,('deadwood',))):
        if not group:continue
        for key in keys:
            raw=load(key)
            count=struct.unpack_from('<I',raw)[0]
            dst=bytearray()
            old=pos=4
            removed=0
            blocks=0
            for i in range(count):
                n=struct.unpack_from('<I',raw,pos)[0]
                pos+=4
                p=np.frombuffer(raw,'<f',3*n,pos).reshape(-1,4,3)
                pos+=n*40
                keep=None
                lo=p.min(axis=(0,1));hi=p.max(axis=(0,1))
                for kind,x,z,w,d in group:
                    if lo[0]>x+w or hi[0]<x-w or lo[2]>z+d or hi[2]<z-d:continue
                    if keep is None:keep=np.ones(n//4,dtype=bool)
                    centres=p.mean(axis=1)
                    # Uprights/rails lie on the surveyed seam. Exclude overhead lamps.
                    picked=inside(centres[:,[0,2]],x,z,w,d)
                    if kind=='fence':picked &= (centres[:,1]<29.35)&(centres[:,1]>23.6)
                    keep &= ~picked
                if keep is None or keep.all():dst.extend(raw[old:pos]);blocks+=1
                elif keep.any():
                    dst.extend(struct.pack('<I',int(keep.sum())*4))
                    start=old+4
                    for stride in (12,12,8,8):
                        dst.extend(np.frombuffer(raw,'u1',stride*n,start).reshape(-1,4*stride)[keep].tobytes())
                        start+=stride*n
                    removed+=len(keep)-int(keep.sum())
                    blocks+=1
                else:removed+=n//4
                old=pos
            assert pos==len(raw)
            if removed:
                if key=='deadwood':
                    # Each authored trunk is 45 sides, two 9-facet cuts and
                    # 3 bark strips. Never take just the top of a tree.
                    assert removed==66*len(group),(key,removed,len(group))
                else:assert 0<removed<300
                write(key,struct.pack('<I',blocks)+dst)
                print(key,'retired',removed,'quads')
    contact_file("barriers",[c for c in cuts if c[0]!="trunk"])
    if trunks:contact_file("natural",trunks)

def contact_file(key,cuts):
    raw=load(key)
    n,m=struct.unpack_from('<II',raw)
    shapes=np.frombuffer(raw,'<f',n*9,8).reshape(-1,9)
    spans=np.frombuffer(raw,'<i',65537,8+36*n)
    ids=np.frombuffer(raw,'<i',m,8+36*n+65537*4)
    assert spans[-1]==m and ids[-1]%9==0
    keep=np.ones(n,dtype=bool)
    for kind,x,z,w,d in cuts:
        k=inside(shapes,x,z,w,d)
        if kind=='trunk':
            k&=(shapes[:,8]==3)
            assert k.sum() in [0,5],('trunk split',x,z,int(k.sum()))
        elif kind=='fence':
            k&=(shapes[:,8]==3)&(abs(shapes[:,3]-.0825)<.0002)
            assert k.sum() in [0,3], ('gate does not line up with fence',shapes[k])
        elif kind=='northlight':
            k&=(shapes[:,8]==0)&(abs(shapes[:,2]-13.7)<.001)&(abs(shapes[:,3]-23.89)<.001)
            assert k.sum()<=1,('northlight near wheel shop',shapes[k])
        elif kind=='wall':
            k&=(shapes[:,8]==0)&(abs(shapes[:,2]-.59)<.001)&(abs(shapes[:,3]-27.12)<.001)
            assert k.sum()<=1
        elif kind in ('stump','stone'):
            k&=(shapes[:,8]==(1 if kind=='stump' else 0))
            assert k.sum()<=1, ('ambiguous placement',kind,x,z,shapes[k])
        else: raise ValueError(kind)
        keep &= ~k
    if not keep.all():
        active=keep[ids//9]
        offsets=np.r_[0,np.cumsum(active)][spans]
        indices=(np.cumsum(keep)[ids[active]//9]-1)*9
        assert indices.max()<keep.sum()*9 and indices.min()>=0 and offsets[-1]==len(indices)
        out=struct.pack('<II',int(keep.sum()),len(indices))+shapes[keep].tobytes()
        write(key,out+offsets.astype('<i').tobytes()+indices.astype('<i').tobytes())
        print(key,'retired',n-keep.sum())

def check_footings(plan):
    """Match Forest._retire on both grass clearings and construction pads.

    Test the source transforms, not the already filtered wall database.
    A later forestry bake can otherwise put a new tree inside a workshop.
    Keep the placement decision manual. Never clear a radius around a door.
    """
    raw=load('bank')
    n=struct.unpack_from('<I',raw)[0]
    groups=np.frombuffer(raw,'<i4',5*n,4).reshape(-1,5)
    species=np.repeat(groups[:,0],groups[:,4])
    poses=np.frombuffer(raw,'<f4',offset=4+20*n).reshape(-1,16)
    if len(poses)!=len(species):
        raise ValueError('Tree packet layout has changed')
    alive=poses[species<8][:,[3,11]]
    rocks=poses[(species>=24)&(species<=27)][:,[3,11]]
    def keys(p):
        # Godot Vector2.round rounds halfway values away from zero.
        cm=(np.sign(p)*np.floor(abs(p*100.)+.5)).astype(np.int64)
        return cm[:,0]*1000000+cm[:,1]
    for name,points in [('stump',alive),('stone',rocks)]:
        cuts=np.asarray([r[1:3] for r in plan['cut'] if r[0]==name],np.float32).reshape(-1,2)
        wanted=keys(cuts)
        found=np.isin(keys(points),wanted)
        if found.sum()!=len(cuts) or len(np.unique(keys(points[found])))!=len(cuts):
            raise ValueError('Recheck '+name+' coordinates against the forestry bake')
        if name=='stump':
            alive=alive[~found]
    conflicts=[]
    for x,z,w,d,yaw,*_ in plan['clear']:
        r=np.hypot(w,d)*.5
        u=alive[(abs(alive[:,0]-x)<=r)&(abs(alive[:,1]-z)<=r)]
        if len(u)==0:
            continue
        a,b=np.cos(yaw),np.sin(yaw)
        local=np.abs((u-[x,z])@np.array([[a,-b],[b,a]]))
        conflicts.extend(u[np.all(local<[w*.5,d*.5],axis=1)])
    if conflicts:
        raise ValueError('Tree through an apron: '+str(conflicts[:8]))
    print('Tree survey:',len(alive),'retained,',len(plan['clear']),'clearings checked')
