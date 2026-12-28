"""Blackstone civil shop, in metres (X east, Y elevation, Z south).

The same placement transforms the skin, hard envelope, planted verge cut,
acoustic bounds and stopping area. Bolts and cladding never own collisions.
Only original geometry and the game's own PBR library and font are used.
"""
from pathlib import Path
from collections import defaultdict
from contextlib import contextmanager
import math
import json
import struct
import numpy as np
import zstandard as zstd

ROOT = Path(__file__).resolve().parents[4]
GAME = ROOT / 'games/apex-grand-prix-godot'
DATA = GAME / 'data'
ASSETS = GAME / 'assets/blackstone'
SITES = json.loads((DATA / 'blackstone_sites.json').read_text(encoding="utf-8"))
ATLAS = json.loads((DATA / 'blackstone.json').read_text(encoding="utf-8"))
PLOTS = json.loads((DATA / 'blackstone_premises.json').read_text(encoding="utf-8"))
ROADS = {r["id"]: np.array(r["points"]).reshape(-1, 2) for r in ATLAS['roads']}
PI, TAU = math.pi, math.tau
sin, cos = math.sin, math.cos
X, Y, Z = np.eye(3)
SIDES = (-1, 1)
CONCRETE = 'aea28a01'
CEMENT = '918b8201'
LIME = 'd3c7ac01'
SILL = 'c3b29401'
IRON = '3b444702'
WIRE = '26292b02'
ZINC = '9ba4a102'
NICKEL = '737e8102'
GLASS = '91afbc03'
OPAL = 'c6cfbd03'
HOT = 'ffdc9c04'
COOL = 'd2eee904'
RUBBER = '24232606'
GREASE = '43362e06'
MARINE = '27505a07'
PLATE = '47757407'
AMBER = 'eeac4007'
OXIDE = '9c482d07'
GREEN = '335c4507'
INK = '202c3307'
CREAM = 'ded4b607'
PALE = 'e7e0ca07'
CARMINE = 'bd3d2c07'
BOARD = '805d3c08'
SAWN = 'c0986508'
FIR = '926c4608'
SLATS = '7d827e09'
STRIPE = 'e8a6330a'
BRICK = 'a155380b'
CLINKER = '5f49400b'
SALMON = 'bc74500b'
STRANDS = '46413b0d'
TIN = '626f7205'
SHEET = '65898c05'
REDROOF = '91463605'
PAVING = '97908410'
PATCH = '5d5c5710'
LINE = 'dbbe7811'
WHITE = 'e3dfc911'
TRACK = '56534e12'
DRAIN = '5d524713'
SCUFF = '7d694914'
SOIL = '926d4415'
WATER = '44595516'
BED = '72665817'
TINEDGE = '6b767d07'
GOLD = 'daad4907'
GLOW = '84efbe04'
CHUNK = {'shell':0, 'join':1, 'furnish':2, 'bolt':3, 'window':4, 'ink':5, 'road':6, 'sign':7, 'stream':8}
assets = None
heights = None
def sample_bed(x, z):
    global heights
    if heights is None:
        raw = zstd.ZstdDecompressor().decompress((ASSETS / 'altitude.bsv').read_bytes())
        heights = np.frombuffer(raw,'<f').reshape(4096,4096)
    u,v=x+2048,z+2048
    a,b=int(u),int(v)
    i,j=u-a,v-b
    return float((heights[b,a]*(1-i)+heights[b,a+1]*i)*(1-j)+(heights[b+1,a]*(1-i)+heights[b+1,a+1]*i)*j)
def yaw(a):
    return np.array([[cos(a),0,sin(a)],[0.,1.,0.],[-sin(a),0.,cos(a)]])
def roll(a):
    return np.array([[cos(a),sin(a),0.],[-sin(a),cos(a),0.],[0,0,1.]])
def pitch(a):
    return np.array([[1.,0.,0.],[0.,cos(a),sin(a)],[0.,-sin(a),cos(a)]])
