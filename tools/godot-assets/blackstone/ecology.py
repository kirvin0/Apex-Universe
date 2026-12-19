"""Finishing bake over the immutable metre survey. No Blender cache required.
Rerun after forestry and transport. Output anchors and the protected corridor
are derived from exactly the shipping geometry, including the hidden tracks.
"""
import math
import struct
import tempfile
from pathlib import Path
import cv2
import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import cKDTree, ConvexHull
import zstandard as zstd
from construction import (field, N, HALF, DEST, UP, TREE, ROCK, Bounds, Blocks, paint,
                          roads, unit, left, xyz, xz2, perp, write_blob, contact_pack, altitude)
from landform import emit, smooth, aprons


def block(name):
    raw=(DEST/(name+'.bsv')).read_bytes()
    buf=zstd.ZstdDecompressor().decompress(raw[4:])
    assert struct.unpack_from('<I',raw)[0]==len(buf)
    return buf


def obstacles():
    raw=block('barriers')
    n=struct.unpack_from('<I',raw)[0]
    return np.frombuffer(raw,'<f',count=n*9,offset=8).reshape(-1,9)


def keep_clear():
    lanes=np.zeros((N,N),'u1')
    for r in (*roads.values(),*aprons.values()):
        cv2.polylines(lanes,[np.rint(r.p+HALF).astype('i4')],False,1,int(math.ceil(r.width))+6)
        for mask in (r.arch,r.hole):
            if mask.any():
                for p in r.p[mask]:
                    cv2.circle(lanes,tuple(np.rint(p+HALF).astype(int)),48,1,-1)
    return lanes


def hydrology(h,wet):
    # Four metre catchments. No wraparound on the outside of the basin.
    # Real water, closed sinks and boundaries are terminals, not drains to sea.
    n=len(h)
    ids=np.arange(n*n,dtype=np.int32).reshape(n,n)
    out=np.full_like(ids,-1)
    fall=np.zeros_like(h)
    for dz,dx in ((1,0),(0,1),(-1,0),(0,-1),(1,1),(1,-1),(-1,1),(-1,-1)):
        slope=(h-np.roll(h,(-dz,-dx),(0,1)))/math.hypot(dz,dx)
        choose=slope>fall
        out[choose]=ids[choose]+dz*n+dx
        np.maximum(fall,slope,out=fall)
    out[wet]=-1
    out[[0,-1],:]=-1
    out[:,[0,-1]]=-1
    jumps=np.append(out.ravel(),np.int32(-1))
    volume=np.ones_like(jumps,'f')
    for _ in range(19):
        volume+=np.bincount(jumps+1,volume,minlength=len(jumps)+1)[1:]
        jumps=jumps[jumps]
        if jumps.max()<0:break
    flow=np.log(volume[:-1].reshape(h.shape))
    return ndi.gaussian_filter(flow,.62),flow


