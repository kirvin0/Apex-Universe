"""Shared survey geometry, packed surface blocks and contact footprints.

Units here match the runtime (+Y up, +Z south). Facing is a mathematical
angle in the XZ plan. Bounds, shadows and triangles originate with the asset
builder so that graphical quality can never change a collision or a spawn.
"""
from pathlib import Path
from collections import defaultdict
from functools import lru_cache
import struct
import math
import zstandard as zstd
import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
from roadbook import xz, uv, unit, left, roads, HALF, N, sites, DEST, SCALE, places


@lru_cache(maxsize=24)
def field(name,fmt,channels=1):
    raw=zstd.ZstdDecompressor().decompress((DEST/(name+'.bsv')).read_bytes())
    return np.frombuffer(raw,fmt).reshape((N,N) if channels==1 else (N,N,channels))


def altitude(p):
    p=np.asarray(p)
    coords=(p.reshape(-1,2).T[::-1]+HALF)
    return ndi.map_coordinates(field('altitude','<f'),coords,order=1,mode='nearest').reshape(p.shape[:-1])


def bed(p):
    p=np.asarray(p)
    x,z=np.rint(p+HALF).astype(int).clip(0,N-1).reshape(-1,2).T
    return field("soil","u1",4)[z,x].reshape((*p.shape[:-1],4))


def xyz(p,y):
    p=np.asarray(p)
    return np.stack(np.broadcast_arrays(p[...,0],y,p[...,1]),-1)


def xz2(x,z):
    return np.stack(np.broadcast_arrays(x,z),axis=-1)


def lay(p,h=0.):
    return xyz(p,altitude(p)+h)


def perp(rad):
    return xz2(np.cos(rad),np.sin(rad))


def frame(yaw):
    return np.array([perp(yaw),perp(yaw+math.pi*.5)])


def mapped(p,yaw,x,z):
    return p+np.matmul(xz2(x,z),frame(yaw))


class RoadZone:
    """Quick, bank-aware lateral test at intersections, spans and corners."""
    def __init__(self):
        edges=[]
        points=[]
        y=[]
        groups=[]
        self.ids={}
        for i,r in enumerate(roads.values()):
            self.ids[r.key]=i
            edges.extend([r.width*.5]*len(r.p))
            points.extend(r.p)
            y.extend(r.y)
            groups.extend([i]*len(r.p))
        self.radius=np.array(edges)
        self.group=np.array(groups)
        self.level=np.array(y)
        self.tree=cKDTree(points)

    def margin(self,p,ignore=None,level=None,search=45.):
        p=np.asarray(p)
        pts=p.reshape(-1,2)
        n=len(pts)
        sets=self.tree.query_ball_point(pts,search)
        counts=np.fromiter(map(len,sets),int,n)
        result=np.full(n,search)
        if counts.sum()>0:
            samples=np.concatenate(sets).astype(int)
            rows=np.repeat(np.arange(n),counts)
            use=np.ones(len(samples),bool)
            if ignore:use&=(self.group[samples]!=self.ids[ignore])
            if level is not None:
                levels=np.broadcast_to(level,p.shape[:-1]).ravel()
                use&=np.abs(self.level[samples]-levels[rows])<4.2
            samples=samples[use]
            rows=rows[use]
            dist=np.linalg.norm(self.tree.data[samples]-pts[rows],axis=-1)
            np.minimum.at(result,rows,dist-self.radius[samples])
        return result.reshape(p.shape[:-1])

    def nearest(self,p):
        p=np.asarray(p)
        d,i=self.tree.query(p)
        return d-self.radius[i]


def path_at(r,s,d=0.,h=0.,bridge=True):
    """Road frame sampled at exact chainage; +d along the roadbook side."""
    s,d=np.broadcast_arrays(s,d)
    f=unit(xz2(np.interp(s,r.s,r.fwd[:,0]),np.interp(s,r.s,r.fwd[:,1])))
    q=r.at(s)+left(f)*d[...,None]
    y=altitude(q)
    if bridge and r.arch.any():
        deck=r.s[r.arch]
        ride=np.interp(s,r.s,r.y)+np.interp(s,r.s,r.cam)*d
        y=np.where((s>=deck[0])&(s<=deck[-1]),ride,y)
    return xyz(q,y+h),f


BOX,TREE,ROCK,RAIL,MASONRY,PIER=range(6)


