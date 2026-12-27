"""Blackstone 04B. Generate original brush geometry, leaf data and habitat.

Run after forestry.py and the district bakes. All lengths are metres.
Requires Python 3, numpy, scipy, opencv-python-headless and zstandard.
No DCC cache, photographs or network downloads are used.
"""
from pathlib import Path
import math
import random
import json
import struct
import numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import distance_transform_edt
import zstandard as zs
import cv2

GAME = Path(__file__).resolve().parents[3] / "games/apex-grand-prix-godot"
DATA = GAME / "assets/blackstone"
SEED = 4230704
UP = np.array([0., 1., 0.])
TAU = math.tau
# Name, min/max stature, spread, leader count, shoot count, leaf
# length relative to leader, half-width/length, arch, lean, bare fraction.
HABIT = [
    ("bilberry", .30, .90, .85, 5, 5, .164, .34, .12, .31, .035),
    ("hazel", 1., 2.5, .62, 9, 9, .083, .37, .24, .12, .022),
    ("bramble", .60, 1.5, .89, 8, 7, .109, .29, .45, .23, .046),
    ("osier", .80, 2.2, .60, 10, 9, .116, .106, .27, .32, .03),
    ("bearberry", .20, .80, 1.26, 8, 7, .114, .244, .16, .32, .018),
    ("broom", .30, 1.2, .84, 7, 7, .085, .155, .09, .24, .42),
]


def read(name, header=True):
    data = (DATA / (name + ".bsv")).read_bytes()
    return zs.ZstdDecompressor().decompress(data[4:] if header else data)


def write(name, data):
    raw = struct.pack("<I", len(data)) + zs.ZstdCompressor(level=10).compress(data)
    (DATA / (name + ".bsv")).write_bytes(raw)
    print(name, len(data), "=>", len(raw), flush=True)


def norm(p):
    return p / max(1.e-9, math.sqrt(p @ p))


def radial(a):
    return np.array([math.cos(a), 0., math.sin(a)])


def cross(a, b):
    return np.array([a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]])


class Surface:
    def __init__(self):
        self.v, self.tris = [], []

    def put(self, p, n, u, v, tags):
        self.v.append((*p, *n, u, v, *tags))
        return len(self.v) - 1

    def quad(self, a, b, c, d):
        self.tris.extend((a, b, c, c, d, a))

    def store(self, unit):
        data = np.array(self.v, dtype="<f4")
        data[:, :3] /= unit
        assert np.isfinite(data).all() and len(self.tris) % 3 == 0
        return (struct.pack("<II", len(data), len(self.tris))
                + b"".join(data[:, a:b].tobytes() for a, b in ((0,3),(3,6),(6,8),(8,10)))
                + np.array(self.tris, "<i4").tobytes())


def stem(surface, path, r, tip, sides, tags):
    # Transport the frame along the shoot to avoid snapping bark seams.
    e = norm(cross(path[-1] - path[0], radial(.3)))
    length = 0.
    for i, p in enumerate(path):
        axis = norm(path[min(len(path)-1, i+1)] - path[max(i-1, 0)])
        f = norm(cross(axis, e))
        e = cross(f, axis)
        t = i/(len(path)-1)
        radius = tip+(r-tip)*(1.-t)**1.27
        if i:
            length += np.linalg.norm(path[i]-path[i-1])
        for j in range(sides+1):
            a = (j/sides)*TAU
            n = math.cos(a)*e + math.sin(a)*f
            k = surface.put(p + n*radius, n, j/sides, length, tags)
            if i and j:
                surface.quad(k-2-sides, k-1-sides, k, k-1)


def blades(surface, root, s, end, outward, side, w, tags, fine):
    # Petiole and terminal point are shared by both resolutions. The
    # centre rib and lifted margins are real geometry in the driver's view.
    n = norm(cross(outward, side))
    if n[1] < 0:
        side, n = -side, -n
    bend = (end - root)
    if not fine:
        # Equal-area kite, retaining both petiole and real tip.
        for v, width in ((0.,0.),(.42,-1.34),(1.,0.),(.42,1.34)):
            k = surface.put(root+bend*v+side*w*width, n, .5+.37*width, v, tags)
        surface.quad(k-3,k-2,k-1,k)
        return
    for i, (v, width) in enumerate(((0., .045),(.18,.72),(.43,1.),(.7,.82),(.91,.34),(1.,.026))):
        for j in [-1.,0.,1.]:
            p = root+bend*v+side*j*w*width+n*w*(.29*math.sin(math.pi*v)+.19*abs(j)*width)
            q = norm(n-side*j*.31-outward*(.27-.57*v))
            k = surface.put(p, q, .5+.5*j*width, v, tags)
            if i and j != -1.:
                surface.quad(k-4, k-3, k, k-1)