def unit(a):
    return a/max(.0000001,float(np.linalg.norm(a)))
def axes(edge):
    az=unit(edge)
    ax=unit(np.cross(Y if abs(az[1])<.998 else Z,az))
    return np.array([ax,np.cross(az,ax),az])
def dark(c,f=.79):
    return ''.join('%02x'%max(0,min(255,round(value*f))) for value in bytes.fromhex(c[:6]))+c[6:]
def mat(c,index):
    return c[:6]+'%02x'%index
def roundv(p):
    return [round(float(t),5) for t in p]
def textdata(data):
    return json.dumps(data,ensure_ascii=False,separators=(',',':'),allow_nan=False)
def packet(raw):
    return zstd.ZstdCompressor(level=7, write_checksum=True).compress(raw)
CHECK_ONLY=False
def write_new(path,b):
    if path.is_file():
        old=path.read_bytes()
        if path.suffix=='.json':
            old=old.replace(b'\r\n',b'\n')
        if old==b:return
    if CHECK_ONLY:
        raise ValueError(f'Generated asset out of date: {path.name}')
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_bytes(b)

class Yard:
    def __init__(self):
        global assets
        assets=self
        self.site = {}
        self.data = {k:[] for k in ('clear','hard','pave','change','acoustic','lamps','paths','panels','works','replace','cut','cells','porches')}
        self.data['stops']={}
        self.data['equipment']=[]
        self.data['revision']=2
        self.shapes = defaultdict(list)
        self.multiples={}
        self.lettering={}
        self.uv={}
        self.solids=0
        self.tier='shell'
    def open(self,zone,x,y,z,angle=0):
        self.site[zone]=(x,y,z,angle)
        return Form(zone,np.array([x,y,z]),yaw(angle))
    def reuse(self,zone,kind,i):
        v=SITES[kind][i]
        self.data['replace'].append([kind,round(v[0],3),round(v[2],3)])
        return self.open(zone,*v[:4])
    def route(self,zone,key,i):
        p=ROADS[key][i]
        d=ROADS[key][i+1]-ROADS[key][i-1]
        return self.open(zone,p[0],sample_bed(*p),p[1],math.atan2(-d[0],d[1]))
    def path(self,name,points,width=7.8):
        self.data['paths'].append([name,width,[roundv(p) for p in points]])
    def fair(self,line,width=6.,lip=3.,curve=False,bed=-1):
        """Feather the first and last spans into the surveyed road.
        Keep the tyre bed unless a bonded running strip is specified.
        Water and the unsealed shoulders always retain their own behaviour.
        """
        assert len(line)>=3 and min(math.dist(a[::2],b[::2]) for a,b in zip(line,line[1:]))>1.
        if curve:
            # Hermite fillets through the surveyed controls. Leave the first
            # and last tangent alone. Those are the blending lengths at the
            # tie-ins. A hard change of direction on the climb otherwise
            # leaves flat fans across the outer wheel path.
            p=np.asarray(line,dtype=float)
            delta=np.diff(p,axis=0)
            length=np.linalg.norm(delta[:,::2],axis=1)
            unit=delta/length[:,None]
            m=(unit[1:]+unit[:-1])*.5
            m[:,1]=np.where(unit[:-1,1]*unit[1:,1]<=0.,0.,m[:,1])
            shaped=[p[0],p[1]]
            for i in range(1,len(length)-1):
                for t in np.linspace(.0,1.,1+math.ceil(length[i]/1.18))[1:]:
                    a=t*t*(3.-2.*t)
                    bend=m[i-1]*(1.-t)-m[i]*t
                    shaped.append(p[i]+delta[i]*a+length[i]*t*(1.-t)*bend)
            line=shaped+[p[-1]]
        self.data['change'].append([width,lip,bed,.0,[roundv(p) for p in line],'fair'])
        return np.asarray(line)
    def cut(self,kind,x,z,w,d):
        self.data['cut'].append([kind,x,z,w,d])
    def transplant(self,kind,x,z):
        assert kind in ("stone","stump")
        self.cut(kind,x,z,.029,.029)
    def labels(self):
        # Author a single signed enamel sheet. Exterior boards retain their
        # backing mesh past the last legible mip. No mid-air Label3Ds.
        from PIL import Image,ImageFont,ImageDraw
        side=2048
        atlas=Image.new('RGBA',(side,side),'#25313a')
        draw=ImageDraw.Draw(atlas)
        font=ImageFont.truetype(str(GAME/'assets/fonts/Exo2-ExtraBold.ttf'),64)
        x=y=row=0
        for style in sorted(self.lettering,key=lambda a:-self.lettering[a][1]):
            title,ink,bg,border=style[:4]
            w,h=self.lettering[style]
            if x+w+12>side:
                y+=row+10
                x=row=0
            assert y+h+10<=side,(title,y+h+10)
            dx,dy=x+5,y+5
            draw.rectangle((x,y,x+w+9,y+h+9),fill='#'+bg[:6])
            if border:
                draw.rounded_rectangle((dx+2,dy+2,dx+w-3,dy+h-3),radius=4,outline='#'+ink[:6],width=2)
            # Match the roadside Exo 2 faces and their optical tracking.
            # Exo does not contain direction arrows. Draw them to cap height
            # instead of baking a replacement glyph into the navigation.
            dirs={"↑":0.,"→":.5*PI,"↓":PI,"←":-.5*PI}
            arrow=np.array([(0,-.453),(.46,-.012),(.317,.132),(.103,-.081),
                            (.103,.451),(-.103,.451),(-.103,-.081),(-.317,.132),(-.46,-.012)])
            jet=np.array([(0,-.496),(.059,-.45),(.071,-.141),(.466,.116),
                          (.466,.235),(.069,.076),(.046,.313),(.162,.411),
                          (.162,.488),(0,.439),(-.162,.488),(-.162,.411),
                          (-.046,.313),(-.069,.076),(-.466,.235),(-.466,.116),
                          (-.071,-.141),(-.059,-.45)])
            def run(font_size):
                f=font.font_variant(size=font_size)
                widths=[(font_size if ch in dirs or ch=='✈' else f.getlength(ch)) for ch in title]
                kern=font_size*.045
                return f,widths,kern,sum(widths)+kern*(len(title)-1)
            f,widths,gap,total=run(round(h*(.793 if border else .895)))
            while total>w-14 and f.size>4:
                f,widths,gap,total=run(max(4,min(f.size-1,math.floor(f.size*(w-14)/total))))
            assert total<=w-14,(title,w)
            pen=dx+.5*(w-total)
            cap=dy+h*.5
            for ch,advance in zip(title,widths):
                if ch=='✈':
                    points=jet*f.size+[pen+advance*.5,cap]
                    draw.polygon([tuple(t) for t in points],fill='#'+ink[:6])
                elif ch in dirs:
                    theta=dirs[ch]
                    pts=arrow@np.array([[cos(theta),sin(theta)],[-sin(theta),cos(theta)]])
                    points=pts*f.size+[pen+advance*.5,cap]
                    draw.polygon([tuple(t) for t in points],fill='#'+ink[:6])
                elif ch!=' ':
                    draw.text((pen,cap+f.size*.348),ch,font=f,anchor="ls",fill='#'+ink[:6])
                pen+=advance+gap
            self.uv[style]=np.array([[dx,dy+h],[dx+w,dy+h],[dx+w,dy],[dx,dy]],float)/side
            x+=w+10
            row=max(row,h)
        print('Enamel atlas',len(self.lettering),'plates,',y+row,'of',side,'rows')
        return atlas.tobytes()
    def bake(self):
        folder=ASSETS
        page=self.labels()
        raw=bytearray(b'BVC2')
        def block(data):
            pos=len(raw)
            raw.extend(packet(data))
            return [pos,len(raw)-pos,len(data)]
        self.data['atlas']=block(page)
        triangles=draws=total=0
        for key,batch in sorted(self.shapes.items()):
            zone,tier,prototype=key
            # A room is one opaque batch, with glazing and small fasteners
            # separately culled. Repeated bays are local-space instances.
            p=np.array([v[0] for v in batch])
            norm=np.cross(p[:,1]-p[:,0],p[:,3]-p[:,0])
            lengths=np.linalg.norm(norm,axis=1)
            assert np.min(lengths)>1.e-9, (key,p[np.argmin(lengths)])
            norm=norm/lengths[:,None]
            u=np.array([self.uv[v[2]] if isinstance(v[2],tuple) else v[2] for v in batch])
            c=np.array([list(bytes.fromhex(v[1])) for v in batch],dtype='f')
            m=np.repeat((c[:,:2]*256+c[:,2:])[:,None,:],4,axis=1)
            n=np.repeat(norm[:,None,:],4,axis=1)
            for i,v in enumerate(batch):
                if v[3] is not None:n[i]=v[3]
            size=len(batch)
            assert np.isfinite(p).all() and np.isfinite(n).all() and np.isfinite(u).all()
            bs=struct.pack('<I',4*size)
            for arr,step in ((p,1000.),(n,2048.),(u,16384. if tier in ('ink','sign') else 1024.),(m,1.)):
                bs+=(np.rint(arr*step)/step).astype('<f4').tobytes()
            poses=self.multiples.get((zone,prototype),[])
            if poses:
                bounds=np.vstack([p.reshape(-1,3)@np.array(v[3:]).reshape(3,3)+v[:3] for v in poses])
            else:bounds=p.reshape(-1,3)
            lo,hi=np.min(bounds,0),np.max(bounds,0)
            spec={'tag':zone,'kind':CHUNK[tier],'poses':poses,'centre':roundv((hi+lo)/2),'radius':round(float(np.linalg.norm(hi-lo))*.5,3)}
            assert spec['radius']<240.,(zone,tier,spec['radius'])
            if tier=='road':
                span_y=np.array([sample_bed(x,z) for x,_,z in bounds[::4]])
                spec['low']=math.floor(span_y.min())-3
                spec['high']=math.ceil(span_y.max())+3
            spec['packet']=block(bs)
            self.data['cells'].append(spec)
            triangles+=2*size
            total+=2*size*max(1,len(poses))
            draws+=1
        write_new(folder/'courts.bsv',raw)
        # One entry per line keeps hand-authored district diffs reviewable.
        j=',\n'.join('"'+key+'":'+('[\n'+',\n'.join(map(textdata,value))+'\n]' if isinstance(value,list) else textdata(value)) for key,value in self.data.items())
        write_new(DATA/'blackstone_courts.json',('{\n'+j+'\n}\n').encode())
        print('COURTS',len(self.site),'zones',draws,'batches',triangles,'unique', total,'instanced triangles,',len(raw),'bytes',len(self.data['hard']),'solids')
        return self.data