class Bounds:
    def __init__(self):
        self.features=[]

    def add(self,p,a,b,base,height,yaw=0.,kind=BOX):
        p=np.asarray(p)
        data=np.stack(np.broadcast_arrays(p[...,0],p[...,1],a,b,base,np.asarray(base)+height,
                          np.cos(yaw),np.sin(yaw),kind),axis=-1).reshape(-1,9)
        self.features.append(data)

    def span(self,a,b,width,bottom,top,kind=RAIL,extra=.08):
        delta=b-a
        self.add((a+b)*.5,np.linalg.norm(delta,axis=-1)*.5+extra,width*.5,bottom,top-bottom,
                 np.arctan2(delta[...,1],delta[...,0]),kind)

    def cylinder(self,p,r,base,height,kind=TREE):
        self.add(p,r,r,base,height,0.,kind)

    def data(self):
        return np.concatenate(self.features).astype('<f4')

    def save(self,name):
        np.save(name,self.data(),allow_pickle=False)


def contact_pack(sources,path=DEST/'barriers.bsv'):
    shapes=np.concatenate([np.load(x,allow_pickle=False) for x in sources])
    assert np.isfinite(shapes).all() and (shapes[:,2:4]>0).all() and (shapes[:,5]>shapes[:,4]).all()
    # Broad phase covers a full swept car plus a camera sphere. Physical
    # indices are baked, including props with no rendered instance at low LOD.
    x,z,a,b,low,top,c,s,k=shapes.T
    dx=abs(a*c)+abs(b*s)+4.2
    dz=abs(a*s)+abs(b*c)+4.2
    grid=256
    bins=[[] for _ in range(grid*grid)]
    ix=np.floor((np.stack((x-dx,x+dx,z-dz,z+dz),1)+HALF)/16).clip(0,grid-1).astype(int)
    for i,(l,r,t,d) in enumerate(ix.tolist()):
        for zz in range(t,d+1):
            for xx in range(l,r+1):
                bins[zz*grid+xx].append(i)
    ranges=np.r_[0,np.cumsum(list(map(len,bins)))].astype('<i4')
    ids=np.fromiter((i*9 for page in bins for i in page),dtype='<i4')
    write_blob(path,struct.pack('<2I',len(shapes),len(ids))+shapes.astype('<f4').tobytes()+ranges.tobytes()+ids.tobytes())
    print(path.name,len(shapes),'bounds, max contacts',np.diff(ranges).max())


def write_blob(path,data,level=9):
    raw=zstd.ZstdCompressor(level=level,write_checksum=True).compress(data)
    path.write_bytes(struct.pack('<I',len(data))+raw)


def paint(rgb,material=0):
    """The fourth channel is a shader material slot (0..255)."""
    return np.array([*bytes.fromhex(rgb),material],dtype='u1')


def _quantize(a,d=500.):
    return (np.rint(a*d)/d).astype('<f4')


def quad_indices(count):
    return (np.arange(count,dtype='i4')[:,None]*4+np.array([0,2,1,0,3,2],dtype='i4')).ravel()


class Blocks:
    def __init__(self,span=256):
        self.span=span
        self.cells=defaultdict(list)
        self.triangles=0

    def quads(self,points,ink,uv=None,normals=None,reverse=False):
        """Oriented batch of quads. Positive cross edge x edge is outside."""
        points=np.asarray(points).reshape(-1,4,3)
        count=len(points)
        if count==0:return
        if normals is None:
            v=unit(np.cross(points[:,2]-points[:,0],points[:,3]-points[:,1]))
            normals=np.broadcast_to(v[:,None,:],points.shape)
        else:
            normals=np.broadcast_to(np.asarray(normals),points.shape)
        if uv is None:
            du=np.linalg.norm(points[:,1]-points[:,0],axis=1)
            dv=np.linalg.norm(points[:,3]-points[:,0],axis=1)
            uv=np.zeros((count,4,2),'f')
            uv[:,1:3,0]=du[:,None]
            uv[:,2:,1]=dv[:,None]
        else:
            uv=np.broadcast_to(np.asarray(uv),(count,4,2))
        ink=np.asarray(ink)
        if ink.ndim==2:ink=ink[:,None,:]
        col=np.broadcast_to(ink,(count,4,4))
        if reverse:
            points,uv,col=points[:,::-1],uv[:,::-1],col[:,::-1]
            normals=-normals[:,::-1]
        # One draw per visible spatial block and material family.
        group=np.floor(points.mean(1)[:,[0,2]]/self.span).astype('i4')
        labels=group[:,1]*4096+group[:,0]
        self.triangles+=2*count
        idx=np.argsort(labels)
        for ii in np.split(idx,np.flatnonzero(np.diff(labels[idx]))+1):
            self.cells[tuple(group[ii[0]])].append((points[ii],normals[ii],uv[ii],col[ii]))

    def save(self,name):
        # Surfaces are sets of four vertices. Indices are implicit in the file
        # and shared in the loader to save both memory and decompression time.
        raw=bytearray(struct.pack('<I',len(self.cells)))
        for key in sorted(self.cells):
            chunks=self.cells[key]
            p,n,u,c=[np.concatenate(x).reshape(-1,x[0].shape[-1]) for x in zip(*chunks)]
            assert np.isfinite(p).all() and np.isfinite(n).all() and np.isfinite(u).all()
            raw.extend(struct.pack('<I',len(p)))
            raw.extend(_quantize(p,1000.).tobytes())
            raw.extend(_quantize(n,2048.).tobytes())
            raw.extend(_quantize(u,256.).tobytes())
            # Pack two unorm8 attributes in each full 32-bit UV2 component.
            # GLES on some desktop drivers exposes only R for CUSTOM0.
            rgbm=c.astype('<f4')
            raw.extend((rgbm[:,:2]*256.+rgbm[:,2:]).astype('<f4').tobytes())
        target=DEST/(name+'.bsv')
        write_blob(target,raw)
        print(name,len(self.cells),'cells',self.triangles,'triangles',round(target.stat().st_size/1e6,2),'MB')

