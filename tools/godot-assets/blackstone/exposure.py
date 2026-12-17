"""Directional wear and light transport for the Blackstone surface.

Reproducible at build time. Traffic lays ribbons tagged with wheelbase and
rubber load, and the same surveyed obstacle volumes generate contact shadows.
The session's own tyre marks are rendered separately by the shared renderer.
"""
import argparse
import math
import cv2
import numpy as np
from pathlib import Path
from scipy import ndimage as ndi

from construction import (xz, N, HALF, DEST, roads, altitude, unit, left, field, RAIL)
from landform import emit, smooth


def at(road,arc,x=0.):
    p=road.at(arc)
    f=unit(np.gradient(p,axis=0))
    return p+left(f)*np.broadcast_to(x,arc.shape)[:,None]


def traffic():
    rng=np.random.default_rng(6259)
    wash=np.zeros((N,N),'u1')
    work=np.zeros_like(wash)
    press=np.zeros_like(wash)
    scale=2.53
    skid=np.zeros((4096,4096),'u1')
    zone=np.array([-334.,1073.])
    def mask(canvas,p):
        if canvas is skid:p=(p-zone)*scale
        return np.rint((p+HALF)*16.).astype('i4')
    def rubber(canvas,curve,value,t=1):
        cv2.polylines(canvas,[mask(canvas,curve)],False,int(value),t,cv2.LINE_AA,4)
    for r in roads.values():
        if r.kind=='trail':
            # Faded twin paths in the unpaved approaches and quarry.
            for k in (-1,1):
                for i in range(-1,2):
                    lines=r.p+r.side*(.914*k+i*.47+.39*np.sin(r.s*.0343))[:,None]
                    rubber(press,lines,24+14*(i==0))
            continue
        if r.kind=='runway':
            for k in (-1,1):
                for i in range(391):
                    s=rng.uniform(121.,456.)
                    l=rng.uniform(18.,76.)
                    pts=np.linspace(s,s+l,19)
                    off=rng.normal(0.,3.93)
                    rubber(wash,at(r,pts if k==1 else r.length-pts,off+.17*np.sin(.043*pts+i)),rng.integers(30,93))
            continue
        count=round(r.length/(125. if r.kind in ('alpine','dual') else 59.))
        for _ in range(count):
            if r.kind in ('drift','circle') and rng.random()<.8:continue
            w=rng.uniform(1.43,min(r.width*.52,6.17))
            off=rng.uniform(-.45*r.width+w*.5,.45*r.width-w*.5)
            first=rng.uniform(2.,r.length-14.)
            end=min(r.length-2.,first+rng.uniform(1.93,19.5))
            t=np.linspace(first,end,6)
            a=at(r,t,off-w*.5)
            b=at(r,t,off+w*.5)
            pts=np.concatenate([a,b[::-1]])
            cv2.fillPoly(work,[mask(work,pts)],int(rng.integers(88,240)),lineType=cv2.LINE_AA,shift=4)
        offsets=[0.] if r.kind=='taxi' else [r.width*.234,-r.width*.234] if r.kind!='dual' else [r.width*i for i in (-.353,-.135,.135,.353)]
        for off in offsets:
            for k in (-1,1):
                s=off+(.83 if r.kind!='taxi' else 1.48)*k+np.sin(r.s*.018)*.16
                v=29 if r.kind!='drift' else 44
                rubber(wash,r.p+r.side*s[:,None],v)
        if r.kind in ('drift','circle','alpine','factory','link'):
            bend=np.r_[0,np.linalg.norm(np.diff(r.fwd,axis=0),axis=-1)]
            for j in np.argsort(-bend)[:max(5,int(r.length*.057))]:
                start=max(2.,r.s[j]-rng.uniform(12.,57.))
                end=min(r.length-2.,start+rng.uniform(25,92.))
                if end-start<8.:continue
                t=np.linspace(start,end,round((end-start)/2)+1)
                centre=rng.uniform(-r.width*.32,r.width*.32)
                slide=rng.uniform(-2.01,2.01)*np.sin(np.linspace(-.9,1.58,len(t)))
                for k in (-.793,.793):
                    p=at(r,t,centre+slide+k)
                    rubber(wash,p,rng.integers(27,95))
                    if r.kind=='drift':rubber(skid,p,rng.integers(38,128))
        if r.kind=='drift':
            # A family of sliding lines, entry/outside to exit/inside. There
            # is no guide line; the old rubber gives a hint of the usual sweep.
            s=np.arange(0.,r.length,.89)
            curve=at(r,s)
            d=np.gradient(unit(np.gradient(curve,axis=0)),axis=0)
            side=left(unit(np.gradient(curve,axis=0)))
            d=np.sum(d*side,axis=1)
            g=ndi.gaussian_filter1d(d,18.)
            sweep=np.tanh(g*59.)*3.67
            for i in range(10):
                slide=ndi.gaussian_filter1d(rng.standard_normal(len(s)),26.)*9.+rng.uniform(-1.92,1.92)
                for k in (-.76,.76):
                    p=curve+side*(k+sweep+slide)[:,None]
                    for _ in range(max(1,round(r.length/164))):
                        a=rng.integers(0,len(s)-57)
                        b=a+rng.integers(19,156)
                        rubber(skid,p[a:b],rng.integers(39,138))
    # Paired rear-tyre arcs on the three exercise aprons.
    for cx,cz,n,rad in [(461,815,78,43.),(545,856,41,26.),(637,878,49,26.)]:
        centre=xz((cx,cz))
        for i in range(n):
            radius=rng.uniform(rad*.17,rad*1.35)
            start=rng.uniform(0.,np.pi*2.)
            angle=np.linspace(start,start+rng.uniform(.59,8.),191)
            arc=np.stack([np.cos(angle),np.sin(angle)],axis=1)
            offset=rng.normal(0.,rad*.237,2)
            offset[0]+=rng.choice([0,0,21.,-21.,39.,-39.])
            for k in (-.793,.793):
                p=centre+offset+arc*(radius+k+np.linspace(.0,rng.uniform(-2.4,2.4),len(angle)))[:,None]
                rubber(skid,p,rng.integers(44,162))
                rubber(wash,p,rng.integers(40,127))
    emit("rubber",cv2.GaussianBlur(skid,(3,3),.367))
    result=128+np.rint(ndi.gaussian_filter(work,.38)*.5).astype('i2')-ndi.gaussian_filter(wash,.46).astype('i2')-press
    return np.clip(result,0,255).astype('u1')