def survey(solids):
    orig=field('altitude','<f')
    soil=field('soil','u1',4)
    h=ndi.gaussian_filter(orig,1.45)[::4,::4].copy()
    fz,fx=np.gradient(h,4.)
    slope=np.hypot(fz,fx)
    facing=(.731*fx+.682*fz)/np.sqrt(1.+slope*slope)
    basin=ndi.gaussian_filter(h,3.8)-h
    lake=ndi.maximum_filter(soil[:,:,2],5)[::4,::4]>0
    channels,flow=hydrology(h,lake)
    canopy=np.zeros_like(h)
    trees=solids[solids[:,8]==TREE]
    row,col=np.rint((trees[:,1::-1].T+HALF)*.25).astype(int).clip(0,len(h)-1)
    np.add.at(canopy,(row,col),np.minimum(1.3,trees[:,2]*3.35))
    canopy=1.-np.exp(-3.7*ndi.gaussian_filter(canopy,1.26))
    humidity=np.clip(.14+.42*smooth(.28,4.7,channels)+.16*facing+.15*canopy+
                     .19*smooth(-.32,1.6,basin)+.66*ndi.gaussian_filter(lake.astype('f'),2.1)+
                     .28*np.isin(soil[::4,::4,0]%16,[7,10,11])-.21*slope,0.,1.)
    # Thermal creep, then erosion of branching chutes and graded deposition
    # at their feet. Heights are untouched inside the buffered right of way.
    talus=h.copy()
    for _ in range(5):
        for axis in (0,1):
            d=np.diff(talus,axis=axis)
            q=np.sign(d)*np.maximum(abs(d)-2.84,0.)*.183
            if axis:talus[:,1:]-=q;talus[:,:-1]+=q
            else:talus[1:]-=q;talus[:-1]+=q
    ridge=smooth(.163,.88,slope)
    shear=(.73*channels+.27*flow)*(.083+.36*ridge)
    fan=ndi.gaussian_filter(shear,2.4)*smooth(-.2,3.2,basin)*(1.-ridge)
    change=(talus-h)*.44+fan-shear+.16*np.clip(-basin,-4,4)*ridge
    change=np.clip(change,-2.36,1.34)
    lanes=keep_clear()
    pads=lanes.copy()
    pads[(soil[:,:,2]>0)|(orig<38.)|np.isin(soil[:,:,0]%16,[0,1,2,8,9,10,11])]=1
    # Preserve the excavation, road aprons, bridge foundations, previously
    # meshed scan footprints and load-bearing trunks, including the forked pine.
    cv2.ellipse(pads,(849,1580),(674,508),-13,0,360,1,-1)
    indices=np.frombuffer(block('escarpment'),'<i4')[::2]
    pads.ravel()[indices]=1
    for x,z,w,d,*rest in solids.tolist():
        if x<-2053 or x>2053 or z<-2053 or z>2053:continue
        cv2.circle(pads,(round(x+HALF),round(z+HALF)),math.ceil(math.hypot(w,d)),1,-1)
    pads[:20,:]=pads[-20:,:]=1
    pads[:,:20]=pads[:,-20:]=1
    distance=cv2.distanceTransform(1-pads,cv2.DIST_L2,5)
    delta=ndimage_up(change)*smooth(1.6,10.6,distance)*ndimage_up(smooth(.12,.49,slope))
    cm=np.rint(delta*100.).astype('i4')
    assert not cm[pads>0].any()
    ix=np.flatnonzero(cm)
    data=np.stack([ix,cm.ravel()[ix]],axis=1).astype('<i4')
    write_blob(DEST/'gullies.bsv',data.tobytes())
    margin=cv2.distanceTransform(1-lanes,cv2.DIST_L2,5)
    refuge=1.-smooth(.0,12.,margin[::4,::4])
    debris=np.clip(.4*fan+.18*channels+.15*basin+.27*ridge,0.,1.)
    # R moisture, G canopy closure, B fluvial/scree sorting, A verge proximity
    emit('habitat',np.rint(255*np.stack((humidity,canopy,debris,refuge),-1)).astype('u1'))
    print('Protected road samples',int(lanes.sum()),'max displacement',abs(cm[lanes!=0]).max(),
          'changed slope cells',len(ix),'range cm',cm.min(),cm.max(),flush=True)
    return margin,cm,slope,humidity,debris


def ndimage_up(a):
    # Same cell centres as the one-metre survey. cv2.resize shifts the origin.
    axis=np.arange(N,dtype='f')*.25
    return cv2.remap(a,axis[None,:].repeat(N,0),axis[:,None].repeat(N,1),
                     cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)


def rock_stack(mesh,centre,normal,width,depth,base,height,rng,stone):
    # Closed, stepped prisms. A shared regional strike inclines the beds.
    side=left(normal)
    profile=np.array([[-.95,.49],[-.65,1.],[.31,.91],[.91,.54],[1.,-.51],[.39,-1.],[-.83,-.79]])
    cant=(.17*side[0]-.057*side[1])
    skew=rng.uniform(-.22,.22)
    rings=[]
    for h,spread,overhang in [(0.,1.,0.),(.64,.94,.045),(.77,1.02,.16),(1.,.79,.035)]:
        row=profile*spread+rng.uniform(-.092,.092,profile.shape)
        offsets=row[:,0]*width
        p=centre+np.outer(offsets+skew*h*width,side)+np.outer(depth*(row[:,1]+overhang),normal)
        rings.append(xyz(p,base+h*height-cant*offsets+rng.uniform(-.067,.067,len(p))*height))
    a=np.stack(rings)
    b=np.roll(a,-1,axis=1)
    wall=np.stack([a[:-1],b[:-1],b[1:],a[1:]],axis=2).reshape(-1,4,3)
    mesh.quads(wall,stone)
    for k in (0,-1):
        center=np.broadcast_to(rings[k].mean(axis=0),a[k].shape)
        mesh.quads(np.stack([a[k],b[k],center,center],axis=1),stone,reverse=k!=0)


