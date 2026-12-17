"""Terrain synthesis for Blackstone. Horizontal samples are texel centres.
The offline bake supplies both mechanical and optical properties. A car-sized
dynamic overlay is the only mutable part during a session.
"""
from pathlib import Path
import math
import time
import sys
import argparse
import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
import zstandard as zstd

from roadbook import (roads, aprons, circles, plazas, DEST, GAME, sites, places, zones, districts,
    xz, uv, unit, left, angle, ease, SCALE, CENTER, N, HALF, LAKE, ROAD, WET, CONCRETE,
    GRAVEL, DIRT, LOAM, GRASS, DEW, BEACH, SAND, MUD, BOG)
import json

ZERO=time.monotonic()
def note(*msg):
    print("%5.1fs"%(time.monotonic()-ZERO),*msg,flush=True)


def paint(index,bed,amount,first,under,strength):
    # The latest exposed layer wins. For marginal coverage keep the previous
    # dominant substrate, preserving the mechanical transition along verges.
    prev=np.where(strength[index]<128,first[index],under[index])
    first[index]=bed
    under[index]=prev
    strength[index]=np.rint((1.-np.clip(amount,0.,1.))*255).astype("u1")


def blit(target,value,mix):
    target+=(value-target)*mix


def smooth(a,b,x):
    return ease((x-a)/(b-a))


def square(x,z,cx,cz,a,b,fall):
    return smooth(0,fall,np.minimum(a-np.abs(x-cx),b-np.abs(z-cz)))


def disk(x,z,cx,cz,rx,rz,inner):
    return smooth(1.,inner,((x-cx)/rx)**2+((z-cz)/rz)**2)


def alignment():
    # Normalised convolution of the design profiles, providing a low frequency
    # guide to the hills. Leave the underside of viaducts open.
    m=N//8
    a=np.zeros((m,m),"f")
    b=a.copy()
    for r in roads.values():
        u,v=np.rint((r.p[~r.arch]+HALF)/8).astype(int).T
        np.add.at(a,(v,u),r.y[~r.arch])
        np.add.at(b,(v,u),1)
    g=ndi.gaussian_filter
    count=g(b,14.)
    return np.stack((g(a,14.)/np.maximum(count,.00001),smooth(.003,.051,count)))


