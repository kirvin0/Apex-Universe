"""Outcrop strata fitted to the same slope used by each contact patch.

For slanted scans +X follows the contour, +Y faces out and +Z descends.
Store a sparse top envelope at original survey resolution. It includes the
exposed front, not the triangles buried at its open edges. Render LODs can
never move the contact envelope. Detached boulders use oriented solids.
"""
from construction import *


def export_scans(cache):
    kit=np.load(cache/"clasts.npz")
    payload=[struct.pack("<I",8*3)]
    for level in range(3):
        for k in range(8):
            v=kit[f'v{k}_{level}']
            t=kit[f't{k}_{level}']
            uv2=np.stack([np.full(len(v),9+min(k,4)),v[:,1]],axis=1)
            payload.append(struct.pack("<II",len(v),t.size))
            for a in (v[:,:3],v[:,3:6],v[:,6:8],uv2):payload.append(a.astype('<f').tobytes())
            payload.append(t.astype('<i').tobytes())
    write_blob(DEST/"schist.bsv",b"".join(payload))
    return kit


def record(v,tri,channel,blocks):
    # Rasterise the complete textured scan plus centres of the longer triangles.
    # This conservative envelope is in metres above the cut at each grid point.
    pos=v[:,:3]
    lifted=pos[tri]
    middle=lifted.mean(axis=1)
    long=np.ptp(lifted,axis=1).max(axis=1)>.036
    edges=(lifted[long]+np.roll(lifted[long],1,axis=1))*.5
    samples=np.vstack([pos,middle,edges.reshape(-1,3)])
    samples=samples[samples[:,1]>.0001]
    samples=np.ascontiguousarray(samples,dtype='f')
    for section in range(0,len(blocks),48):
        b=blocks[section:section+48]
        mat=b[:,:12].reshape(-1,3,4)
        scale=np.linalg.norm(mat[:,:,1],axis=1)**2/mat[:,1,1]
        rows=samples[None,:,:]@mat.transpose(0,2,1)[:,:3]
        rows+=mat[:,None,:,3]
        cell=np.rint(rows[:,:,[0,2]]).astype('i')+HALF
        # The renderer rebuilds this position relative to the fine bed,
        # including its correct tangent grade, right up to a metre from it.
        relief=samples[:,1]*scale[:,None]
        np.maximum.at(channel,(cell[:,:,1],cell[:,:,0]),relief)


def populate(world,cells,ix,span,zone):
    kit=export_scans(world.cache)
    rng=np.random.default_rng(167233)
    dz,dx=np.gradient(ndi.gaussian_filter(world.h,1.58))
    p=cells(11.76,.99)
    hit=ix(p)
    g=np.hypot(dx[hit],dz[hit])
    sand=span(zone(p,(305,427),780,630),1.134,.76)
    veins=span(.78*world.families[hit]+.58*world.rooms[hit],-.97,1.53)
    cover=span(g,.559,.94)*(.154+.477*veins+.41*sand)+span(g,.96,1.48)*.29
    # Weathered, staggered layers at the foot of the cuts. Avoid any new
    # physical volume in player routes, over tunnel portals or below water.
    ok=(world.margin[hit]>5.)&(world.water[hit]==0)&(np.abs(p).max(axis=1)<2019.)
    ok&=(world.cover[hit]>=3)&(rng.random(len(p))<cover)
    p=p[ok]
    hit=ix(p)
    sand=sand[ok]
    g=g[ok]
    side=world.margin[hit]
    angle=np.arctan2(dx[hit],-dz[hit])+rng.uniform(-.238,.238,len(p))
    # (-sin(angle), cos(angle)) is downhill. Scales are independently
    # varied along the slope and normal to avoid visibly repeated cutouts.
    k=rng.choice(4,len(p),p=[.24,.23,.197,.333])
    scale=np.array([17.1,18.3,21.4,29.3])[k]*rng.uniform(.52,1.38,len(p))
    w=np.minimum(scale,(side-1.83)*1.13)
    h=w*rng.uniform(.49,.89,len(p))
    depth=w*rng.uniform(.763,1.137,len(p))
    sf=g/(1.+g*g)**.5
    cf=1./(1.+g*g)**.5
    c=np.cos(angle)
    s=np.sin(angle)
    basis=np.zeros((len(p),3,3),'f')
    basis[:,:,0]=xyz(perp(angle)*w[:,None],0.)
    basis[:,:,1]=xyz(xz2(-s,c)*(sf*h)[:,None],cf*h)
    basis[:,:,2]=xyz(xz2(-s,c)*(cf*depth)[:,None],-sf*depth)
    # Cold grey rock at altitude, iron and quartz in the cut benches.
    colour=([.66,.758,.911]+sand[:,None]*[.283,.163,-.081])
    colour*=rng.uniform(.79,1.077,len(p))[:,None]
    buf=world.plant(k+32,p,w,h,colour,angle,altitude(p),size=128,basis=basis)
    channel=np.zeros_like(world.h)
    for i in range(4):record(kit[f'v{i}_0'],kit[f't{i}_0'],channel,buf[k==i])
    # Never fill the bridge approach or level a tunnel. Only steep and
    # already non-paved slopes can receive the actual outcrop volume.
    channel[world.margin<.95]=0.
    channel[world.water>0]=0.
    channel[world.cover<3]=0.
    np.minimum(channel,14.,out=channel)
    shape=np.rint(channel*100.).astype('<i4')
    sel=np.flatnonzero(shape)
    changed=shape.ravel()[sel]
    pack=np.stack([sel,changed],axis=1).astype('<i4')
    write_blob(DEST/"escarpment.bsv",pack.tobytes())
    print("Escarpments",len(p),len(sel),"positive elevations",np.quantile(changed,[.25,.75,.98,1.])*.01)
    world.surface[:]=np.maximum(world.surface,(world.h+channel)*(channel>.045))
    world.occupied[channel>.25]=255
    world.shade[:]=np.maximum(world.shade,np.clip(.14*channel,.0,.72))
