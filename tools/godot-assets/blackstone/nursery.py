"""Parametric botanical meshes and orthographic middle-distance foliage.

World axes are Godot's. A near branch is a bent, two-sided fan on an actual
tapered bole. For distance we rasterise the same species along two axes
plus the overhead canopy. Deciduous leaves, berries, dead snags, drooping
larch tips and exposed roots cast shadows. No camera-facing geometry.
"""
import math
import struct
import random as rng
from math import sin,cos,pi,tau
import numpy as np
from scipy.spatial import ConvexHull
from construction import field, UP, unit, DEST, write_blob
from landform import emit

R=rng.uniform
FLAT=np.array([1.,0.,0.])
WHITE=np.ones(3)
ATLAS=None
BARK=1
BIRCH=2
ROCK=3
GRASS=4
DISTANT=5
FLOWER=6
DRIFTWOOD=7


def polar(yaw,grade=.0):
    return np.array([cos(yaw)*cos(grade),sin(grade),sin(yaw)*cos(grade)])


def texture(tile):
    if tile<4:
        first=np.array([tile%2,tile//2])*1024
        size=1024
    else:
        first=np.array([(tile-4)%2,(tile-4)//2])*512+[2048,0]
        size=512
    return (first+1.5)/[3072,2048],(size-3.)/np.array([3072,2048])


class Mesh:
    def __init__(self, tree=False):
        self.socket=0.
        self.medium=Mesh() if tree else None
        self.pos=[]
        self.normal=[]
        self.tex=[]
        self.extra=[]
        self.indices=[]

    def triangles(self):
        return len(self.indices)//3

    def strip(self,a,b,n,m,uv,fade,kind):
        i=len(self.pos)
        self.pos.extend((a,b))
        self.normal.extend((n,m))
        self.tex.extend(uv)
        # Fractional slot is the height of the branch socket above the
        # stem pivot. Preserve the integer material and the original shade.
        slot=kind+max(0.,min(24.,self.socket))/64.
        self.extra.extend([[slot,fade],[slot,fade]])
        return i

    def connect(self,i):
        self.indices.extend([i-2,i-1,i, i,i-1,i+1])

    def pipe(self,a,b,wide,tip,n,colour=1.,kind=BARK,base=0.):
        # Replay the same stem skeleton at middle distance. No reroll of the
        # botanical model, and no sub-pixel twigs beyond the near threshold.
        if self.medium is not None and (wide>.043 or kind==DRIFTWOOD):
            self.medium.pipe(a,b,wide,tip,5 if wide>.164 else 3,colour,kind,base)
        f=unit(b-a)
        s=unit(np.cross(f,UP if abs(f[1])<.90 else FLAT))
        z=unit(np.cross(s,f))
        h=np.linalg.norm(b-a)
        for k in range(n+1):
            t=k/n
            v=cos(t*tau)*s+sin(t*tau)*z
            u=t*max(1.,math.floor(wide*5))
            i=self.strip(a+v*wide,b+v*tip,v,v,[(u,base*.57),(u,(base+h)*.57)],colour,kind)
            if k:self.connect(i)

    def fan(self,root,target,span,tile,fade=1.,bend=0.,fold=0.,kind=0,pitch=.36,steps=1):
        # A soft crown normal looks out from the bole, not from either side
        # of a polygon. The normal varies across each arched spray.
        if self.medium is not None and tile!=11:
            # A single curved card carries the complete hanging spray.
            # Preserve the width of the crown and the visible lower edge.
            arch=bool(fold and steps==2)
            drop=bend+.52*fold
            a=root+UP*drop*(.19 if arch else .3)
            b=target+UP*drop*(.33 if arch else .18)
            self.medium.fan(a,b,span*(1.12 if arch else 1.029),tile,fade,
                            .63*drop,.0,kind,pitch,2 if arch else 1)
        direction=unit(target-root)
        horiz=unit(direction*[1,0,1])
        edge=unit(span)
        n=unit(UP*(1.-pitch)+horiz*pitch)
        first,scale=texture(tile)
        for j in range(steps+1):
            f=j/steps
            point=root+(target-root)*f+UP*bend*(4.*f*(1.-f))
            breadth=span*(.33+.67*math.sin(pi*(.19+.73*f))) if steps>1 else span
            a=unit(n-.34*edge+UP*f*.13)
            b=unit(n+.34*edge+UP*f*.13)
            shade=fade*(.67+.55*f)
            if fold:
                prev=self.strip(point-breadth+UP*fold,point,a,n,
                            [first+[.0,1.-f]*scale,first+[.5,1.-f]*scale],shade,kind)
                i=self.strip(point,point+breadth+UP*fold,n,b,
                            [first+[.5,1.-f]*scale,first+[1.,1.-f]*scale],shade,kind)
                if j:
                    for m in [prev,i]:self.indices.extend([m-4,m-3,m, m,m-3,m+1])
            else:
                i=self.strip(point-breadth,point+breadth,a,b,
                            [first+[.0,1.-f]*scale,first+[1.,1.-f]*scale],shade,kind)
                if j:self.connect(i)

    def arrays(self):
        return [np.asarray(data,'<f') for data in (self.pos,self.normal,self.tex,self.extra)]+[np.asarray(self.indices,'<i4')]

    def dump(self):
        arrays=self.arrays()
        assert all(np.isfinite(a).all() for a in arrays) and len(self.pos)>0
        assert min(self.indices)>=0 and max(self.indices)<len(self.pos)
        return struct.pack('<II',len(self.pos),len(self.indices))+b''.join(a.tobytes() for a in arrays)


def bole(mesh,h,width,kind=BARK,reach=1.,lean=.0,x=.0,root=0.,offset=.0):
    loc=[]
    curve=R(-.26,.26)
    yaw=rng.random()*tau
    phase=rng.random()*tau
    for j,u in enumerate([-.085,.012,.09,.26,.45,.65,.82,1.]):
        y=u*h
        stem=polar(yaw)*curve*sin(u*4.77)*reach+polar(phase)*sin(u*8.13)*.11*reach+FLAT*x
        p=stem+UP*(y+root)+FLAT*(max(0.,u)*lean)
        radius=width*[1.91,1.24,1.,.853,.724,.577,.378,.037][j]
        loc.append(p)
        if j:mesh.pipe(last,p,w,radius,10 if j<4 else 6,.83+.17*u,kind,offset+1.+last[1])
        last,w=p,radius
    if root==0.:
        for i in range(7):
            ang=i*tau/7+R(-.16,.16)
            start=loc[1]+UP*R(.12,.49)
            foot=loc[1]+polar(ang)*width*R(2.,3.45)-UP*R(.26,.39)
            mesh.pipe(start,foot,width*.57,width*.263,5,.88,kind)
            mesh.pipe(foot,foot+polar(ang+R(-.24,.24))*width*2.7-UP*.212,width*.269,.012,4,.78,kind)
    return lambda t:np.asarray([np.interp(t*h+root,np.array(loc)[:,1],np.array(loc)[:,j]) for j in range(3)])


def evergreen(variant):
    tree=Mesh(True)
    high,spread,bare,height,count,w=[
        (.69,3.291,.086,17.4,23,.297),(.731,2.95,.116,20.2,28,.323),
        (.367,3.71,.357,17.,16,.351),(.684,3.037,.13,14.2,20,.276)][variant]
    stem=bole(tree,height,w,reach=1.42 if variant==2 else .81)
    angle=R(0.,pi)
    for j in range(count):
        t=j/count
        centre=bare+(1.-bare)*t
        n=rng.choice([5,6,7]) if j<count*.76 else 6
        tree.socket=tree.medium.socket=centre*height
        angle+=R(.39,1.26)
        ring=R(.816,1.14) if j%2 else R(.688,1.09)
        if variant==2 and j in [5,6]:ring*=.54
        for k in range(n):
            portion=centre+R(-.024,.024)
            base=stem(portion)
            long=spread*(1.-t)**high*R(.827,1.31)*ring
            if variant==2:long*=.78+.29*math.sin(t*pi)
            if rng.random()<.083:long*=R(.32,.68)
            yaw=angle+k*tau/n+R(-.24,.24)
            rise=R(-.354,.017)+t*t*.516
            if variant==2:rise+=.29
            if variant==3:rise-=.119
            if variant==0 and t<.24:rise-=.16
            # Shorn windward face, side shoots on the lee side. Closed
            # young spruce, sparse larch and umbrella pine have different
            # breaks in their whorls rather than scaled radial tiers.
            lee=math.cos(yaw-.76*variant+t*.95)
            long*=1.+lee*(.14 if variant==0 else .236)
            if variant==1:rise-=.16*(1.-t)
            if variant==2:rise+=.22*(.81-t)
            if t<.69 and (lee<-.72 or rng.random()<.056) and rng.random()<.54:
                twig=base+polar(yaw,rise-.22)*long*.52
                tree.pipe(base,twig,.053,.019,4,.78)
                tree.pipe(twig,twig+polar(yaw+.37,.19)*.21,.019,.004,3,.83)
                continue
            side=polar(yaw+pi*.5)
            end=base+polar(yaw,rise)*long
            mid=(base+end)*.5-UP*long*.091
            if t<.63 and (k%2==0 or long>1.92):
                tree.pipe(base,mid,.037*(1.-.77*t),.021,3,.849)
            fade=(.703+.319*t)*R(.792,1.245)
            tile=1 if (variant>1)^(rng.random()<.2) else 0
            width=R(.265,.392)*long
            # A horizontal branch, then a distinct, downward tier on the
            # left and right of the stem. An old spruce keeps curtains of
            # pendulous twigs, pine rosettes follow the rising tip.
            tree.fan(base,end,(side+UP*R(-.285,.285))*width,tile,fade,-long*.096,-long*.081,0,.49,2)
            for s in (-1,1):
                at=R(.205,.416)
                spray=base*(1.-at)+end*at-UP*long*(4.*at*(1.-at)*.095)
                reach=end+side*s*long*R(.091,.221)
                reach+=UP*long*(R(.09,.307) if variant==2 else R(-.186,.006))
                reach=reach*.879+spray*.121
                tilt=(side*s*R(.21,.66)+UP*(.786 if variant==2 else -.876))*width
                tree.fan(spray,reach,tilt,1-tile,fade*.869,-long*.029,.0,0,.691,1)
                if t>.879:continue
                for off in range(1 if variant==2 or t>.56 else 2):
                    u=(.34 if not off else .68)+R(-.11,.151)
                    shoot=base*(1.-u)+end*u-UP*long*(4.*u*(1.-u)*.089)
                    lean=R(.0,.53) if variant==2 else R(-1.07,-.29)
                    twig=polar(yaw+s*R(.61,1.16),lean)
                    size=long*R(.308,.546)
                    tree.fan(shoot,shoot+twig*size,(side*s+UP*R(-.78,.44))*size*.358,
                             11,fade*R(.79,1.1),pitch=.69)
            if variant==2 or t>.69:
                angle2=yaw+R(-1.,1.)
                q=polar(angle2,R(.3,.838))
                length=R(.293,.538)*long
                tree.fan(end-q*length*.566,end+q*length*.59,
                        polar(angle2+pi*.5)*length*.361,11,fade*1.13,pitch=.477)
    tree.socket=tree.medium.socket=height*.85
    for i in range(21):
        axis=polar(i*2.39)
        start=.85+.0067*i
        broad=.457*(1.-i*.04)
        tree.fan(stem(start),stem(start)+UP*(.32+broad)+axis*broad*1.34,
                 polar(i*2.39+pi*.5)*broad*.57,i%2,1.02)
    tree.socket=tree.medium.socket=0.
    for i in range(int(bare*70)):
        u=rng.uniform(.058,bare+.01)
        v=polar(R(.0,tau),R(-.51,.21))
        point=stem(u)+v*R(.28,1.316)
        tree.pipe(stem(u),point,R(.041,.071),.011,4,.787)
        if i%2==0:
            spur=point*.68+stem(u)*.32
            tree.pipe(spur,spur+.12*v+UP*R(.12,.34),.023,.008,3,.77)
    return tree


def broad(variant):
    tree=Mesh(True)
    h,w,extent,spring,kind=[(12.41,.233,3.84,.249,BIRCH),(10.9,.339,4.52,.184,BARK),
                (6.7,.232,3.25,.148,BARK),(9.05,.293,3.33,.266,DRIFTWOOD)][variant]
    stem=bole(tree,h,w,kind,1.41,.64 if variant in (0,1) else -1.08)
    count=20 if variant<2 else 13
    for i in range(count):
        t=i/count
        base_u=spring+(1.-spring)*t
        tree.socket=tree.medium.socket=base_u*h
        base=stem(base_u)
        yaw=i*2.395+R(-.61,.62)
        wide=extent*R(.63,1.14)*(.43+.61*math.sin(.4+t*2.87))
        wide*=1.+.21*math.cos(2.*yaw-variant)+.16*math.cos(yaw+.47*i)
        point=base+polar(yaw,R(.34,.77))*wide*.774
        thick=w*.39*(1.-.71*t)
        tree.pipe(base,point,thick,.041,5,.82,kind)
        for j in range(3):
            a=yaw+R(-1.112,1.112)
            end=point+polar(a,R(-.41,1.21) if variant==2 else R(.08,1.18))*R(.59,1.96)
            tree.pipe(point,end,.044,.014,4,.85,kind)
            if variant==3:
                for k in (-1,1):
                    vec=polar(a+k*.83,R(-.44,1.21))
                    tree.pipe(end,end+vec*R(.38,.96),.024,.004,3,.84,kind)
                continue
            for k in range(5):
                ang=a+k*1.231+R(.0,.71)
                d=polar(ang,R(-1.35,-.3) if variant==2 else R(-.84,1.327))
                length=R(1.13,2.37)*(1.-.29*t)
                flare=unit(polar(ang+pi*.5)+UP*R(-.91,.73))*length*.55
                tile=3 if variant==2 else rng.choice([2,10,10])
                tree.fan(end-d*.21,end+d*length,flare,tile,(.72+.35*t)*R(.81,1.21),.25,-.162 if k%2 else .0,pitch=.66,steps=1)
    return tree


def herb(i):
    mesh=Mesh()
    kind=FLOWER if i==4 else GRASS
    height=(.39,.24,.68,1.66,.47,.746,1.487,1.02)[i]
    radius=(.48,.53,.42,.49,.53,.66,.68,.44)[i]
    n=(3,2,4,5,4,8,16,11)[i]
    for j in range(n):
        yaw=j*tau/n+R(.0,.56)
        p=polar(yaw)
        stem=(p*R(.12,.48)*radius-UP*.124) if i!=5 else -UP*.082
        r=R(.216,.82) if i>4 else R(.05,.46)
        end=stem+p*height*r+UP*height*R(.76,1.14)
        if i==5:end-=UP*.367
        span=polar(yaw+pi*.5)*radius*R(.77,1.23)
        mesh.fan(stem,end,span,i+4,R(.9,1.15),height*(.435 if i==5 else .089),0.,
                 kind,.11 if i<=4 else .62,3 if i==5 else 1)
    return mesh


def gravel_group(i):
    # A jointed block is a poor proxy for loose aggregate on the course.
    # Split the same deposit into scree and its satellites. Maximum exposed
    # height is below 45 mm even on the largest 0.328 m survey transform.
    mesh = Mesh()
    feed = np.random.default_rng(81490+i*17)
    key = feed.uniform(-.45, .45)
    for k in range(5):
        a = feed.uniform(.21, 1.) + k*2.399963
        r = 0. if k == 0 else feed.uniform(.48, 1.21)
        offset = r * np.array([np.sin(a), .0, np.cos(a)])
        scale = (.57-.071*(i-4)) if not k else feed.uniform(.093, .249)
        axes = np.array([1., .187+.02*(i-4), feed.uniform(.53,.876)])
        count = 23 if k == 0 else 10
        spin = a + key
        rot = np.array([[math.cos(spin),0,-math.sin(spin)],
                        [0,1,0],[math.sin(spin),0,math.cos(spin)]])
        cloud = []
        for j in range(count):
            v = polar(j*2.399963, math.asin((j+.5)*2./count-1.))
            v *= feed.uniform(.69,1.161)
            v[1] = min(v[1], .924+key*v[0], .862+.415*v[2])
            v[0] += .096*v[1]-.187*v[2]
            cloud.append((v*axes)*scale)
        points = np.array(cloud) @ rot.T + offset
        hull = ConvexHull(points)
        for face, plane in zip(hull.simplices,hull.equations):
            b,c,d = points[face]
            normal = plane[:3]
            flip = np.cross(c-b,d-b) @ normal > 0.
            start = len(mesh.pos)
            for p in (b,d,c) if flip else (b,c,d):
                mesh.pos.append(p)
                rim = unit((((p-offset) @ rot)/(axes*axes)) @ rot.T)
                mesh.normal.append(unit(normal*.63+rim*.37))
                mesh.tex.append((p[0],p[2]))
                mesh.extra.append([ROCK, .28+.25*p[1]/scale+.077*k])
            mesh.indices.extend([start,start+1,start+2])
    return mesh


def boulder(i):
    if i >= 4:
        return gravel_group(i)
    # A truncated, sheared joint plane plus flaked edges. Per-corner normals
    # retain the face planes but soften ordinary low-angle bevels.
    mesh=Mesh()
    cloud=[]
    count=148 if i in (0,1,2) else 64
    stretch=[1.,.79,.93,.62][i]
    shear=R(-.26,.26)
    for j in range(count):
        v=polar(j*2.399963,math.asin((j+.5)*2./count-1.))
        v=np.sign(v)*np.abs(v)**(.36 if i%2 else .39)
        v*=R(.931,1.05)
        v[1]=min(v[1],.82+shear*v[0],.971-.39*v[2])
        v[2]=min(v[2],.813-.28*v[0])
        v[0]+=v[1]*.134
        v[1]*=stretch
        v[2]*=.63
        v[1]=min(v[1],1.26-.78*v[0],.865-v[2]*.173+v[0]*.37)
        v[0]=min(v[0],.926+v[2]*.315-.24*v[1])
        cloud.append(v)
    points=np.array(cloud)
    hull=ConvexHull(points)
    for face,plane in zip(hull.simplices,hull.equations):
        a,b,c=points[face]
        normal=plane[:3]
        flip=np.cross(b-a,c-a)@normal>0.
        start=len(mesh.pos)
        for p in (a,c,b) if flip else (a,b,c):
            mesh.pos.append(p)
            rel=unit(p/[1.,stretch**2,.77])
            mesh.normal.append(unit(normal*.891+rel*.109))
            mesh.tex.append((p[0],p[2]))
            mesh.extra.append([ROCK,.89+.18*p[1]])
        mesh.indices.extend([start,start+1,start+2])
    return mesh


def bake_tree(tree,axis,limits,w,h):
    global ATLAS
    if ATLAS is None:
        import zstandard
        data=zstandard.ZstdDecompressor().decompress((DEST/"needles.bsv").read_bytes())
        ATLAS=np.frombuffer(data,"u1").reshape(2048,3072,4)
    sphere=limits
    hi,lo=np.asarray(limits).T[:2]
    inv=1./(hi-lo)
    pixels=np.array([w,h])
    pos,normals,tex,extra,faces=tree.arrays()
    view=(pos@axis.T)[:,:2]
    xy=(view-lo)*inv*pixels
    depth=pos@np.cross(axis[0],axis[1])
    target=np.zeros((h,w,4),'f')
    zmap=np.full((h,w),-100.,'f')
    grid_y,grid_x=np.mgrid[:h,:w].astype('f')+.5
    for face in faces.reshape(-1,3):
        triangle=xy[face]
        xmin,ymin=np.maximum(0,(triangle.min(0)).astype(int))
        xmax,ymax=np.minimum(pixels,(triangle.max(0)+1.).astype(int))
        if xmax<=xmin or ymax<=ymin:continue
        origin=triangle[0]
        u,v=triangle[1:]-origin
        den=(u[0]*v[1]-u[1]*v[0])
        if abs(den)<.002:continue
        ix=np.s_[ymin:ymax,xmin:xmax]
        x=grid_x[ix]-origin[0]
        y=grid_y[ix]-origin[1]
        a=(x*v[1]-y*v[0])/den
        b=(y*u[0]-x*u[1])/den
        inside=(a>=0)&(b>=0)&(a+b<=1.)
        if not inside.any():continue
        coord=np.stack([1.-a[inside]-b[inside],a[inside],b[inside]],1)
        yy,xx=np.nonzero(inside)
        z=coord@depth[face]
        valid=z>zmap[ix][yy,xx]
        slot=int(extra[face[0],0])
        if slot==0:
            samples=(coord@tex[face]*[3072,2048]).astype(int)
            tint=ATLAS[samples[:,1],samples[:,0]].astype('f')
            valid&=tint[:,3]>97.
            tint[:,:3]*=255./np.maximum(1.,tint[:,3:])
        else:
            tint=np.broadcast_to([124 if slot!=BIRCH else 199,255,41,255],(len(z),4)).astype('f')
        if not valid.any():continue
        tip=coord@normals[face]
        shade=coord@extra[face,1]
        tint[:,0]*=shade*(.86+.25*tip[:,1])
        tint[:,3]=255.
        hit=yy[valid],xx[valid]
        zmap[ix][hit]=z[valid]
        target[ix][hit]=tint[valid]
    # Integrate coverage and amplify ambient occlusion below the canopy.
    a=target[:,:,3]/255.
    from scipy.ndimage import gaussian_filter
    enclosed=gaussian_filter(a,h*.035)
    target[:,:,0]*=1.09-.233*enclosed
    return np.clip(target,0,255).astype('u1')


def reduction(tree,index,page):
    import cv2
    coords=np.array(tree.pos)
    radius=np.abs(coords[:,[0,2]]).max()+.248
    high=coords[:,1].max()+.19
    low=-.77
    size=page.shape[0]
    # Two distinct orthogonal profiles and an overhead cap give the actual
    # silhouette from the hills, reflections and the interactive atlas.
    for i,axis in enumerate([FLAT,np.array([0.,0.,1.]),FLAT]):
        up=UP if i<2 else np.array([0.,0.,1.])
        lim=np.asarray([(radius,-radius),(high,low) if i<2 else (radius,-radius)])
        width=256
        height=512 if i<2 else 256
        x=(index%4)*512+(i==1)*256
        y=index//4*512 if i!=2 else 1024
        if i==2:x=index*256
        pad=4
        image=bake_tree(tree,np.stack([axis,up]),lim,width*2-pad*4,height*2-pad*4)
        buf=cv2.resize(image,(width-2*pad,height-2*pad),interpolation=cv2.INTER_AREA)
        page[y+pad:y+height-pad,x+pad:x+width-pad]=buf


def profiles():
    """Ten triangles per tree, common to all species. A crown keeps its own
    yaw, tilt, radius, height, shading and three species-specific images.
    The shader applies the measured original bounds in the same local axes.
    """
    result=Mesh()
    for i,axis in enumerate([FLAT,np.array([0.,0.,1.]),FLAT]):
        up=UP if i<2 else np.array([0.,0.,1.])
        side=np.cross(axis,up)
        for t in ((.0,.48,1.) if i<2 else (.0,1.)):
            if i<2:
                p=up*t+side*(.21*sin(t*pi))
            else:
                p=UP*.65+up*(2.*t-1.)
            a=unit(-axis*.62+UP*(.41+.38*t))
            b=unit(axis*.62+UP*(.41+.38*t))
            n=result.strip(p-axis,p+axis,a,b,[(0.,t),(1.,t)],1.,i)
            if t>0.:result.connect(n)
    return result

def sun_samples(trees):
    # Fixed hour and altitude for the valley. Capture each branch from the
    # actual light elevation. The instancer selects the adjacent azimuth
    # according to each surveyed trunk's local yaw, never the driving camera.
    import cv2
    faces=[]
    slope=math.tan(math.radians(19.16))
    for tree in trees:
        coords=np.array(tree.pos)
        radius=np.abs(coords[:,[0,2]]).max()+.248
        high=coords[:,1].max()+.19
        box=radius*1.234
        span=np.asarray([(box,-box),(high+.47*box,-.77-.47*box)])
        for k in range(16):
            u=k*tau/16.
            sun=np.array([sin(u),0.,cos(u)])
            side=np.array([cos(u),0.,-sin(u)])
            axis=np.stack([side,UP-slope*sun])
            stamp=bake_tree(tree,axis,span,384,768)[:,:,3]
            faces.append(cv2.resize(stamp,(192,384),interpolation=cv2.INTER_AREA))
    emit("silva",np.asarray(faces,'u1'))


def generate():
    rng.seed(174982)
    page=np.zeros((2048,2048,4),'u1')
    sets=[]
    for i in range(8):
        tree=evergreen(i) if i<4 else broad(i-4)
        sets.append(tree)
    sun_samples(sets)
    for i,tree in enumerate(sets):
        reduction(tree,i,page)
    sets.append(profiles())
    sets.extend([herb(i) for i in range(8)])
    # Secondary UV brightness bands also separate bed-fitted gravel
    # (UV2.y < 2/3) from load-bearing stone in foliage.gdshader.
    rocks = [boulder(i) for i in range(8)]
    for i, body in enumerate(rocks):
        if not all((shade < .6667) == (i >= 4) for _, shade in body.extra):
            raise ValueError("Gravel and cliff shade ranges intersect")
    sets.extend(rocks)
    sets.extend([t.medium for t in sets[:8]])
    emit('copse',page)
    write_blob(DEST/'plants.bsv',struct.pack('<I',len(sets))+b''.join(m.dump() for m in sets))
    print("Triangle counts",[m.triangles() for m in sets])


if __name__=="__main__":generate()