class Field:
    def __init__(self):
        s=(N,N)
        self.h=np.zeros(s,'f')
        self.base=np.full(s,GRASS,'u1')
        self.under=self.base.copy()
        self.mix=np.zeros(s,'u1')
        self.water=np.zeros(s,'u1')
        self.depth=np.full(s,160,'u1')
        self.exposed=np.zeros(s,'u1')
        self.albedo=np.full(s,126,'u1')
        self.rock=np.zeros(s,'u1')
        self.edges=np.zeros(s,'u1')

    def mountains(self):
        knots=alignment()
        seeds=np.random.default_rng(6259)
        scales=[440,210,120,56,24,12,6,3]
        coeff={s:seeds.standard_normal((math.ceil(N/s)+10,)*2,dtype=np.float32) for s in scales}
        stripe=256
        for row in range(0,N,stripe):
            dst=np.s_[row:row+stripe,:]
            v,u=np.mgrid[row:row+stripe,0:N].astype("f")
            x,z=(u-HALF)/SCALE[0].astype('f')+724,(v-HALF)/SCALE[1].astype('f')+543
            # The physical world is in metres. Only masks are drawn on the
            # survey sheet, to keep geographical landmarks easy to maintain.
            def wave(s):
                loc=[v/s+4,u/s+4]
                return ndi.map_coordinates(coeff[s],loc,order=3,prefilter=False)
            ribbon=ndi.map_coordinates(knots[0],(v/8,u/8),order=1,mode="nearest")
            pull=ndi.map_coordinates(knots[1],(v/8,u/8),order=1,mode="nearest")
            a,b,c,d,e,f,g,j=(wave(s) for s in scales)
            foothill=a*13+b*8+c*3+d*1.6+e*.52+f*.23+g*.095+j*.024
            rim=smooth(1725,2080,np.maximum(abs(u-HALF),abs(v-HALF)))
            north=smooth(600,6,z)*smooth(1135,440,x)
            alpine=smooth(320,135,z)*smooth(1060,620,x)
            spine=1.-np.minimum(1.,np.abs((x-385+.65*(z-225)+49*a+14*b)/695))
            high=alpine*(.4+.66*spine)
            crag=disk(x,z,126,180,210,263,.23)+disk(x,z,406,53,181,163,.25)
            stress=np.clip(high+crag*.57+rim*.67,0,1.3)
            ridges=1.-np.abs(a+.48*b+.26*c+.14*d+.075*e+.041*f+.02*g+.008*j)
            h=25.+north**1.25*119.+high*183.+rim*(18.+62.*alpine)
            h+=crag*40.+stress*62.*ridges
            h+=foothill*(.48+1.05*north+1.12*rim)
            gain=np.maximum(.39,np.minimum(1.,1.-stress*.67))
            blit(h,ribbon,pull*gain*.91)
            h+=stress*(5.*b+3.1*c+2.3*d+1.7*e+1.04*f+.49*g+.19*j)
            # Gorge: leave a hollow under the curving upper viaduct.
            gorge=disk(x,z,400,192,83,56,.12)
            blit(h,178.+18.*d+9.*e,gorge)
            # Cut limestone quarry, broad bench tops and four weathered risers.
            pit=np.sqrt(((x-306+.12*(z-437))/231.)**2+((z-441)/128.)**2)
            dist=pit+.046*c+.017*d+.0088*e+.004*f+.0018*g
            outer=smooth(1.11,.94,dist)
            benches=13.+3.*dist+3.*e+1.5*d+.61*f+.14*g
            for radius,rise in ((.37,19.),(.54,18.),(.71,16.),(.86,15.)):
                benches+=rise*smooth(radius-.048,radius+.015,dist)
            benches+=smooth(.68,1.12,dist)*11.
            benches-=8.*disk(x,z,280,543,64,68,.10)
            blit(h,benches,outer)
            # Distinct shoulder and floor soils. Octaves below 12 m are
            # deliberately small to preserve a physically driveable surface.
            industrial=square(x,z,547,637,305,143,45)
            industrial=np.maximum(industrial,square(x,z,590,831,273,119,51))
            air=square(x,z,1088,725,257,190,43)
            blit(h,24.+d*.28+e*.10,industrial)
            blit(h,22.+c*.85+d*.29+e*.14,air)
            works=disk(x,z,182,856,181,164,.57)
            blit(h,28.+8*c+4*d+3.7*e+.6*f,works)
            # Glacial bowl, hooked beach, an island on a submerged saddle,
            # and two connected channels draining northeast to southeast.
            p=x+.092*(z-399)
            coast=np.sqrt(((p-1150)/247.)**2+((z-393)/124.)**2)
            coast+=.052*b+.052*c+.021*d+.009*e+.004*f
            coast-=.30*disk(x,z,1260,309,178,132,.12)
            coast-=.22*disk(x,z,1018,388,154,112,.16)
            coast+=.18*disk(x,z,902,464,115,78,.10)
            lagoon=100.*(coast-1.)
            channel=np.abs(x-(1192+(z-514)*1.62+9*c+4*d))-14.-6*b
            channel=np.maximum(channel,np.maximum(421-z,z-674))
            channel2=np.abs(x-(1046+.44*(z-300)+6.*d))-5.-2*c
            channel2=np.maximum(channel2,np.maximum(226-z,z-379))
            lagoon=np.minimum(lagoon,np.minimum(channel,channel2))
            islands=np.minimum(((x-1296-.53*(z-376))/54)**2+((z-376)/27.)**2,
                               ((x-1013)/20.)**2+((z-363)/10.)**2)
            lagoon=np.maximum(lagoon,15.*(1.-islands)+1.8*e+f)
            coastband=smooth(25.,5.,lagoon)
            strand=disk(x,z,945,426,175,114,.47)
            shallows=np.maximum(0.,-lagoon)
            bank=LAKE+np.maximum(0.,lagoon)*(.45-.25*strand)+.14*e+.043*f+.01*g
            bank-=np.minimum(1.251,shallows*(.12-.087*strand))
            bank+=smooth(1.,.04,islands)*15.
            blit(h,bank,coastband)
            # The peatland is just above lake datum. Runnels collect between
            # the hummocks, rather than uniform puddles over a flat brown mat.
            marsh=disk(x,z,1181,177,203,144,.46)
            mire=12.77+1.06*b+.69*c+.46*d+.29*e+.128*f+.058*g+.022*j
            # Open reflective kettle pools with drowned channels winding
            # through the reed beds. A dry spine separates each pair of bays.
            depressions=np.full_like(x,20.)
            for ox,oz,w,l,skew in ((1208,108,27,24,.24),(1256,115,22,10,.74),
                    (1181,169,31,20,-.26),(1153,199,24,16,.22),
                    (1106,205,20,28,.76),(1227,181,31,12,-.94),
                    (1284,145,28,20,.75),(1313,181,18,14,-.38),
                    (1094,242,22,14,-.48),(1175,242,22,14,.60),(1261,222,21,12,.32)):
                depressions=np.minimum(depressions,((x-ox+(z-oz)*skew)/w)**2+((z-oz)/l)**2)
            depressions+=.42*c+.29*d+.17*e+.105*f+.046*g
            mire-=1.73*smooth(1.9,.13,depressions)
            mire+=.19*smooth(.94,1.42,depressions)
            fen=smooth(.08,.84,marsh)*smooth(0.,16.,lagoon)
            fen*=smooth(169.,254.,z+.715*(x-966))*smooth(77.,126.,z+.14*(x-1150))
            blit(h,mire,fen)
            # Lift the outer terrain at the play limit before joining the
            # distant hills. Roads themselves are graded in a second pass.
            h+=smooth(1970.,2041.,np.maximum(abs(u-HALF),abs(v-HALF)))*(27.+13.*b+5.*c)
            rocky=smooth(.48,.97,stress+.13*c+.07*f)
            bed=np.full(h.shape,GRASS,'u1')
            bed[(b+.7*d>.52)&(z<580)]=DEW
            bed[(c+.3*d<-.75)&(z<520)]=LOAM
            bed[(rocky>.42)|(rim>.88)]=GRAVEL
            bed[industrial>.84]=GRAVEL
            bed[works>.30]=GRAVEL
            bed[(works>.43)&(d>.17)]=DIRT
            bed[outer>.45]=SAND
            bed[(outer>.54)&(.32*b+d<-.39)]=BEACH
            bed[(coastband>.53) & (lagoon<15.)]=GRAVEL
            bed[(strand>.18)&(lagoon<17.)]=SAND
            bed[(strand>.18)&(lagoon<3.1+.36*e)]=BEACH
            bed[lagoon<0.]=BEACH
            bed[fen>.31]=DEW
            bed[(fen>.47)&(mire<13.2)]=LOAM
            bed[(fen>.53)&(mire<12.5)]=MUD
            bed[(fen>.55)&(mire<11.94)]=BOG
            body=np.maximum(0.,np.minimum(1.265,LAKE-h))*smooth(2.,0.,lagoon)
            puddles=np.clip(11.98-h,.0,.42)
            puddles*=smooth(.45,.65,fen)
            water=np.maximum(body,puddles)
            wet=(fen>.45)&(puddles>.28)
            h[wet]=np.maximum(h[wet],11.56)
            self.h[dst]=h
            self.base[dst]=bed
            self.under[dst]=bed
            self.water[dst]=np.rint(water*200).astype("u1")
            self.depth[dst]=np.clip(160.+17.*d+21.*e+9.*f+27.*fen-25.*strand,77,244)
            self.albedo[dst]=np.clip(126.+17.*a+14.*b+28.*c+18.*d+13.*e+7.*f+4.*g+2.*j,20,240)
            self.rock[dst]=np.clip(stress*102+51.*crag+outer*74.+rim*59.,0.,254.)
        note("watershed",self.h.min(),self.h.max())

    def contours(self):
        # Integrate grading controls over multiple landscape frequencies.
        # The nearest crossing constrains the scarp gradient for ~120 m,
        # without propagating a paved strip up the side of the hill.
        g=N//4
        grad=np.zeros((g,g),"f")
        mass=np.zeros_like(grad)
        for r in roads.values():
            valid=~r.arch
            u,v=np.rint((r.p[valid]+HALF)/4).astype(int).T
            np.add.at(grad,(v,u),r.y[valid])
            np.add.at(mass,(v,u),1)
        guided=self.h[::4,::4].copy()
        d,ix=ndi.distance_transform_edt(mass==0.,return_indices=True)
        for radius in (135,65,28,12):
            other=ndi.gaussian_filter(mass,radius/4)
            pad=ndi.gaussian_filter(grad,radius/4)/np.maximum(.00001,other)
            weight=smooth(radius*2.35,.0,d*4.)*(.54 if radius>100 else .70)
            blit(guided,pad,weight)
        diff=(self.h[::4,::4]-guided)
        # Exposed limestone and aggregate stay irregular; only the large
        # low-frequency height difference across a road cut is corrected.
        nearest=ndi.gaussian_filter(grad[tuple(ix)]/np.maximum(1,mass[tuple(ix)]),2.85)
        forms=ndi.gaussian_filter(self.h,3.8)
        for k in range(0,N,256):
            row=np.s_[k:k+256,:]
            v,u=np.mgrid[k:k+256,:N].astype("f")
            x,z=.362*(u-HALF)+724,.2715*(v-HALF)+543
            dist=ndi.map_coordinates(d,[v/4,u/4],order=1,mode="nearest")*4.
            target=ndi.map_coordinates(guided,[v/4,u/4],order=3,mode="nearest")
            guide=ndi.map_coordinates(diff,[v/4,u/4],order=1,mode="nearest")
            limit=ndi.map_coordinates(nearest,[v/4,u/4],order=1,mode="nearest")
            # Preserve natural basins and interrupt the spiral of benches
            # with gullies where the river has cut into the original hillside.
            fen=square(x,z,1190,297,344,288,46)*smooth(192.,300.,z+.78*np.clip(x-974,-30.,250.))
            fen*=smooth(70.,121.,z+.15*(x-1150))
            quarry=disk(x,z,300,450,244,155,.53)
            reserved=disk(x,z,404,195,70,43,.19)
            reserved=np.maximum(reserved,square(x,z,1220,569,239,153,86))
            reserved=np.maximum(reserved,fen)
            reserved*=1.-smooth(115.,12.,dist)*smooth(26.,90.,limit)*.97
            reserved=np.maximum(reserved,square(x,z,545,634,300,147,39))
            reserved=np.maximum(reserved,square(x,z,1086,750,223,243,76))
            reserved=np.maximum(reserved,disk(x,z,180,930,181,160,.37))
            natural=self.h[row]
            hill=smooth(500,200,z)
            high=forms[row]
            rough=(natural-high)*(.54+.46*hill)
            ledge=(target+rough)+np.clip(guide,-29.,26.)*smooth(8.,184.,dist)
            ledge+=np.clip(guide,-3.,3.)*smooth(0.,120.,dist)
            rise=dist*(.42+.18*hill)+1.8
            ledge+=.71*(np.clip(ledge,limit-rise,limit+rise)-ledge)*smooth(97.,25.,dist)
            influence=np.maximum(smooth(162.,34.,dist),hill*smooth(276.,80.,dist))
            influence*=1.-reserved
            influence*=1.-quarry*smooth(11.,52.,dist)
            blit(self.h[row],ledge,influence)
        blit(self.h,ndi.gaussian_filter(self.h,.76),self.water==0)
        note("contours")

    def squares(self):
        ordered=sorted(plazas,key=lambda b:-b[1]*b[2])
        for origin,w,d,rot,ground,alt,spread,feather,title in ordered:
            size=int(np.hypot(w*.5,d*.5)+spread+feather+1)
            ux,uz=np.rint(origin).astype(int)+HALF
            window=np.s_[max(0,uz-size):min(N,uz+size),max(0,ux-size):min(N,ux+size)]
            z,x=np.mgrid[window].astype("f")
            x-=origin[0]+HALF
            z-=origin[1]+HALF
            a=x*np.cos(rot)+z*np.sin(rot)
            b=-x*np.sin(rot)+z*np.cos(rot)
            distance=np.maximum(abs(a)-w*.5,abs(b)-d*.5)
            if "pan" in title:
                distance=(np.sqrt((a/(w*.5))**2+(b/(d*.5))**2)-1)*min(w,d)*.5
            edge=smooth(spread,0,distance)
            blit(self.h[window],alt,smooth(feather,.0,distance))
            self.water[window][distance<feather]=0
            self.under[window]=np.where(edge>0,self.base[window],self.under[window])
            self.base[window][edge>0.]=ground
            self.mix[window]=np.where(edge>0,(1.-edge)*255,self.mix[window])
            self.albedo[window]=np.where(edge>0,126.+(self.albedo[window].astype("f")-126)*.36,self.albedo[window])
            self.exposed[window][distance<.3]=1
        for center,radius,width,height in circles:
            side=math.ceil(radius+width+43)
            i,k=np.rint(center+HALF).astype(int)
            rect=np.s_[k-side:k+side,i-side:i+side]
            z,x=np.mgrid[rect].astype("f")
            d=np.hypot(x-center[0]-HALF,z-center[1]-HALF)
            m=d<radius-width*.50
            blit(self.h[rect],height+smooth(radius*.8,0,d),smooth(side,radius,d))
            self.base[rect][m]=GRASS
            self.mix[rect][m]=0
            self.water[rect][d<side]=0
        note("yards",len(plazas))

    @staticmethod
    def sweep(r,buffer):
        # Build narrow, non-overlapping strips of point queries. The closest
        # segment supplies distance, longitudinal station and interpolated grade.
        rad=int(buffer+r.width*.5+2.)
        p=r.p+HALF
        stride=96
        bins=set()
        for v in p[::6]:
            lo=(v-(rad+16.))//stride
            hi=(v+(rad+16.))//stride
            for z in range(max(int(lo[1]),0),min(int(hi[1])+1,N//stride+1)):
                for x in range(max(int(lo[0]),0),min(int(hi[0])+1,N//stride+1)):
                    bins.add((x*stride,z*stride))
        offset=np.mgrid[0:stride,0:stride].reshape(2,-1)[::-1].T
        tree=cKDTree(p)
        groups=list(sorted(bins))
        for k in range(0,len(groups),60):
            q=(np.array(groups[k:k+60])[:,None,:]+offset[None,:,:]).reshape(-1,2)
            dist,idx=tree.query(q,distance_upper_bound=rad)
            keep=(dist<rad)&(q[:,0]<N)&(q[:,1]<N)
            q=q[keep]
            j=idx[keep]
            if not len(j):continue
            to=q-p[j]
            signed=np.einsum("ij,ij->i",to,r.side[j])
            advance=np.einsum("ij,ij->i",to,r.fwd[j])
            sta=advance+r.s[j]
            d=np.where((sta<0)|(sta>r.length),dist[keep],abs(signed))
            rise=np.clip(sta,0,r.length)-r.s[j]
            y=r.y[j]+r.grade[j]*rise+r.cam[j]*signed
            yield (q[:,1],q[:,0]),d-r.width*.5,signed,np.clip(sta,0,r.length),y,j

    def pave(self):
        s=(N,N)
        total=np.zeros(s,'f')
        weight=np.zeros(s,'f')
        grade=np.zeros(s,'f')
        roads_near=np.zeros(s,'u1')
        best=np.full(s,-1000.,'f')
        # Compute crossroad grades simultaneously. A slip bridge never
        # flattens the alignments or the valley floor that run underneath.
        for r in roads.values():
            span=r.s[r.arch]
            trail=r.kind=="trail"
            hard=r.mat<=CONCRETE
            extra=50 if r.kind in ("country","dual","alpine","link") else 24
            if r.key=="pass":extra=31
            if r.key in ("shelf","sand-chute"):extra=14
            for ix,d,offset,sta,y,idx in self.sweep(r,extra):
                shoulder=d-r.verge
                coating=smooth(2.1 if trail else 1.05,-.35,d)
                w=smooth(extra,0.,shoulder)
                joint=smooth(11. if hard else 7.,-.5,d)
                if span.size:
                    t=np.minimum(sta-span[0],span[-1]-sta)
                    # Partially excavate the ends, then let the deck take
                    # over. A separate layer carries bridge contact queries.
                    foot=smooth(-4.,11.,t)
                    vault=smooth(-1.,46.,t)
                    if r.key!="trumpet":
                        lower=smooth(r.width+17.,1.,d)
                        mask=foot*lower
                        below=np.minimum(self.h[ix],y-1.6-9.*vault)
                        self.h[ix]+=mask*(below-self.h[ix])
                    fold=1.-smooth(5.,21.,t)
                    w*=fold
                    joint*=fold
                    coating*=fold
                # A measurable surface profile, including slight crown,
                # crossfall and drainage. Exposed roots have their own survey.
                if hard:
                    y+=np.maximum(0.,1.-(offset/(r.width*.5))**2)*(.012 if r.kind!="runway" else .004)
                else:
                    deflect=np.sin(.21*sta)+.71*np.cos(.46*sta+.13*offset)
                    y+=deflect*(.024+.031*(r.mat in (LOAM,MUD,BOG)))*coating
                    if r.mat==LOAM:
                        # Irregular washouts on the wet trails, independent of tree roots.
                        course=.34*sta+.7*np.sin(.087*sta+.413*offset)+.117*offset
                        y-=.035*np.maximum(0.,np.sin(course)*np.cos(.237*sta+.8+.286*offset))**4*coating
                    if r.mat in (MUD,BOG):y-=.061*(np.maximum(0.,np.cos((abs(offset)-.83)*3.6))**5)
                    if r.mat==SAND:y+=.028*np.sin(.93*sta+.42*offset)*coating
                if r.key=="jump":
                    # Parabolic kicker with a long, feathered back slope.
                    takeoff=r.s[r.closest(224,892)]
                    jump=smooth(-23.,0.,sta-takeoff)*(1.-smooth(0.,9.,sta-takeoff))
                    y+=2.38*jump*smooth(8.,4.,abs(offset))
                strength=w*.008+joint
                strength*=1. if hard else .72
                roads_near[ix]+=(joint>.07).astype("u1")
                total[ix]+=strength*y
                weight[ix]+=strength
                grade[ix]=np.maximum(grade[ix],w)
                rank=np.minimum(.5,-d)*.33+coating*4+int(hard)*1.13
                needs=(rank>best[ix]) & (d<r.verge+2.) & (w>.92)
                if not needs.any():continue
                q=tuple(a[needs] for a in ix)
                best[q]=rank[needs]
                band=coating[needs]
                inside=band>0
                soil=self.base[q]
                verge=smooth(2.,0.,shoulder[needs])
                substrate=np.where(soil==DEW,LOAM,DIRT) if trail else np.where(r.kind in ("drift","taxi","runway"),GRASS,GRAVEL)
                bed=np.where(inside,r.mat,substrate)
                if r.wet.any():bed=np.where(inside&r.wet[idx[needs]],WET,bed)
                prior=np.where(inside,substrate,soil)
                self.base[q]=bed
                self.under[q]=prior
                self.mix[q]=np.rint((1.-np.where(inside,band,verge))*255)
                self.water[q]=0
                self.exposed[q]=np.maximum(self.exposed[q],np.where(inside,3,2))
                self.edges[q]=np.clip(128+17*d[needs],1,255)
                if hard:
                    # Darker rolling paths separated by unworn binder. Merely
                    # a low frequency colour change; rubber marks are dynamic.
                    lane=r.width/(4 if r.kind=="dual" else 2)
                    u=abs(offset[needs])
                    worn=np.exp(-((abs(u%lane-lane*.5)-.86)/.73)**2)
                    self.albedo[q]=np.clip(126.+(self.albedo[q].astype(float)-126.)*.49-worn*26.,18.,232.)
                elif r.mat in (MUD,BOG,LOAM):
                    # Rutted alluvial tracks. Pools along the lower stretches
                    # expose their most hazardous parts with a darker edge.
                    xz_m=sta[needs]
                    mud=r.mat in (MUD,BOG)
                    rain=(np.sin(xz_m*.081+.13*offset[needs])+.44*np.cos(xz_m*.27+offset[needs]*.36))
                    self.water[q]=np.minimum(58,np.maximum(0.,rain-(.43 if mud else 1.14))*band*(24. if mud else 12.))
                    self.depth[q]=np.clip(158.+31*np.sin(xz_m*.046)+19.*rain,90,221)
        np.divide(total,weight,out=total,where=weight>0.)
        blit(self.h,total,grade)
        # Smooth overlapping grades without drawing the adjacent rock walls
        # into the running line (normalised weights only over transport bed).
        w=weight.clip(0,1)
        heights=ndi.gaussian_filter(total*w,1.43)
        heights/=np.maximum(.00001,ndi.gaussian_filter(w,1.43))
        use=(self.base<=CONCRETE)&(self.exposed>=3)
        self.h[use]=heights[use]
        del heights
        # Smooth the vertical curves around forks over the shared bed. Do not
        # convolve a cut or a cliff into the roadway. The jump and single-lane
        # off-road ripples are outside the blend.
        joint=smooth(.001,.08,ndi.gaussian_filter((roads_near>=2).astype("f"),10))
        w=weight.clip(0,1)**2
        for radius in (8.,5.):
            deck=ndi.gaussian_filter(self.h*w,radius)
            deck/=np.maximum(.00001,ndi.gaussian_filter(w,radius))
            blit(self.h,deck,grade*joint*.92)
        del deck, joint
        # Smooth the softer margins of junctions and suppress sub-metre
        # cracks in the macro-heightfield. The 10 cm mutable layer follows.
        sm=ndi.gaussian_filter(self.h,.72)
        blit(self.h,sm,smooth(.08,.98,grade))
        self.spurs()
        self.outcrops()
        # A puddle cannot be pulled up the embankment with the raised road.
        # Trim water outside the original hydrological datum after grading.
        standing=(self.water>0)&(self.exposed<2)
        ceiling=np.where(self.base[standing]==BEACH,LAKE,11.98)
        self.water[standing]=np.clip(np.rint((ceiling-self.h[standing])*200),0,self.water[standing])
        note("graded lengths",int(sum(r.length for r in roads.values())))

    def spurs(self):
        # Compacted lay-bys at the mine, the forest entrance and the bog.
        for marker in sites:
            if marker["id"] not in ("fen","grove","pit","works"):continue
            u,heading,v=marker["at"]
            origin=np.rint([u+HALF,v+HALF]).astype(int)
            x,z=origin
            ix=np.s_[z-18:z+19,x-18:x+19]
            b,a=np.mgrid[-18:19,-18:19].astype("f")
            r=np.hypot((a*np.cos(heading)+b*np.sin(heading)),(b*np.cos(heading)-a*np.sin(heading))*.67)
            clean=r<8.5
            self.base[ix][clean]=GRAVEL
            self.mix[ix][clean]=0
            self.depth[ix][clean]=94
            self.exposed[ix][clean]=3
            self.water[ix][clean]=0
            blit(self.h[ix],ndi.gaussian_filter(self.h[ix],1.2),smooth(7.,3.,r))
        # Smooth transverse grade transitions where the sand shortcut crosses
        # the long switchback. Retain the loose layer, not a series of steps.
        chute=roads["sand-chute"]
        for ix,d,offset,sta,y,idx in self.sweep(chute,8.):
            self.h[ix]+=(y-self.h[ix])*smooth(2.,-3.,d)*.94

    def outcrops(self):
        # The crown is a separate collision/visual layer. Bring the natural
        # massif up either side, with a different profile on the valley side.
        # A joint can run across the cut but must not repeat with distance
        # from the engineered centreline. Use correlated strata in world XZ.
        vein=np.random.default_rng(4621).standard_normal((120,100))
        for r in roads.values():
            if not r.hole.any():continue
            span=r.s[r.hole]
            for ix,d,offset,sta,y,idx in self.sweep(r,127.):
                near=np.minimum(sta-span[0],span[-1]-sta)
                v,u=ix
                def seam(a,b):
                    return ndi.map_coordinates(vein,[(u+.46*v)/a,(v-.32*u)/b],mode='grid-wrap',order=3)
                x=.92*seam(19.,22.)+.43*seam(9.4,15.)
                x=np.clip(x,-1.7,1.7)
                inner=smooth(.6,9.,d)
                profile=smooth(123.+17.*x+11.*np.sign(offset),17.,d)
                rise=smooth(-4.-.24*d,35.-.21*d,near)*profile*inner
                fracture=1.46*(.7-np.abs(seam(6.7,8.4)))+.65*seam(3.21,4.72)
                rock=21.+3.7*x+fracture+self.albedo[ix].astype('f')*.043
                h=np.maximum(.0,y+rock-self.h[ix])
                keep=(self.exposed[ix]==0)&(self.water[ix]==0)
                self.h[ix]+=rise*h*keep
                wall=keep&(rise>.12)&(d<36.)
                q=tuple(a[wall] for a in ix)
                self.base[q]=GRAVEL
                self.mix[q]=0
                self.rock[q]=174

    def shore(self):
        # The lake, its continuous beaches and the two rocky wooded islands
        # share a fixed datum. Reconnect water to road shoulders after grading;
        # the mire's kettle ponds drain to their own separate level.
        region=np.s_[500:2640,2380:4076]
        v,u=np.mgrid[region].astype('f')
        x,z=.362*(u-HALF)+724,.2715*(v-HALF)+543
        h=self.h[region]
        out=self.exposed[region]
        grit=(self.albedo[region].astype('f')-128.)/33.
        # A tilted string of gneiss islets, rock ribs and coves. Re-form the
        # channel floor as well as the visible crown so the waterline can run
        # through a saddle. The very shallow western beach and the bridges
        # retain their surveyed gradients.
        import cv2
        rng=np.random.default_rng(952149)
        def noise(step):
            n,m=h.shape
            cells=rng.standard_normal((n//step+1,m//step+1),dtype='f')
            return cv2.resize(cells,(m,n),interpolation=cv2.INTER_CUBIC)
        major,crack,vein,pebble=[noise(i) for i in (68,28,12,4)]
        relief=1.77*major+1.18*crack+.59*vein+.18*pebble
        reach=np.minimum(np.hypot((x-1295)/79.,(z-372)/51.),
                         np.hypot((x-1013)/38.,(z-361)/23.))
        ledge=np.full_like(h,LAKE-2.)
        for cx,cz,width,length,tilt,rise in [
                (1296,374,48,21,.74,19.),(1299,353,29,12,1.,11.),
                (1270,382,32,14,.62,14.),(1321,386,16,11,1.,9.),
                (1245,373,13,6,-.72,5.),(1302,398,7,3,1.22,2.4),
                (1014,360,13,8,-.81,6.),(1003,363,6,3,-.48,2.7),
                (1033,351,7,4,.93,6.),(1019,374,3,2,1.75,2.)]:
            xx=(x-cx-(z-cz)*tilt+1.97*crack+.51*vein)/width
            zz=(z-cz+.96*major+.43*pebble)/length
            wide=.23*np.abs(xx)+.87*np.hypot(xx,zz)
            spine=rise*(1.-wide)+relief+.54*grit
            ledge=np.maximum(ledge,LAKE+spine)
        # Keep low islets from growing in the runoff channel or straight
        # through the road that skirts the eastern shore.
        free=(out==0)&(self.base[region]>CONCRETE)
        influence=smooth(1.02,.71,reach)*free
        blit(h,np.maximum(ledge,LAKE-1.265),influence)
        k=(influence>.36)
        self.base[region][k]=np.where(h[k]<10.15,BEACH,np.where(major[k]>.46,GRASS,GRAVEL))
        self.mix[region][k]=0
        self.water[region][k&(h>=LAKE)]=0
        self.rock[region][k]=184
        # Outcrops spalling into the water north and south of the basin, and a
        # spit separating the mouth of the inlet from the upper marsh.
        inlet=smooth(1020.,1155.,x)*smooth(1372.,1300.,x)
        north=smooth(337.,311.,z)*smooth(281.,303.,z)
        south=smooth(465.,511.,z)*smooth(507.,472.,z)
        low=smooth(19.,11.,h)*smooth(252.,305.,z)
        buffer=cv2.distanceTransform(free.astype('u1'),cv2.DIST_L2,5)
        coast=inlet*(north+south)*smooth(5.,29.,buffer)*low
        rough=2.91*major+1.24*crack+.78*vein+.355*pebble
        h+=rough*coast
        h[coast>.0]=np.maximum(LAKE-1.265,h[coast>.0])
        high=(coast>.02)&(h>=LAKE)
        self.water[region][high]=0
        self.base[region][high]=np.where(h[high]<10.71,BEACH,GRAVEL)
        self.mix[region][high]=0
        self.rock[region][high]=164
        pool=ndi.maximum_filter(self.water[region],size=59)
        coast=((pool>9)|k|(coast>0.))&(z>289)&(h<LAKE)&(self.base[region]>CONCRETE)
        h[coast]=np.maximum(h[coast],LAKE-1.265)
        self.water[region][coast]=np.rint((LAKE-h[coast])*200)
        # An intermittent high-water line on the exposed sand.
        strip=(h<10.36)&(h>=LAKE)&(pool>3)&(self.base[region]==SAND)
        self.base[region][strip]=BEACH
        self.depth[region][strip]=123

    def margins(self):
        # Unmanaged areas between excavations, yards, forest and the circuit.
        # All new berms and spoil piles enter the driving grid. The original
        # graded width and adjacent manoeuvring room are protected explicitly.
        import cv2
        rng=np.random.default_rng(349962)
        terrain=(self.exposed==0)&(self.water==0)&(self.base>CONCRETE)
        buffer=cv2.distanceTransform(terrain.astype('u1'),cv2.DIST_L2,5)
        def band(w,d):
            data=rng.standard_normal((d,w),dtype='f')
            return cv2.resize(data,(N,N),interpolation=cv2.INTER_CUBIC)
        grove=band(38,51)
        shrubs=band(141,173)
        dry=band(523,691)
        cut=np.zeros_like(self.h)
        for k in range(0,N,256):
            row=np.s_[k:k+256,:]
            v,u=np.mgrid[k:k+256,:N].astype("f")
            x,z=.362*(u-HALF)+724,.2715*(v-HALF)+543
            mantle=.64*grove[row]+.48*shrubs[row]+.31*dry[row]
            green=terrain[row] & (buffer[row]>2.5)
            quarry=np.hypot((x-306+.12*(z-437))/231.,(z-441)/128.)
            face=(quarry>.86-.137*mantle-.04*shrubs[row]) & (quarry<1.38)
            grass=face&((self.base[row]==SAND)|(self.base[row]==BEACH))&green
            self.base[row][grass]=np.where(mantle[grass]>.02,GRASS,GRAVEL)
            ridge=np.hypot((x-371.)/358.,(z-152.)/203.)
            ledge=(ridge<1.4)&(self.base[row]==GRAVEL)&green
            turf=ledge&(mantle+.011*(297.-self.h[row])>.21)
            self.base[row][turf]=GRASS
            park=square(x,z,560.,855.,295.,93.,32.)
            yard=square(x,z,542.,648.,302.,151.,62.)
            shoulders=(buffer[row]<23.+8.*grove[row])&(buffer[row]>3.3)
            block=(yard>.25)&(mantle>.649)&(shoulders|(grove[row]>.94))
            lush=(park>.4)&((mantle>-.21)|(buffer[row]>25.))
            grass=(lush|block)&green&(self.base[row]==GRAVEL)
            self.base[row][grass]=GRASS
            transition=(grass|face|ledge)&green
            self.under[row][transition]=self.base[row][transition]
            self.mix[row][transition]=0
            # Shallow hollows and soil between the peripheral cliffs break
            # the continuous strip of grey left by a uniformly rocky rim.
            sheltered=green&(self.base[row]==GRAVEL)&(self.h[row]<267.)&(buffer[row]>5.)
            rim=smooth(1510.,1975.,np.maximum(np.abs(v-HALF),np.abs(u-HALF)))
            turf=sheltered&(rim>.17)&(.53*grove[row]+.24*dry[row]-.22*shrubs[row]>1.05-rim*1.36)
            self.base[row][turf]=GRASS
            self.mix[row][turf]=0
            border=np.maximum(np.abs(v-HALF),np.abs(u-HALF))
            outcrop=smooth(1720.,2026.,border)*smooth(8.,79.,buffer[row])
            self.h[row]+=outcrop*np.clip(.61+grove[row]*.56+.31*shrubs[row]+.097*dry[row],-.07,1.3)*41.
            self.albedo[row]=np.clip(self.albedo[row].astype('f')+12.*mantle*green+7.*shrubs[row]*outcrop,11.,246.)
        spoil=[(198.,419.,38,8.),(216.,420.,35,10.),(213.,427.,24,7.),
               (311.,450.,29,7.6),(320.,441.,46,11.),(211.,487.,51,12.),
               (146.,809.,14,4.2),(236.,891.,28,6.8),(197.,883.,19,5.6),
               (125.,755.,25,6.8),(290.,481.,18,5.),(327.,461.,32,8.)]
        for x,z,r,h in spoil:
            cx,cz=np.rint(xz((x,z))+HALF).astype(int)
            row=np.s_[cz-r-2:cz+r+3,cx-r-2:cx+r+3]
            v,u=np.mgrid[-r-2:r+3,-r-2:r+3]
            slope=h/max(r,1.)
            distance=np.hypot(u+.79*shrubs[row],v*.95-u*.25+.36*dry[row])
            profile=np.minimum(np.maximum(0.,h-distance*slope),h*.93)
            height=np.minimum(profile,buffer[row]*.269)
            cut[row]=np.maximum(cut[row],height*smooth(1.7,7.3,buffer[row]))
        self.h+=ndi.gaussian_filter(cut,1.6)*smooth(1.,4.,buffer)
        note("reclaimed fringes and aggregate heaps",cut.max())

    def fracture(self):
        # Exposed rock inherits a sheared joint field. Benches under 15 degrees,
        # road cuts, creek edges and man-made pads retain their designed grade.
        # These heights are part of the driving surface, not shader displacement.
        import cv2
        rng=np.random.default_rng(69234)
        keep=((self.exposed==0)&(self.water==0)&(self.base>CONCRETE)).astype('u1')
        buffer=cv2.distanceTransform(keep,cv2.DIST_L2,5)
        strength=smooth(.214,.682,np.hypot(*np.gradient(ndi.gaussian_filter(self.h,2.4))))
        strength*=smooth(3.9,14.4,buffer)
        def band(w,d):
            data=rng.standard_normal((d,w),dtype='f')
            return cv2.resize(data,(N,N),interpolation=cv2.INTER_CUBIC)
        major=band(87,58)
        angle=band(281,153)
        fractures=band(911,524)
        faults=band(1651,1020)
        # A slope normal to the road is not necessarily a rock wall. Account
        # for the larger landform and for runnels over several octaves. Shift
        # the grain along the dip of a local joint, rather than a sine train
        # tied to sea level (which makes a striped hill every six metres).
        for k in range(0,N,256):
            row=np.s_[k:k+256,:]
            v,u=np.mgrid[k:k+256,:N].astype("f")
            x,z=.362*(u-HALF)+724,.2715*(v-HALF)+543
            h=self.h[row]
            pit=disk(x,z,293,442,267,166,.395)
            axis=h*.46+major[row]*1.17+.73*angle[row]+.247*fractures[row]
            def joint(bank,xs,zs):
                return cv2.remap(bank,u+axis*xs,v+axis*zs,cv2.INTER_LINEAR,
                                 borderMode=cv2.BORDER_REFLECT_101)
            fold=joint(major,-.51,1.31)
            scree=joint(angle,-.76,1.62)
            angle2=joint(angle,1.51,.03)
            fine=joint(fractures,.37,1.51)
            dip=joint(fractures,-.16,-1.47)
            fracture=np.abs(.64*scree+.39*angle[row]+.236*dip+.089*faults[row])
            bed=smooth(-.23,.27,angle2+.41*fine+.26*fold)
            scarp=smooth(1.45,.29,fracture)+.45*bed
            draw=np.abs(.63*angle2+.18*fine+.348*angle[row]+.116*fractures[row])
            vane=1.-smooth(.01,.149,draw)
            crack=.63*fold+1.33*(scarp-.94)-.73*draw+.31*angle2+.21*fine
            spur=.52+.67*smooth(129.,353.,h)+pit*.21
            movement=(.117*faults[row]+.16*fractures[row]+1.37*crack-.36*vane)*spur
            h+=strength[row]*movement
            grit=(23.*crack+12.*major[row]-18.*vane)*strength[row]
            self.albedo[row]=np.clip(self.albedo[row].astype('f')+grit,2,254).astype('u1')
        note("jointed beds")

    def batter(self):
        # Catch a tunnel spoil fan crossing an adjacent hairpin. A binary
        # road mask alone creates a vertical cut (sometimes tens of metres
        # in one cell). Constrain both sides of the discontinuity using
        # the cut and fill envelopes. The graded bed remains authoritative.
        ground=self.h
        y,x=np.gradient(ground)
        jump=(np.maximum(abs(x),abs(y))>1.41).astype('u1')
        import cv2
        margin=cv2.distanceTransform((1-jump),cv2.DIST_L2,5)
        backfill=smooth(46.,8.,margin)*(self.exposed==0)*(self.water==0)
        # Diagonal travel permitted. An overhanging tunnel has separate
        # intrados geometry; only its natural shoulders meet this limiter.
        def envelope(field,stiffness):
            for side in [field,field.T]:
                for strip in [side,side[::-1]]:
                    for j in range(1,len(strip)):
                        np.minimum(strip[j],strip[j-1]+stiffness,out=strip[j])
            return field
        ceiling=envelope(np.where(self.exposed>0,ground,1.e5).astype('f'),1.47)
        floor=-envelope(np.where(self.exposed>0,-ground,1.e5).astype('f'),1.47)
        cut=envelope(np.minimum(ground,ceiling),1.782)
        # At the saddle above the eastern portal the two road elevations
        # leave just 39 m to climb 76 m. Split the earthwork between the
        # two sides instead of putting the entire residual on a single cell.
        low=np.minimum(ceiling,floor)
        np.maximum(cut,low+.5*np.maximum(0.,floor-ceiling),out=cut)
        hard_cap=envelope(np.where(self.exposed>0,ground,1.e5).astype('f'),1.98)
        hard_base=-envelope(np.where(self.exposed>0,-ground,1.e5).astype('f'),1.98)
        np.clip(cut,hard_base,hard_cap,out=cut)
        blit(ground,cut,backfill)
        # Smooth stair-stepping only where a face is too abrupt. Preserve
        # rock ledges and vehicle-scale texture elsewhere.
        for _ in range(2):
            relief=np.hypot(*np.gradient(ground))
            erode=backfill*smooth(.91,2.,relief)
            blit(ground,ndi.gaussian_filter(ground,.93),.86*erode)
        blit(ground,np.clip(ground,hard_base,hard_cap),backfill)
        note("bench widening",round(float(np.max(np.hypot(*np.gradient(ground)))),2))

    def abutments(self):
        # The structural profile (with camber) is the upper contact plane.
        # A nearby hairpin or a later rock pass must never raise the earth
        # through it. Regrade both approaches, retaining the river and the
        # crossed surface below longer spans. Two centimetres of separation
        # at a joint prevent coincident triangles under the asphalt finish.
        for r in roads.values():
            span=r.s[r.arch]
            if not len(span):continue
            for ix,d,offset,sta,y,idx in self.sweep(r,11.):
                t=np.minimum(sta-span[0],span[-1]-sta)
                change=(t>-16.)&(d<10.)
                if not change.any():continue
                q=tuple(a[change] for a in ix)
                width=smooth(9.2,1.94,d[change])
                t=t[change]
                depth=.024+1.23*smooth(1.7,16.,t)
                bed=self.h[q]
                ceiling=y[change]-depth
                # Match the abutment across the full width, with a fillet
                # onto the previous grade at the approach and the shoulders.
                rise=smooth(-15.,-2.,t)
                tie=smooth(5.1,1.75,t)
                target=np.minimum(bed,ceiling)+np.maximum(.0,ceiling-bed)*tie
                self.h[q]+=width*rise*(target-bed)

    def optics(self):
        # Albedo and wetness start from the physical IDs (sRGB bytes).
        # Rock exposure, hydraulic weathering and terrain occlusion are then
        # baked at one metre, before the tiled near-field material response.
        tone=np.array([[69,72,76,3],[56,60,66,210],[139,138,130,13],[140,127,108,32],
            [144,110,76,30],[99,75,47,146],[107,120,56,74],[75,90,45,186],
            [175,144,102,112],[205,166,110,21],[100,69,46,207],[77,58,43,245]],'f')
        shade=np.array([[255*(i<=CONCRETE),255*(i in [BEACH,SAND]),255*(i in [MUD,BOG,LOAM]),0] for i in range(len(tone))],'f')
        colour=np.empty((N,N,4),'u1')
        cover=np.empty_like(colour)
        # Terrain shadows from a south-easterly setting sun. The same light
        # direction illuminates cars and casts the dynamic close shadows.
        h=self.h[::2,::2]
        dim=len(h)
        row,col=np.mgrid[:dim,:dim]
        horizon=np.zeros_like(h)
        for radius in np.geomspace(3,1210,38):
            z=np.minimum(dim-1,row+round(.682*radius*.5))
            x=np.minimum(dim-1,col+round(.731*radius*.5))
            horizon=np.maximum(horizon,(h[z,x]-h)/radius)
        shadow=ndi.zoom(smooth(.318,.407,horizon),2.,order=1)
        slope=np.hypot(*np.gradient(self.h))
        occlusion=smooth(-.2,3.16,ndi.gaussian_filter(self.h,9.5)-self.h)
        # Steep, undisturbed scarps expose bedrock. Avoid assigning the
        # high-friction mineral material to a flat but loose sand run.
        ridge=np.hypot(*np.gradient(ndi.gaussian_filter(self.h,3.8)))
        grade=.67*ridge+.33*slope
        bare=(self.exposed==0)&(grade>.39)&(self.water==0)&(self.base!=SAND)
        use=bare&(self.base!=GRAVEL)
        paint(use,GRAVEL,smooth(.39,.66,grade[use]),self.base,self.under,self.mix)
        for start in range(0,N,256):
            q=np.s_[start:start+256,:]
            v,w=self.base[q],self.under[q]
            s=self.mix[q].astype('f')[:,:,None]/255.
            hard=(v<=CONCRETE)
            a=tone[v]*(1.-s)+tone[w]*s
            m=shade[v]*(1.-s)+shade[w]*s
            pal=self.albedo[q].astype('f')-126.
            fine=np.where(hard,.00168,.00393).astype('f')
            a[:,:,:3]*=(1.+fine*pal)[:,:,None]
            bedrock=np.clip((self.rock[q]/192.)+smooth(.20,.94,slope[q]),0.,1.)
            rock_tint=np.clip(bedrock*1.03*(v==GRAVEL)*(1.-s[:,:,0])*(self.exposed[q]<2),0.,1.)
            # slate, seams of ochre and small limestone bands
            v0,u0=np.mgrid[start:start+256,:N].astype('f')
            pit=disk(.362*(u0-HALF)+724,.2715*(v0-HALF)+543,296,440,267,164,.39)
            joint=np.abs(pal*.021-occlusion[q]+ridge[q]-.56*slope[q])
            cuts=smooth(.163,.029,joint)*.116-smooth(.62,1.96,joint)*.07
            ledge=(1.+cuts+pal*.00532)[:,:,None]*(np.array([100.,97.,91.],dtype='f')+pit[:,:,None]*np.array([68.,37.,11.],dtype='f'))
            for i in range(3):blit(a[:,:,i],ledge[:,:,i],rock_tint)
            snowfall=smooth(406.,526.,self.h[q]+pal*.71)*smooth(.91,.17,slope[q])
            for i,c in enumerate([174.,181.,193.]):blit(a[:,:,i],c,snowfall)
            turf=(v==GRASS)|(v==DEW)
            a[:,:,0]+=turf*(pal*.348-5.)
            a[:,:,1]+=turf*(pal*.211-8.)
            a[:,:,2]+=turf*(np.abs(pal)*.077-8.)
            # Windthrow and scrub on the exposed north face. Vary coverage
            # independently of the steep rock. Also break up broad plain soil.
            mantle=(v==GRAVEL)&(self.exposed[q]==0)&(self.rock[q]<169)&(self.h[q]>100.)
            scrub=smooth(.69,.17,grade[q])*mantle*smooth(10.,-26.,pal)*smooth(372.,275.,self.h[q])
            for i,c in enumerate([86.,99.,53.]):blit(a[:,:,i],c+pal*.25,scrub)
            # Concave rock faces see less of the sky than exposed ridges.
            a[:,:,:3]*=(1.-.24*occlusion[q])[:,:,None]
            margin=smooth(1.,76.,self.edges[q].astype('f'))*(1-smooth(88.,165.,self.edges[q].astype('f')))
            a[:,:,:3]*=((1.-.33*shadow[q])*(1.-margin*.097))[:,:,None]
            a[:,:,3]+=np.clip((self.depth[q].astype('f')-160.)*.28,-18.,21.)
            a[:,:,3]=np.maximum(a[:,:,3],smooth(0.,6.,self.water[q])*240.)
            m[:,:,3]=self.water[q]
            colour[q]=np.clip(a,0,255).astype('u1')
            cover[q]=m.astype('u1')
        return colour,cover


    def lanes(self):
        # Old haulage and logging grooves belong to the initial survey.
        # Scene and handling use the same height, remoulded depth and puddle
        # level. Persist lateral coordinates for near-field wear, not for
        # driving logic. Live tyre cuts are resolved separately at 10 cm.
        lateral=np.zeros((N,N),"f")
        traffic=np.zeros_like(lateral)
        rank=np.full_like(lateral,-1.e3)
        for r in roads.values():
            if r.kind!="trail" or r.key=="jump":continue
            for ix,d,offset,s,y,_ in self.sweep(r,1.):
                haul=r.width>10.9
                narrow=r.width<7.
                turn=.344*np.sin(s*.0517)+.143*np.cos(s*.172)+.279*np.cos(s*.011)
                track=offset-turn*(.53 if narrow else 1.)
                if haul:
                    half=2.4+.284*np.cos(s*.045)
                    track-=np.sign(track)*half
                worn=smooth(2.84,1.46,abs(track))
                if haul:worn*=smooth(.08,.98,abs(offset-turn))
                approach=smooth(.6,9.,np.minimum(s,r.length-s))
                route=smooth(.0,-1.,d)*(self.exposed[ix]==3)*(self.base[ix]>CONCRETE)
                section=route*approach*worn
                proximity=route*2.+approach-abs(track)
                blend=.794+.23*np.cos(.034*s+1.14*np.sin(s*.014))+.116*np.sin(s*.37+.46)
                strength=.73 if narrow else .65 if r.mat in (SAND,BEACH) else 1.
                under=proximity>rank[ix]
                q=tuple(k[under] for k in ix)
                rank[q]=proximity[under]
                lateral[q]=track[under]
                traffic[q]=np.clip(section*blend*strength,0.,1.)[under]
        del rank
        active=traffic>.0
        wet=self.base[active]
        width=np.where(wet==GRAVEL,.767,np.where(wet>=MUD,.587,.629))
        t=abs(lateral[active])
        k=traffic[active]
        accent=np.exp(-((t-.882)/width)**2)
        swing=k*(accent-.31*np.exp(-((t-1.837)/.47)**2)-.08)
        deposit=np.select([wet==GRAVEL,wet==DIRT,wet==LOAM,wet==SAND,wet>=MUD],
                          [.019,.031,.053,.041,.067],default=.017)
        cut=swing*deposit
        self.h[active]-=cut
        # A compacted lane gives some support unless inundated. Avoid
        # inventing standing water on dry parts of the survey.
        flood=self.water[active]
        self.depth[active]=np.clip(self.depth[active]*(1.-.078*swing),65,246)
        self.water[active]=np.where(flood>0,np.clip(flood+np.rint(cut*200),0,255),0)
        lateral[ndi.maximum_filter(traffic,3)==0.]=0.
        emit("ribbon",np.stack([np.rint(np.clip(128+lateral*32.,0.,255.)),
             np.rint(traffic*255.)],axis=0).astype("u1"))

    def save(self, level=10):
        DEST.mkdir(parents=True,exist_ok=True)
        self.shore()
        self.margins()
        self.fracture()
        self.batter()
        self.abutments()
        self.lanes()
        colour,cover=self.optics()
        info=survey()
        # Smooth centimetric grade with ±1 mm precision. Store the exact same
        # floating point samples for physics and for bilinear GPU height fetch.
        alt=(np.rint(self.h*512.)/512.).astype("<f4")
        assert np.isfinite(alt).all()
        soil=np.stack([self.base+(self.under<<4),self.mix,self.water,self.depth],-1)
        for key,data in [("altitude",alt),("soil",soil),("ground",colour),("weights",cover)]:
            emit(key,data,level)
        wet_area(cover)
        (GAME/"data/blackstone.json").write_text(json.dumps(info,ensure_ascii=False,separators=(',',':'))+"\n",encoding='utf-8',newline='\n')


def wet_area(cover):
    # Prefix sums over wet 8 m squares let the water clipmap reject a dry
    # square annulus with two four-corner tests. Include tiny puddles.
    n=N//8
    mask=cover[:,:,3].reshape(n,8,n,8).max((1,3))>0
    integral=np.pad(mask.astype("i4").cumsum(0).cumsum(1),((1,0),(1,0)))
    emit("inlets",integral.astype("<i4"))


def emit(name,data,level=9):
    raw=data.tobytes()
    compressed=zstd.ZstdCompressor(level=level,write_checksum=True).compress(raw)
    (DEST/(name+".bsv")).write_bytes(compressed)
    note(name,len(compressed)/1000000)


def survey():
    data=dict(size=N,spacing=1.0,launch=sites,points=places,
              labels=[[k,*np.round(xz([x,z]),2),label,np.round(xz(districts[k]),2).flatten().tolist()] for k,x,z,label in zones],
              roads=[],decks=[],tunnels=[])
    for r in (*roads.values(),*aprons.values()):
        idx=np.unique(np.r_[0:len(r.s):4,len(r.s)-1])
        line=np.round(r.p[idx],2)
        data["roads"].append(dict(id=r.key,kind=r.kind,bed=r.mat,width=r.width,length=round(r.length,2),
                            visible=r.listed,points=line.ravel().tolist()))
        for key,sel in (("tunnels",r.hole),("decks",r.arch)):
            if not np.any(sel):continue
            bank=np.stack([r.p[:,0],r.y,r.p[:,1],r.cam],axis=-1)
            data[key].append(dict(id=r.key,width=r.width,guide=bank[sel].round(5).ravel().tolist()))
    return data


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--level",type=int,default=10)
    parser.add_argument("--cache",type=Path)
    args=parser.parse_args()
    f=Field()
    f.mountains()
    f.contours()
    f.squares()
    f.pave()
    if args.cache:np.savez(args.cache,**vars(f))
    f.save(args.level)


if __name__=="__main__":
    main()