@contextmanager
def layer(tier):
    previous=assets.tier
    assets.tier=tier
    try:yield
    finally:assets.tier=previous

class Form:
    """A local frame, like a builder's square. +Z is the front face."""
    def __init__(self,zone,origin,mat3,proto=''):
        self.zone=zone
        self.o=origin
        self.b=mat3
        self.proto=proto
    def at(self,x=0,y=0,z=0,a=0,tilt=None):
        b=yaw(a)
        if tilt is not None:b=tilt@b
        return Form(self.zone,self.pt(x,y,z),b@self.b,self.proto)
    def pt(self,x,y,z):
        return np.array([x,y,z])@self.b+self.o
    def plan(self,x,z):
        xx,_,zz=self.pt(x,0,z)
        return np.array([xx,zz])
    def angle(self):
        return math.atan2(self.b[0,2],self.b[0,0])
    def bed(self,x,z):
        return sample_bed(*self.plan(x,z))-self.o[1]
    def repeat(self,name,poses):
        assert not self.proto and len(poses)>=2 and (self.zone,name) not in assets.multiples
        assets.multiples[(self.zone,name)]=[roundv([*v.o,*v.b.reshape(-1)]) for v in poses]
        return Form(self.zone,np.zeros(3),np.eye(3),name)
    def rect(self,x,z,w,d):
        return roundv([*self.plan(x,z),w,d,self.angle()])
    def clear(self,x,z,w,d):
        assets.data['clear'].append(self.rect(x,z,w,d))
    def pad(self,x,z,w,d,bed=2,level=None,lip=3):
        self.clear(x,z,w+.45,d+.45)
        assets.data['pave'].append(self.rect(x,z,w,d)+[bed,None if level is None else round(float(level+self.o[1]),4),lip])
    def roof(self,x,z,w,d,h):
        assets.data['acoustic'].append(self.rect(x,z,w,d)+[round(float(self.o[1]),4),h])
    def gate(self,key,x,z,w,d):
        assert key not in assets.data['stops']
        assets.data['stops'][key]=self.rect(x,z,w,d)+[round(float(self.o[1]),4)]
    def lamp(self,x,y,z,power=2.,size=8.,c=HOT):
        assets.data['lamps'].append([*roundv(self.pt(x,y,z)),power,size,c[:6]])
    def prop(self,key,x,z,angle=0):
        assets.data['equipment'].append([key,*roundv(self.plan(x,z)),round(self.angle()+angle,6)])
    def live(self,key,x,y,z,*settings):
        assets.data['works'].append([key,*roundv(self.pt(x,y,z)),round(self.angle(),5),*settings])
    def collision(self,x,y,z,w,h,d):
        assert not self.proto and w>0 and d>0 and h>0
        if abs(self.b[0,1])+abs(self.b[2,1])>.0001:raise ValueError('use explicit level spans')
        assets.data['hard'].append(roundv([*self.pt(x,y,z),w,h,d,self.angle()]))
    def face(self,points,c,uv=None,tier=None,normals=None):
        tier=tier or assets.tier
        if c[6:]=='03':tier='window'
        p=np.asarray(points)
        if uv is None:
            v=p[1]-p[0];w=p[3]-p[0]
            du=np.linalg.norm(v);dv=np.linalg.norm(w)
            uv=[[0,0],[du,0],[du,dv],[0,dv]]
        if normals is not None:normals=np.array(normals)@self.b
        assets.shapes[(self.zone,tier,self.proto)].append((p@self.b+self.o,c,uv,normals))
    def box(self,x,y,z,w,h,d,c,solid=False,tier=None,skip='',bev=0.):
        if solid:self.collision(x,y,z,w,h,d)
        assert w>0 and h>0 and d>0
        l,r=x-w*.5,x+w*.5
        a,b=y-h*.5,y+h*.5
        f,k=z+d*.5,z-d*.5
        if bev:
            # Splay the four vertical arrises, preserving the outside envelope.
            m=min(w*.38,d*.38,bev)
            v=[(l+m,f),(r-m,f),(r,f-m),(r,k+m),(r-m,k),(l+m,k),(l,k+m),(l,f-m)]
            for (p,q),(u,t) in zip(v,v[1:]+v[:1]):
                self.face([(p,a,q),(u,a,t),(u,b,t),(p,b,q)],c,None,tier)
            for yy,side in [(b,'U'),(a,'D')]:
                if side in skip:continue
                ring=v if yy==b else v[::-1]
                for i in range(0,8,2):
                    self.face([(x,yy,z)]+[(s,yy,t) for s,t in (ring[i],ring[i+1],ring[(i+2)%8])],c,None,tier)
            return
        if 'F' not in skip:self.face([(l,a,f),(r,a,f),(r,b,f),(l,b,f)],c,[(l,a),(r,a),(r,b),(l,b)],tier)
        if 'B' not in skip:self.face([(r,a,k),(l,a,k),(l,b,k),(r,b,k)],c,[(r,a),(l,a),(l,b),(r,b)],tier)
        if 'L' not in skip:self.face([(l,a,k),(l,a,f),(l,b,f),(l,b,k)],c,[(k,a),(f,a),(f,b),(k,b)],tier)
        if 'R' not in skip:self.face([(r,a,f),(r,a,k),(r,b,k),(r,b,f)],c,[(f,a),(k,a),(k,b),(f,b)],tier)
        if 'U' not in skip:self.face([(l,b,f),(r,b,f),(r,b,k),(l,b,k)],c,[(l,f),(r,f),(r,k),(l,k)],tier)
        if 'D' not in skip:self.face([(l,a,k),(r,a,k),(r,a,f),(l,a,f)],c,[(l,k),(r,k),(r,f),(l,f)],tier)
    def span(self,start,end,w,h,c,tier=None,caps=False):
        a,b=np.array(start),np.array(end)
        vec=b-a
        Form(self.zone,(a+b)*.5@self.b+self.o,axes(vec)@self.b,self.proto).box(0,0,0,w,h,np.linalg.norm(vec),c,tier=tier,skip='' if caps else 'FB')
    def tube(self,start,end,r,c,n=8,tier=None,caps=True,r2=None):
        a,b=np.array(start),np.array(end);m=axes(b-a)
        if r2 is None:r2=r
        ring=[(cos(TAU*i/n)*m[0]+sin(TAU*i/n)*m[1]) for i in range(n)]
        for i,u in enumerate(ring):
            v=ring[(i+1)%n]
            self.face([a+r*u,a+r*v,b+r2*v,b+r2*u],c,None,tier,[u,v,v,u])
        if caps:
            assert n%2==0
            for centre,v,radius in [(a,ring[::-1],r),(b,ring,r2)]:
                for i in range(0,n,2):
                    grain=None
                    if c[6:]=='0e':
                        grain=[(0.,0.)]+[(radius*q.dot(m[0]),radius*q.dot(m[1])) for q in (v[i],v[i+1],v[(i+2)%n])]
                    self.face([centre,centre+radius*v[i],centre+radius*v[i+1],centre+radius*v[(i+2)%n]],c,grain,tier)
    def band(self,points,r,c,n=6,tier=None):
        for a,b in zip(points,points[1:]):self.tube(a,b,r,c,n,tier,False)
    def panel(self,x,y,z,w,h,title,fg=CREAM,bg=INK,border=True,floor=False):
        dy=56 if h>=.52 else 40
        dx=max(50,min(455,int(dy*w/h)))
        style=title,fg,bg,border,dx,dy
        assets.lettering[style]=(dx,dy)
        a,b=x-w*.5,x+w*.5
        if floor:
            points=[(a,y,z+h*.5),(b,y,z+h*.5),(b,y,z-h*.5),(a,y,z-h*.5)]
        else:
            points=[(a,y-h*.5,z),(b,y-h*.5,z),(b,y+h*.5,z),(a,y+h*.5,z)]
        self.face(points,'ffffff00',style,'ink' if floor else 'sign')
    def sign(self,x,y,z,w,h,title,fg=CREAM,bg=INK,border=True):
        self.box(x,y,z,w+.055,h+.06,.106,mat(bg,7),tier='join',bev=.032)
        # Standard bay fascias use the same live type, offsets and metrics
        # as the surrounding storefronts. Small, rotated and directional
        # plates are baked together in one sheet, including bespoke arrows.
        if (w>=3.72 and h>=.91 and not self.proto and self.zone[:4]!='exit'
                and all(k not in title for k in '↑←→↓✈') and self.b[1,1]>.99999
                and int(fg[:2],16)>175 and int(bg[:2],16)<160):
            assets.data['panels'].append([title,*roundv(self.pt(x,y,z+.068)),
                                          round(self.angle(),6),w,h])
            if border:
                for s in SIDES:
                    self.box(x,y+s*(h*.5-.043),z+.056,w-.063,.026,.014,mat(fg,7),tier='join')
                    self.box(x+s*(w*.5-.038),y,z+.056,.024,h-.087,.014,mat(fg,7),tier='join')
            return
        self.panel(x,y,z+.058,w,h,title,fg,bg,border)
    def paving(self,x,z,w,d,c=PAVING,lift=.021,step=1.85):
        # UV mapped in physical metres. Only the vertices follow the shared
        # height field in the shader. No independent collision slab.
        u,v=self.b[[0,2]]
        start=self.pt(x-w*.5,0,z-d*.5)
        nx=max(1,math.ceil(w/step));nz=max(1,math.ceil(d/step))
        xx,zz=np.meshgrid(np.linspace(0,w,nx+1),np.linspace(0,d,nz+1))
        verts=start+xx[...,None]*u+zz[...,None]*v
        verts[:,:,1]=lift
        for i in range(nz):
            for j in range(nx):
                a=j*w/nx;b=i*d/nz
                dx=w/nx;dz=d/nz
                p=[verts[i+1,j],verts[i+1,j+1],verts[i,j+1],verts[i,j]]
                uv=[(a,b+dz),(a+dx,b+dz),(a+dx,b),(a,b)]
                assets.shapes[(self.zone,'road',self.proto)].append((np.array(p),c,uv,None))
    def ribbon(self,pts,w,c=LINE,lift=.038,step=1.55):
        """Continuous edge mitres, in metres along the run."""
        p=np.array(pts)
        chord=p[1:]-p[:-1]
        d=np.linalg.norm(chord,axis=1)
        assert (d>.001).all()
        side=(chord[:,[1,0]]/d[:,None])*[1,-1]
        corner=np.vstack([side[0],(side[1:]+side[:-1])*.5,side[-1]])
        corner*=w*.5/np.maximum((corner*corner).sum(axis=1,keepdims=True),.32)
        s=0.
        for i,span in enumerate(d):
            count=math.ceil(span/step)
            for k in range(count):
                def corners(f):
                    x,z=p[i]+chord[i]*f
                    xx,zz=(1-f)*corner[i]+corner[i+1]*f
                    return [(x+xx,lift,z+zz),(x-xx,lift,z-zz)]
                a,b=corners(k/count);j,l=corners((k+1)/count)
                uv=[(0,s),(w,s),(w,s+span/count),(0,s+span/count)]
                coords=np.array([a,b,l,j])@self.b+self.o
                coords[:,1]=lift
                assets.shapes[(self.zone,'road',self.proto)].append((coords,c,uv,None))
                s+=span/count
    def track(self,pts,gauge=1.58):
        # Corner cutting in arclength order removes hard kinks in both edges.
        # Keep the actual endpoints on the approaches.
        points=np.asarray(pts)
        for _ in range(2 if len(pts)>3 else 1):
            a,b=points[:-1],points[1:]
            pairs=np.stack([a*.75+b*.25,a*.25+b*.75],axis=1).reshape(-1,2)
            points=np.vstack([points[0],pairs,points[-1]])
        n=np.gradient(points,axis=0)
        n=n[:,[1,0]]*[1,-1]/np.linalg.norm(n,axis=1)[:,None]
        mark='392e2112' if self.zone=='grove' else TRACK
        for s in SIDES:self.ribbon(points+n*(gauge*.5*s),.285,mark,.041)
    def arrow(self,x,z,angle=0.,scale=1.,c=WHITE):
        p=self.at(x,0,z,angle)
        p.ribbon([(0,-2.16*scale),(0,1.3*scale)],.26*scale,c,.045)
        p.ribbon([(-.94*scale,.35*scale),(0,1.85*scale),(.94*scale,.35*scale)],.34*scale,c,.045)
