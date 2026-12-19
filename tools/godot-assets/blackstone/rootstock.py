"""Exposed forest buttresses along the haul trails.
Each ridge grows from a real tree in the driving survey. Its arched section
and the millimetre support raster use the same centre, crown and shoulders.
"""
import sys
from construction import *

rng=np.random.default_rng(86623)
uniform=rng.uniform
sheets=Blocks(128)
PITCH=10
TILE=64
SPAN=N*PITCH//TILE
indexes=np.zeros((SPAN,SPAN),'<u2')
layers=[np.zeros((TILE,TILE),np.uint8)]
trials=[]

def stamp(curve,radii,crown):
    # Rasterise the swept section in decimetre centres. Split edge tiles
    # only at storage time, so filtering across them stays continuous.
    lo=(np.floor((np.min(curve,axis=0)+HALF-.41)*PITCH)).astype(int)
    hi=(np.ceil((np.max(curve,axis=0)+HALF+.41)*PITCH)).astype(int)
    z,x=np.mgrid[lo[1]:hi[1]+1,lo[0]:hi[0]+1]
    p=xz2(x,z).reshape(-1,1,2)/PITCH-HALF
    start=curve[:-1]
    edge=np.diff(curve,axis=0)
    rel=p-start
    t=np.clip(np.sum(rel*edge,axis=-1)/np.maximum((edge**2).sum(axis=1),.00001),0.,1.)
    radial2=((rel-t[...,None]*edge)**2).sum(axis=2)
    radius=radii[:-1]+t*np.diff(radii)
    height=crown[:-1]+t*np.diff(crown)
    profile=height-.82*radius*(1.-np.sqrt(np.clip(1.-radial2/radius**2,0.,1.)))
    mm=np.rint(np.max(np.where(radial2<radius**2,profile,0.),axis=1)*1000).clip(0,245).astype('u1')
    valid=mm>0
    xx=x.ravel()[valid]
    zz=z.ravel()[valid]
    for i,j,h in zip(xx.tolist(),zz.tolist(),mm[valid].tolist()):
        code=indexes[j//TILE,i//TILE]
        if not code:
            code=len(layers)
            indexes[j//TILE,i//TILE]=code
            layers.append(layers[0].copy())
        bank=layers[code]
        if h>bank[j%TILE,i%TILE]:bank[j%TILE,i%TILE]=h


def flare(anchor,heading,length,base,crotch):
    count=round(length*2.83)+5
    t=np.linspace(0.,1.,count)
    along=length*t
    theta=uniform(0,math.tau)
    drift=.14*np.sin(1.43*along+theta)+.041*np.sin(4.14*along)
    meander=along**1.41*uniform(-.047,.047)+(drift-drift[0])
    axis=perp(heading)
    path=anchor+axis*along[:,None]+left(axis)*meander[:,None]
    if np.isin(bed(path)[:,0]%16,[0,1,2,8,9]).any():return
    # Bend around the actual surveyed stones. The support raster follows
    # the bent centreline and shoulders, including buried intermediate spans.
    if stone_tree is not None:
        gap,ind=stone_tree.query(path)
        radial=path-stones[ind,:2]
        influence=(stones[ind,2]+base+.12-gap).clip(0.,.61)
        path+=unit(radial)*(influence*np.minimum(t*4.,1.))[:,None]
        if (stone_tree.query(path)[0]<.16).any():return
    width=base*(1.-.91*t)**1.11*(1.+.102*np.sin(.32+along*6.37))
    flush=.62*np.exp(-along*2.4) if crotch else -.06
    knuckle=np.sin(.89*along+theta)+.44*np.sin(along*4.02-.36)
    # Erosion exposes knuckles but leaves intermediate lengths buried.
    erosion=.27+.44*knuckle+.129*np.sin(2.84*along+theta*.6)
    rise=(erosion+flush-.06)*width-.071*t**5
    rise-=.085*np.maximum(0.,np.sin(along*4.32+theta))**2*t
    rise[-1]=-.113
    rise=np.minimum(rise,.38*width+.014+.116*np.exp(-along*2.7))
    stamp(path,width,rise)
    # The sides continue below the uncut bed and remain visible when soft
    # material gets pushed away. UV follows growth, not a world-space plane.
    tangent=unit(np.gradient(path,axis=0))
    right=left(tangent)
    angles=np.array([-2.14,-1.02,-.28,.28,1.02,2.14])
    cs=np.cos(angles)[None,:]
    ss=np.sin(angles)[None,:]
    arm=width[:,None]*ss
    plan=path[:,None,:]+right[:,None,:]*arm[:,:,None]
    z=rise[:,None]-.82*width[:,None]*(1.-cs)
    z[:,[0,-1]]-=.12
    vertices=lay(plan,z)
    normals=unit(xyz(right[:,None,:]*ss[...,None],np.broadcast_to(cs,z.shape)))
    uv=xz2(np.broadcast_to((along/2.09+uniform(.1,2.))[:,None],z.shape),
           np.broadcast_to(angles[None,:]*(base*.62)+uniform(0.,1.),z.shape))
    def ribbons(grid):
        return np.stack((grid[:-1,:-1],grid[:-1,1:],grid[1:,1:],grid[1:,:-1]),axis=2).reshape(-1,4,grid.shape[-1])
    sheets.quads(ribbons(vertices),paint(rng.choice(['866347','796149','765b40','99775b']),18),ribbons(uv),ribbons(normals))
    if crotch and length>1.82:
        r=count//3
        tip=path[-2]
        trials.append(np.r_[anchor,tip,np.max(rise[r:]),heading])
        if rng.random()<.94:
            delta=path[r+1]-path[r]
            flare(path[r],math.atan2(delta[1],delta[0])+rng.choice([-1.,1.])*uniform(.32,.83),
                  uniform(.41,1.22),width[r]*uniform(.58,.85),False)
        if length>2.37 and rng.random()<.73:
            k=(count*5)//9
            delta=path[k+1]-path[k]
            flare(path[k],math.atan2(delta[1],delta[0])+rng.choice([-1.,1.])*uniform(.54,1.05),
                  uniform(.51,1.07),width[k]*.692,False)

def grow(cache):
    global stone_tree,stones
    from ecology import obstacles
    a=obstacles()
    stones=a[a[:,8]==ROCK]
    stone_tree=cKDTree(stones[:,:2]) if len(stones) else None
    a=a[a[:,8]==TREE]
    paths=[r for r in roads.values() if r.key in ('pines','ravine','high-forest','logging',
           'basin','secret-willow','hidden-cut','fir-escape','river-road','reed-gate','pine-marsh','eastern-shore')]
    centre=np.concatenate([r.p for r in paths])
    margins=np.concatenate([np.full(len(r.p),r.width*.5) for r in paths])
    dist,j=cKDTree(centre).query(a[:,:2])
    edge=dist-margins[j]
    # The widest boles at the cut bank give mature, driveable exposures.
    for ix in np.flatnonzero((edge<8.95)&(a[:,2]>.286)&(a[:,4]>11.)&(rng.random(len(a))<.47)):
        tree=a[ix,:2].astype(float)
        v=centre[j[ix]]-tree
        heading=math.atan2(v[1],v[0])+uniform(-.72,.72)
        anchorage=uniform(.48,.75)*a[ix,2]
        flare(tree,heading,min(dist[ix]-.71,uniform(1.95,3.64)),anchorage,True)
        for sign in (-1.,1.):
            flare(tree,heading+sign*uniform(.68,2.4),uniform(.88,2.46),anchorage*uniform(.61,.86),True)
    sheets.save("rootwood")
    data=indexes.tobytes()+np.stack(layers).tobytes()
    write_blob(DEST/"rootbeds.bsv",data)
    cache.mkdir(exist_ok=True,parents=True)
    np.save(cache/"exposures.npy",np.array(trials))
    print("Splayed trees",len(trials),"root tiles",len(layers),"stiff contacts",np.count_nonzero(layers))

if __name__=="__main__":
    grow(Path(sys.argv[1]))