def sprig_data(spec, tile):
    # Shared by the actual foliage and the distant folded spray.
    rand = random.Random(SEED+spec*331+tile*19)
    pairs = [6, 8, 7, 10, 8, 5][spec]
    for i in range(pairs):
        for hand in [-1., 1.]:
            if rand.random() < (.21 if spec==5 else .052):
                continue
            t = (i+.32+rand.uniform(-.24,.24))/pairs*.89
            length = (.44-.18*t)*rand.uniform(.86,1.18)
            yield t, hand*length*rand.uniform(.65,.97), length*(.54+t*.31), length*HABIT[spec][7]


def model(spec, shape):
    rng = random.Random(SEED+spec*125+shape)
    R = rng.uniform
    _, lo, hi, radius, leaders, shoots, leaf, width, arch, lean, bare = HABIT[spec]
    # A forked stool, a wind-pruned fan and an older thicket with a
    # central opening use different fork planes and lengths.
    branches = leaders + [-1, 0, 2][shape]
    meshes = [[Surface(),Surface()] for _ in range(3)]
    for j in range(branches):
        angle = TAU*(j/branches + R(-.067,.067)) + .61*shape
        side = radial(angle+math.pi/2.)
        out = radial(angle)
        left = radial(0.)
        rank = R(.21,1.) if j else [.14,.59,.78][shape]
        high = R(.83,1.18)*(1.-.41*rank) + (.24 if j == 0 else 0.)
        reach = radius*rank*R(.72,1.15)
        if shape==1:
            high *= .84+.23*math.cos(angle)
        root = out*R(.012,.094) - UP*.081
        bow = R(-.19,.17)
        phase = R(.02,.94)
        path=[]
        for i in range(10):
            t=i/9.
            p = root + UP*(high*t+arch*rank*math.sin(t*math.pi)+.08*t)
            p += out*reach*t**(1.59 if spec!=4 else .8)
            p += (side*bow*math.sin(t*4.2)+left*lean*(1.3 if shape==1 else .62)*t**1.8)
            path.append(p+side*R(-.024,.024)*t**.6)
        for lod,(wood,_) in enumerate(meshes):
            stem(wood, path if lod<2 else [path[q] for q in (0,3,6,9)],
                 .017*R(.94,1.05) if lod==0 else .017,.0018,[6,4,3][lod],(spec+.49,lod+phase))
        count = shoots+rng.randrange(-1,3)
        for q in range(count):
            at = (.17+.78*(q+.25)/count) if shape==0 else (.32+.63*(q+.18)/count)
            if spec==2: at=.28+.64*math.sqrt((q+.23)/count)
            idx=int(at*9)
            base=path[idx]+(path[idx+1]-path[idx])*(at*9-idx)
            twig=out*R(.16,.76)+side*R(.48,1.05)*(-1 if q&1 else 1)
            twig=norm(twig+UP*(R(.28,1.26)-arch*rank*1.52))
            if spec==3:twig=norm(twig-UP*rank*.59)
            if spec==4:twig=norm(twig+UP*.68)
            length=leaf*R(2.23,3.55)
            fork=base+twig*length*.44+UP*length*R(.012,.163)
            tip=base+twig*length
            rotation=R(-.87,.87)
            lateral=norm(cross(twig,UP))
            lateral=lateral*math.cos(rotation)+cross(twig,lateral)*math.sin(rotation)
            young=R(.38,.57)+at*.185
            if (spec==5 or j%4==1) and rng.random()<(.32 if spec==5 else .044):
                young=.93
            for lod,(wood,leaves) in enumerate(meshes[:2]):
                stem(wood,[base,fork,tip],.0042,.00078,4-lod,(spec+.58,lod+phase))
            if rng.random()<bare:
                stem(meshes[2][0],[base,tip],.0035,.0006,3,(spec+.51,2.+phase))
                continue
            tile=rng.randrange(4)
            for u,dx,dy,w in sprig_data(spec,tile):
                pos=base+(fork-base)*(u/.44) if u<.44 else fork+(tip-fork)*((u-.44)/.56)
                tilt=R(-.59,.66)
                vec=length*(lateral*dx+twig*dy+UP*(abs(dx)*tilt))
                normal=norm(UP+out*.6+side*R(-.83,.83))
                ax=norm(vec)
                wing=norm(cross(normal,ax))
                value=young if young>.86 else young+R(-.039,.039)+u*.054
                for lod,(_,leaves) in enumerate(meshes[:2]):
                    blades(leaves,pos,u,pos+vec,ax,wing,w*length,(spec+value,lod+phase),lod==0)
            page=meshes[2][1]
            face=norm(cross(twig,lateral))
            if face[1]<0:face=-face
            for row,t in enumerate([-.06,1.32]):
                center=base+twig*t*length
                if row==1:center+=(fork-(base+twig*.44*length))*.52
                for col,h in enumerate([-1.,0.,1.]):
                    point=center+length*(lateral*.59*h+face*.08*abs(h))
                    v=page.put(point,norm(face-lateral*h*.34),.5+.499*h,(t+.06)/1.38,(spec+young,2.+tile*.20+phase*.18))
                    if row and col:page.quad(v-4,v-3,v,v-1)
    unit=max(v[1] for v in meshes[0][1].v)
    return [[surface.store(unit) for surface in level] for level in meshes]