def sun_height(bed,top):
    # Rotate into the horizontal light direction and scan up-sun. A suffix
    # maximum of (elevation minus the ascent of the ray) is the lowest point
    # which still sees the sun. This includes the distant alpine skyline,
    # narrow urban canyon walls and individual tree crowns, not just terrain.
    dim=N//2
    reference=bed[::2,::2]
    reach=int(math.ceil(math.sqrt(2)*dim))+12
    grid=cv2.getRotationMatrix2D((dim*.5,dim*.5),43.,1.)
    grid[:,2]+=(reach-dim)*.5
    def cast(source):
        grade=cv2.warpAffine(source,grid,(reach,reach),flags=cv2.INTER_LINEAR,borderValue=-999.)
        axis=np.arange(reach,dtype='f')*(2.*math.tan(math.radians(19.16)))
        elevated=grade-axis
        light=np.maximum.accumulate(elevated[:,::-1],axis=1)[:,::-1]+axis
        return cv2.warpAffine(light,grid,(dim,dim),flags=cv2.INTER_LINEAR|cv2.WARP_INVERSE_MAP)
    # Backlit gaps in the canopy still admit scattered skylight. Use the
    # lower and upper quartile of the blockers to soften sub-cell shadows.
    wall=cast(reference)
    shade=cast(top)
    haze=np.maximum(reference,np.maximum(wall,.89*shade+.11*wall))
    slope=np.sqrt(np.clip((haze-reference)/244.,.0,1.))
    zone=field("soil","u1",4)[::2,::2,0]%16
    moisture=np.isin(zone,[5,7,10,11,12])*.71+(zone==9)*.35
    moisture=np.maximum(moisture,(field("soil","u1",4)[::2,::2,2]>0)*.46)
    scatter=ndi.gaussian_filter(np.minimum((top-reference)/7.,1.),12.)*.395
    scatter+=ndi.gaussian_filter(moisture,19.)
    tint=np.clip(.23+scatter,.0,1.)
    # Average the direct-light access *at eye level* over a lane and the
    # next bend. Resolve at 4 m: a single moving twig cannot adapt the eye.
    shelter=np.clip((haze-reference-1.04)/3.45,0.,1.)
    cover=.738*ndi.gaussian_filter(shelter,3.8)+.262*ndi.gaussian_filter(shelter,14.4)
    emit("shelter",np.rint(cover[::2,::2]*255.).astype('u1'))
    q=np.round((haze+64.)*32.).clip(0,65535).astype("i4")
    emit("penumbra",np.stack([q&255,q>>8,slope*255.,tint*255.],axis=2).astype("u1"))