def jointed(mesh, centre, side, normal, width, depth, mid, height, rng, dip):
    # Interlocking lenticular beds. Bevel outer facets, break the crest
    # at staggered shear planes, pitch each stratum into the hillside.
    v=rng.normal(size=(49,3))
    v/=np.linalg.norm(v,axis=1)[:,None]
    pts=(np.sign(v)*np.abs(v)**.74)*rng.uniform(.83,1.08,(len(v),1))
    w=pts[:,0]*width
    d=pts[:,1]*depth
    cloud=xyz(centre+np.outer(w,side)+np.outer(d,normal),
              mid+pts[:,2]*height+dip*w-.37*d)
    hull=ConvexHull(cloud)
    f=cloud[hull.simplices]
    n=hull.equations[:,:3]
    reverse=(np.cross(f[:,1]-f[:,0],f[:,2]-f[:,0])*n).sum(1)<0.
    f[reverse]=f[reverse,::-1]
    mesh.quads(f[:,[0,1,2,2]],paint(rng.choice(['78736b','797675','6c6761','686363','747168']),14))


def cliffs(margin,cm,slope,humidity,debris,contacts):
    rng=np.random.default_rng(116831)
    geom=Blocks(192)
    m=margin[::4,::4]
    # Follow joint sets across a whole outcrop, open vertical cracks between
    # individual slabs. The mine wall remains the original engineered cut.
    y=field('altitude','<f')+cm.astype('f')*.01
    z,x=np.gradient(ndi.gaussian_filter(y[::4,::4],.94),4.)
    row,col=np.where((slope>.63)&(m>11.)&(m<119.)&(y[::4,::4]>81.))
    points=np.column_stack([col,row])*4.-HALF
    quarry=((points[:,0]+1199)/691.)**2+((points[:,1]+468)/569.)**2<1.
    keep=(~quarry)&(rng.random(len(row))<.021)&(np.max(abs(points),axis=1)<2000)
    trees=obstacles()
    apart=cKDTree(trees[trees[:,8]==TREE,:2])
    count=0
    for i in np.flatnonzero(keep):
        a,b=row[i],col[i]
        p=points[i]
        if apart.query(p)[0]<5.:continue
        downhill=unit(np.array([-x[a,b],-z[a,b]]))
        direction=left(downhill)
        scale=rng.uniform(1.02,2.13)
        for j in range(-1,int(rng.integers(1,4))):
            c=p+direction*(j*scale*1.63)+downhill*rng.uniform(-.54,.46)
            ix,iz=np.rint(c+HALF).astype(int)
            if margin[iz,ix]<8. or apart.query(c)[0]<2.9:continue
            base=y[iz,ix]
            dz=rng.uniform(.53,.91)*scale
            width=rng.uniform(.68,1.0)*scale
            reach=min(5.,scale*rng.uniform(.94,1.76)*slope[a,b])
            tint=paint(rng.choice(['666766','736d64','78776e','656362'] if base>226 else ['746b60','716863','636061']),14)
            rock_stack(geom,c,downhill,width,dz,base-reach-1.,2.*reach+1.,rng,tint)
            contacts.add(c,width*.886,dz*.91,base-reach-.53,2*reach+.48,math.atan2(direction[1],direction[0]))
            count+=1
        # Coarse spall immediately under the cliff. Finer debris is drawn
        # by the ground-cover pass using the same deposition map.
        for j in range(3):
            c=p+downhill*(3.7+j*2.7)+direction*rng.uniform(-3.,3.)
            ix,iz=np.rint(c+HALF).astype(int)
            if margin[iz,ix]<4. or humidity[a,b]>.89:continue
            size=(.61-.194*j)*(.84+debris[a,b]*.51)
            base=y[iz,ix]
            rock_stack(geom,c,downhill,size,size*.8,base-size*1.15,size*2.,rng,paint('83766b',14))
            contacts.cylinder(c,size*.81,base-size,1.8*size,ROCK)
    # Both ends of both bores. Carry the true portal ellipse through to
    # the cut, with a tucked return instead of a paper-thin front edge.
    for road in roads.values():
        idx=np.flatnonzero(road.hole)
        if not len(idx):continue
        half=road.width*.5+.68
        for sign,i in [(-1,idx[0]),(1,idx[-1])]:
            outward=road.fwd[i]*sign
            side=road.side[i]
            p=road.p[i]
            base=road.y[i]
            angles=np.linspace(0.,np.pi,29)
            a=half*np.cos(angles)
            y0=3.1+3.99*np.sin(angles)
            inner=xyz(p+np.outer(a,side)-.22*outward,base+y0+.08)
            back=xyz(p+np.outer(a*1.02,side)-2.15*outward,base+y0+.15)
            crest=xyz(p+np.outer(a*1.54,side)-1.12*outward,base+11.31+rng.uniform(-.4,.74,len(a)))
            for l,r in [(inner,back),(inner,crest)]:
                geom.quads(np.stack([l[:-1],l[1:],r[1:],r[:-1]],axis=1),paint('514e49',14))
            dip=rng.choice([-.23,.27])
            # Continuous backfill connects both returns to the headwall.
            x=np.linspace(-half-7.,half+7.,19)
            edge=p+np.outer(x,side)
            heights=base+11.91+rng.uniform(-.24,.55,len(x))
            last=xyz(edge-.98*outward,heights)
            for depth in (3.4,6.8,11.,17.):
                q=edge-depth*outward
                h=np.maximum(altitude(q)-.65,heights+.21*depth)
                row=xyz(q,h)
                geom.quads(np.stack([last[:-1],last[1:],row[1:],row[:-1]],axis=1),paint('655f56',14))
                last=row
            for j in range(25):
                u=rng.uniform(-half-6.,half+6.)
                offset=rng.uniform(3.42,10.4)
                c=p+side*u-outward*offset
                width=rng.uniform(2.5,6.38)
                h=rng.uniform(1.17,3.54)
                # The lowest face must clear the arched tunnel lining.
                jointed(geom,c,side,outward,width,min(3.65,offset-1.42),
                        base+11.02+h*.86+.28*offset+dip*u*.36,h,rng,dip)
            for k in (-1,1):
                for j in range(21):
                    u=half+4.4+rng.uniform(.9,10.)
                    c=p+side*k*u+outward*rng.uniform(-8.,3.)
                    foot=min(float(altitude(c)),base+9.4)
                    width=min(u-half-3.68,rng.uniform(2.1,5.25))
                    h=rng.uniform(1.3,4.)
                    jointed(geom,c,side,outward,width,3.28,foot+h*.18,h,rng,dip*k)
                    if abs(foot-base)<8.:
                        contacts.add(c,width*.84,2.52,foot-1.4,h*1.14+1.4,math.atan2(side[1],side[0]))
    print('Outcrop slabs',count)
    geom.save('ledges')