def geometry():
    packs=[model(sp,i) for sp in range(6) for i in range(3)]
    write("brush_models",struct.pack("<I",108)+b"".join(m for lod in range(3) for pack in packs for m in pack[lod]))


def atlas():
    # 6 species x 4 different terminal shoots. Eight percent lateral
    # guard band, bleed all colour channels, compensate lost mip coverage.
    s=256
    image=np.zeros((8*s,4*s,4),'u1')
    for sp in range(6):
        for j in range(4):
            screen=image[sp*s:(sp+1)*s,j*s:(j+1)*s]
            def px(x,y):
                return np.int32([(x/1.18+.5)*s,(y+.06)/1.38*s])
            cv2.line(screen,px(0.,0.),px(0.,1.),(95,164,50,255),3,cv2.LINE_AA)
            for u,dx,dy,w in sprig_data(sp,j):
                a=np.array([0.,u])
                v=np.array([dx,dy])
                f=norm(np.array([-dy,dx]))*w
                hull=[px(*(a+v*t+f*z)) for t,z in [(0,0),(.21,.76),(.47,1),(.8,.57),(1,0),(.7,-.85),(.36,-.94),(.13,-.45)]]
                cv2.fillConvexPoly(screen,np.array(hull),(int(142+u*52+dx*35),43,160,255),cv2.LINE_AA)
            mask=screen[:,:,3]<155
            idx=distance_transform_edt(mask,return_distances=False,return_indices=True)
            screen[:,:,:3]=screen[idx[0],idx[1],:3]
    target=np.mean(image[:,:,3]>=128)
    chain=[image.tobytes()]
    while max(image.shape[:2])>1:
        image=cv2.resize(image,(max(1,image.shape[1]//2),max(1,image.shape[0]//2)),interpolation=cv2.INTER_AREA)
        if image.shape[1]>=16:
            alpha=image[:,:,3]
            cut=float(np.quantile(alpha,1.-target))
            image[:,:,3]=np.clip(alpha.astype(float)*np.clip(128./max(1.,cut),.85,1.58),0,255)
        chain.append(image.tobytes())
    write("brush_sprays",b"".join(chain))


def layout(pilot=False):
    # Legacy slot 21 is a fern and 19 is the reed. Keep both. Only woody
    # roots 22/23 are retired. All neighbours are evaluated before tiling.
    rng=np.random.default_rng(SEED)
    bank=read("bank")
    n=struct.unpack_from("<I",bank)[0]
    table=np.frombuffer(bank,"<u4",n*5,4).reshape(-1,5)
    keys=np.repeat(table[:,0],table[:,4].astype(int))
    rows=np.frombuffer(bank,"<f4",offset=4+20*n).reshape(-1,16)
    sites=rows[np.isin(keys,[22,23])][:,[3,11]].copy()
    ferns=rows[keys==21][:,[3,11]]
    extra=ferns[(ferns[:,0]<-335)&(ferns[:,1]>115)&(ferns[:,1]<870)]
    # Secondary, younger margins of a stand, with irregular empty pockets.
    recruits=sites[rng.random(len(sites))<.32]
    recruits=recruits+rng.normal(0.,1.62,recruits.shape)
    p=np.vstack((sites,extra,recruits))
    outside=np.any(np.abs(p)>2036.,axis=1)
    x,z=p.T
    i,j=(np.rint(p).astype(int)+2048).T
    grade=np.frombuffer(read("altitude",False),"<f4").copy()
    delta=np.frombuffer(read("drift"),"<i4")
    grade[delta>>8]+=((delta&255)-128)*.001
    cuts=np.frombuffer(read("gullies"),"<i4").reshape(-1,2)
    grade[cuts[:,0]]+=cuts[:,1]*.01
    grade=grade.reshape(4096,4096)
    y=grade[j,i]
    slope=np.hypot(grade[j+1,i]-grade[j-1,i],grade[j,i+1]-grade[j,i-1])*.5
    soil=np.frombuffer(read("soil",False),'u1').reshape(4096,4096,4)
    kind=soil[j,i,0]&15
    canopy=np.frombuffer(read("habitat",False),'u1').reshape(1024,1024,4)[:,:,1]/255.
    closed=canopy[j//4,i//4]
    # Signed road margins, including service lanes and unmarked paths.
    valley=json.loads((GAME/"data/blackstone.json").read_text("utf8"))
    road=[]
    for link in valley["roads"]:
        line=np.array(link["points"]).reshape(-1,2)
        for a,b in zip(line[:-1],line[1:]):
            sub=np.linspace(a,b,max(1,math.ceil(np.linalg.norm(b-a)/2)),endpoint=False)
            road.append(np.column_stack([sub,np.full(len(sub),link["width"]*.5)]))
    samples=np.vstack(road)
    distance,ix=cKDTree(samples[:,:2]).query(p)
    margin=distance-samples[ix,2]
    starts=np.array([v["at"][::2] for v in valley["launch"]]+[v[:2] for v in valley["points"].values()])
    valid=(~outside)&(slope<.78)&(margin>1.25)&(soil[j,i,2]<16)&np.isin(kind,[3,4,5,6,7,8,9,10,11])
    valid&=cKDTree(starts).query(p)[0]>9.
    # Rasterise the actual obstacle axes. Test the narrow clearance of
    # a trunk separately from the visibility buffer around rails and signs.
    solids=np.zeros((4096,4096),'u1')
    for file in ("barriers","natural"):
        raw=read(file)
        rows=np.frombuffer(raw,"<f4",struct.unpack_from("<I",raw)[0]*9,8).reshape(-1,9)
        for sx,sz,w,d,b,t,c,s,k in rows.tolist():
            if k in [1,2]:
                cv2.circle(solids,(round(sx+2048),round(sz+2048)),int(w+.32),1,-1)
            else:
                r=1.6 if k!=3 else 1.18
                points=cv2.boxPoints(((sx+2048,sz+2048),((w+r)*2,(d+r)*2),math.degrees(math.atan2(s,c))))
                cv2.fillConvexPoly(solids,np.rint(points).astype('i'),2)
    valid&=solids[j,i]==0
    # The wet edge is derived from the same resident water mask as tyres.
    wet=soil[::2,::2,2]>26
    dist,nearest=distance_transform_edt(~wet,return_indices=True)
    bank_dist=dist[j//2,i//2]*2.
    shore=((bank_dist<19.)|((y<15.2)&(x>400)&(z<135)))&(bank_dist>1.8)
    exposed=(y>149.)|(slope>.34)
    pit=(np.hypot((x+1220)*.91,z+425)<629.)|np.isin(kind,[8,9])
    strip=(x>481)&(x<1531)&(z>208)&(z<1345)
    industrial=(x<-318)&(z>94)&(z<864)
    works=(x<-1125)&(z>860)
    cleared=strip|(samples[ix,2]>10)
    young=np.arange(len(p))>=len(sites)
    # Choose singletons and thickets from shared patch noise, not from
    # mutable per-cell PRNG state. Leave the outside of turns legible.
    noise=.46*np.sin(x*.074+z*.051)+.29*np.cos(z*.164-x*.09)+.25*np.sin(z*.419)
    large=(closed+.19*noise+rng.random(len(p))*.48>.54)&(~young)&(margin>3.)
    family=np.where(large,1,np.where((closed>.35)|young,0,2))
    family=np.where(exposed,4,np.where(pit|works,5,family))
    family=np.where(shore,3,family)
    family=np.where((industrial|cleared)&(~shore),np.where(noise<.0,0,5),family)
    valid&=(~cleared)|(margin>4.5)
    valid&=(~shore)|(bank_dist>2.8)
    valid&=(~young)|((noise>-.35)&(margin>2.3))
    valid&=(~industrial)|(margin>2.3)
    scale=np.array([h[1:3] for h in HABIT])[family]
    vigor=np.clip(.54+.16*noise+rng.uniform(-.35,.35,len(p))-.24*young,.03,.99)
    size=scale[:,0]+vigor*(scale[:,1]-scale[:,0])
    size=np.minimum(size,np.where(cleared|industrial,.72,np.where(margin<2.65,.83,2.5)))
    family[(size<1.)&(family==1)]=0
    size=np.maximum(size,np.array([a[1] for a in HABIT])[family])
    # Root direction away from neighbouring crowns, towards water for willow.
    tz,tx=nearest[:,j//2,i//2]*2-2048
    az=rng.uniform(-math.pi,math.pi,len(p))
    az[shore]=np.arctan2(tz-z,tx-x)[shore]+az[shore]*.13
    shade=np.arctan2(canopy[(j-5)//4,i//4]-canopy[(j+5)//4,i//4],
                     canopy[j//4,(i-5)//4]-canopy[j//4,(i+5)//4])
    az[family<2]=shade[family<2]+az[family<2]*.36
    az[family==4]=.94+az[family==4]*.31
    # Resolve overlaps and repeated neighbouring silhouettes in world space.
    shapes=rng.integers(0,3,len(p))
    tree=cKDTree(p)
    for a,b in sorted(tree.query_pairs(2.6)):
        if not (valid[a] and valid[b]):continue
        if np.linalg.norm(p[b]-p[a])<max(.74,(size[a]+size[b])*.37):
            valid[b]=False
        elif family[a]==family[b] and shapes[a]==shapes[b]:
            shapes[b]=(shapes[b]+1)%3
    if pilot:
        valid&=(np.hypot(x+50,z+358)<55.)|(np.hypot(x-637,z+203)<55.)
    spec=family*3+shapes
    # Full matrix y is resampled from the final cut terrain on admission.
    mat=np.zeros((len(p),16),'<f4')
    width=size*rng.uniform(.85,1.14,len(p))
    mat[:,0]=mat[:,10]=np.cos(az)*width
    mat[:,8]=np.sin(az)*width
    mat[:,2]=-mat[:,8]
    mat[:,5]=size
    mat[:,3]=x
    mat[:,7]=y
    mat[:,11]=z
    mat[:,12]=np.clip(.47+.25*noise+rng.uniform(-.21,.21,len(p)),.01,.99)
    mat[:,13]=np.clip(.77-bank_dist*.03+np.isin(kind,[5,7,10,11])*.33,0.,1.)
    mat[:,14]=np.where(pit|works,.87,np.clip(1.-margin*.107,0.,1.)*.61*(kind!=7))
    print("Habitat",np.bincount(family[valid]), "forms",np.bincount(spec[valid]),flush=True)
    for q in [[-50.06,-358.36],[637.39,-203.02],[-475.18,711.37]]:
        l=np.where(valid)[0][np.argmin(np.linalg.norm(p[valid]-q,axis=1))]
        print(q,np.round(p[l],2),HABIT[family[l]][0],round(size[l],2))
    tile=(np.floor((p+2048)/32).astype(int)@[1,128])*18+spec
    order=np.where(valid)[0][np.argsort(tile[valid],kind="stable")]
    ids,nums=np.unique(tile[order],return_counts=True)
    index=np.column_stack([ids,nums]).astype('<u4')
    write("brush_bank",struct.pack("<I",len(ids))+index.tobytes()+mat[order].tobytes())
    # One texel per metre. Thin only tall growth, leave old litter intact.
    edge=np.full((4096,4096),255,'u1')
    edge[j[valid],i[valid]]=0
    mask=cv2.distanceTransform(edge,cv2.DIST_L2,3)
    write("brush_cover",np.clip((1.32-mask)*179,0,255).astype('u1').tobytes())


if __name__=="__main__":
    import sys
    if "--layout" not in sys.argv:
        geometry()
        atlas()
    layout("--pilot" in sys.argv)