def daylight(cache):
    # Rasterise physical silhouettes. Both channels are independent of
    # dynamic shadow maps, so buildings keep ground contact on lower tiers.
    H=field('altitude','<f')
    height=np.zeros((N,N),'f')
    close=np.zeros_like(height)
    for name in ('road','buildings','furniture'):
        shapes=np.load(cache/(name+'.npy'))
        rect=np.array([[-1,-1],[-1,1],[1,1],[1,-1]])
        for x,z,w,d,b,t,c,s,k in shapes:
            if k==RAIL and d<.19:continue
            if max(w,d)<.24:continue
            centre=[x+HALF,z+HALF]
            mat=np.array([[w*c,w*s],[-d*s,d*c]])
            poly=np.rint(centre+rect@mat).astype('i4')
            x0,y0,rw,rh=cv2.boundingRect(poly)
            if x0>=N or y0>=N or x0+rw<=0 or y0+rh<=0:continue
            x0=max(x0,0)
            y0=max(y0,0)
            target=np.s_[y0:min(N,y0+rh),x0:min(N,x0+rw)]
            patch=np.zeros_like(height[target])
            cv2.fillConvexPoly(patch,poly-[x0,y0],float(t))
            np.maximum(height[target],patch,out=height[target])
            if b<H[target].mean()+1.4:
                np.maximum(close[target],np.clip(patch,0.,1.)*min(.92,(t-b)*.249),out=close[target])
    # Canopy and rock height from the same trees and outcrops as the renderer.
    canopy=cache/"crown.npz"
    if canopy.is_file():
        with np.load(canopy) as a:
            height=np.maximum(height,a['surface'])
            close+=a['shade']*.88
    high=np.maximum(height-H,0.)
    h=((H+high)[::2,::2]).copy()
    sun_height(H,h)
    dim=len(h)
    row,col=np.mgrid[:dim,:dim]
    shade=np.zeros_like(h)
    for length in np.r_[np.arange(2,62,2),np.geomspace(63.,253.,25)]:
        y=np.minimum(dim-1,row+round(.682*length*.5))
        x=np.minimum(dim-1,col+round(.731*length*.5))
        slope=(h[y,x]-H[::2,::2])/length
        shade=np.maximum(shade,smooth(.306,.419,slope)*smooth(1.,4.,h[y,x]-H[::2,::2][y,x]))
    # Cast light only on the ground that can see the blocker; keep baked
    # terrain horizon shadows separate to avoid counting the same light twice.
    shade=ndi.zoom(ndi.gaussian_filter(shade,.68),2.,order=1)
    ambient=ndi.gaussian_filter(close,1.12)*.62+ndi.gaussian_filter(close,4.31)*.39
    return np.clip(ambient,0.,1.),shade,high


if __name__=="__main__":
    cli=argparse.ArgumentParser()
    cli.add_argument('cache',type=Path)
    cache=cli.parse_args().cache
    roadfilm=traffic()
    ao,sun,high=daylight(cache)
    data=np.stack([ao*255.,sun*255.,roadfilm,np.sqrt(np.minimum(1.,high/82.))*255.],axis=-1)
    emit('survey',np.rint(data).astype('u1'))