def deadwood(margin,solids,contacts):
    rng=np.random.default_rng(5392)
    timber=Blocks(128)
    trees=solids[solids[:,8]==TREE,:2]
    all_centres=cKDTree(solids[:,:2])
    starts=trees[np.max(abs(trees),axis=1)<2015.]
    hit=margin[tuple(np.rint(starts[:,::-1]+HALF).astype(int).T)]
    chosen=starts[(hit>3.)&(hit<21.)&(rng.random(len(starts))<.081)]
    n=0
    for p in chosen:
        axis=perp(rng.uniform(0.,math.tau))
        side=left(axis)
        length=rng.uniform(2.75,5.1)
        knots=p+np.outer(np.linspace(.88,length+.88,6),axis)
        if margin[tuple(np.rint(knots[:,::-1]+HALF).astype(int).T)].min()<1.7:continue
        if all_centres.query(knots)[0].min()<.67:continue
        ground=altitude(knots)
        if min(ground)<15. or np.ptp(ground)>.74:continue
        r=rng.uniform(.167,.319)
        y=np.linspace(ground[0],ground[-1],len(knots))+.62*r
        if abs(ground-y+.62*r).max()>r*.56:continue
        a=np.arange(9)*math.tau/9
        widths=np.linspace(1.,.65,6)*r
        cross=xyz(np.outer(np.sin(a),side),np.cos(a))
        rings=xyz(knots,y)[:,None,:]+widths[:,None,None]*cross
        rings[-1]+=np.outer(rng.uniform(-.19,.14,len(a)),xyz(axis,0.))
        segments=np.stack([rings[:-1],rings[1:],np.roll(rings[1:],1,axis=1),np.roll(rings[:-1],1,axis=1)],axis=2)
        timber.quads(segments,paint('716050',18))
        # Splintered ends, peeled outer bark and the embedded bed.
        for j in (0,-1):
            c=np.broadcast_to(xyz(knots[j],y[j]),rings[j].shape)
            timber.quads(np.stack([rings[j],np.roll(rings[j],1,axis=0),c,c],axis=1),paint('a58657',19))
        bark=segments[2:,2].copy()
        bark[:,:,1]+=.024
        bark[:,2:]+=xyz(side*.083,.04)
        timber.quads(bark,paint('826949',18))
        contacts.span(knots[:-1],knots[1:],widths[:-1]*1.86,y[:-1]-r,y[1:]+widths[1:])
        n+=1
    print('Deadwood',n)
    timber.save('deadwood')


if __name__=='__main__':
    cv2.setNumThreads(1)
    shapes=obstacles()
    features=Bounds()
    margins,change,gradient,moisture,fan=survey(shapes)
    cliffs(margins,change,gradient,moisture,fan,features)
    deadwood(margins,shapes,features)
    with tempfile.TemporaryDirectory() as work:
        source=Path(work)/'natural.npy'
        features.save(source)
        contact_pack([source],DEST/'natural.bsv')