UP=np.array([0.,1.,0.])

def band(block,a,b,tone,sel=None,st=None,reverse=False,along=None):
    """Ribbon oriented from edge a to b, then along its length."""
    if sel is None:sel=slice(None)
    ab=np.stack((a[:-1],b[:-1],b[1:],a[1:]),axis=1)
    if st is None:
        delta=np.linalg.norm(np.diff(a,axis=0),axis=-1)
        st=np.r_[0,np.cumsum(delta)]
    width=np.linalg.norm(a-b,axis=-1)
    u=st*0.
    if along is not None:
        v=along
    else:v=width
    coords=np.stack([xz2(u[:-1],st[:-1]),xz2(v[:-1],st[:-1]),xz2(v[1:],st[1:]),xz2(u[1:],st[1:])],axis=1)
    if tone.ndim==2:tone=tone[sel]
    block.quads(ab[sel],tone,coords[sel],reverse=reverse)


def beams(block,a,b,w,h,tone,caps=True,n=4):
    a,b=np.broadcast_arrays(np.asarray(a).reshape(-1,3),np.asarray(b).reshape(-1,3))
    if not len(a):return
    f=unit(b-a)
    pitch=np.where((np.abs(f[:,1])>.98)[:,None],np.array([0.,0.,1.]),UP)
    s=unit(np.cross(pitch,f))*np.broadcast_to(np.asarray(w),(len(f),))[:,None]*.5
    v=unit(np.cross(f,s))*np.broadcast_to(np.asarray(h),(len(f),))[:,None]*.5
    if n==4:pro=[s+v,v-s,-v-s,s-v]
    else:pro=[s*np.cos(r)+v*np.sin(r) for r in np.arange(n)*np.pi*2./n]
    for p,q in zip(pro,pro[1:]+pro[:1]):
        block.quads(np.stack([a+p,a+q,b+q,b+p],axis=1),tone)
    if caps:
        if n==4:
            block.quads(np.stack([b+i for i in pro],axis=1),tone)
            block.quads(np.stack([a+i for i in pro[::-1]],axis=1),tone)
        else:
            for p,q in zip(pro,pro[1:]+pro[:1]):
                block.quads(np.stack([b,b+p,b+q,b],axis=1),tone)
                block.quads(np.stack([a,a+q,a+p,a],axis=1),tone)


def cuboids(block,p,rad,base,w,d,h,tone,bottom=False):
    p=np.asarray(p).reshape(-1,2)
    a=perp(np.broadcast_to(rad,(len(p),)))*np.broadcast_to(np.asarray(w),(len(p),))[:,None]*.5
    b=unit(left(a))*np.broadcast_to(np.asarray(d),(len(p),))[:,None]*.5
    ring=[xyz(p+i,base) for i in (b-a,b+a,a-b,-b-a)]
    top=[i+(np.asarray(h).reshape(-1,1)*UP) for i in ring]
    block.quads(np.stack(top,axis=1),tone)
    if bottom:block.quads(np.stack(ring,axis=1),tone,reverse=True)
    for i in range(4):
        block.quads(np.stack((ring[i],ring[i-1],top[i-1],top[i]),axis=1),tone)
