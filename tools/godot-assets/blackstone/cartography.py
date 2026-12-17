"""An orthographic relief print for the valley navigator, not a second map.
Road strokes, destinations, trail discoveries and navigation remain live in Godot.
"""
import cv2
import numpy as np
from construction import field, DEST
cv2.setNumThreads(3)


def sheet(a, size=2048):
    return cv2.resize(a, (size,size), interpolation=cv2.INTER_AREA).astype('f')


def blur(h, radius):
    return cv2.GaussianBlur(h, (0,0), radius)


def slope(h):
    dx,dz=np.gradient(h)
    return (.64*dx+.62*dz+.49)/np.sqrt(dx*dx+dz*dz+1.)


def unit(x):
    return np.clip(x,0.,1.)


def roads_and_guide(paper):
    """Trace the navigable surface and bake junctions from the actual lanes.
    Neighbours must be at the same grade. Includes no junction through a
    flyover and never turns a hidden trail into a GPS shortcut.
    """
    import json
    from scipy.spatial import cKDTree
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    from roadbook import GAME, HALF, roads, aprons
    routes={**roads,**aprons}
    chart=json.loads((GAME/'data/blackstone.json').read_text(encoding="utf-8"))
    paths=[]
    index=[]
    level=[]
    pairs=[]
    for i,rec in enumerate(chart['roads']):
        if not rec['visible']:continue
        r=routes[rec['id']]
        xy=np.array(rec['points']).reshape(-1,2)
        y=r.y[cKDTree(r.p).query(xy)[1]]
        xyz=np.column_stack([xy,y])
        start=len(index)
        index.extend([i]*len(xy))
        level.append(xyz)
        for n in range(start,start+len(xy)-1):pairs.append((n,n+1))
        if r.loop:pairs.append((start,start+len(xy)-1))
        wide={'dual':6,'link':5,'taxi':3,'country':4,'drift':5,'alpine':4,
            'factory':3,'trail':2,'circle':4,'runway':18}[r.kind]
        tone=(215,204,167) if r.mat>2 else (219,225,222)
        if r.kind=='dual':tone=(251,245,208)
        if r.kind=='runway':tone=(149,162,165)
        poly=np.rint((xy+HALF)*.5).astype('i4')
        paths.append((min(wide,8),poly,wide,tone))
    for over in (False,True):
        for _,path,w,c in sorted(paths,key=lambda r:r[0]):
            cv2.polylines(paper,[path],False,c if over else (19,29,30),w if over else w+4,cv2.LINE_AA)
    for deck in chart["decks"]:
        route=np.array(deck["guide"]).reshape(-1,4)[:,[0,2]]
        poly=np.rint((route+HALF)*.5).astype('i4')
        for d,c in [(12,(13,24,29)),(7,(231,230,212)),(2,(131,148,150))]:
            cv2.polylines(paper,[poly],False,c,d,cv2.LINE_AA)
    for bore in chart["tunnels"]:
        route=np.array(bore["guide"]).reshape(-1,4)[:,[0,2]]
        poly=np.rint((route+HALF)*.5).astype('i4')
        cv2.polylines(paper,[poly],False,(34,42,44),7,cv2.LINE_AA)
        for i in range(0,len(poly)-1,12):
            cv2.polylines(paper,[poly[i:i+7]],False,(201,220,216),3,cv2.LINE_AA)
    index=np.asarray(index)
    xyz=np.concatenate(level)
    tree=cKDTree(xyz[:,:2])
    for a,b in sorted(tree.query_pairs(9.0)):
        if index[a]==index[b] or abs(xyz[a,2]-xyz[b,2])>2.95:continue
        pairs.append((a,b))
    a,b=np.array(pairs).T
    n,cc=connected_components(coo_matrix((np.ones(len(a)),(a,b)),shape=(len(xyz),)*2),directed=False)
    print("Network",len(index),"points",len(a),"links",n,"components")
    for group in range(n):
        print(len(index[cc==group]),' '.join(chart['roads'][i]['id'] for i in np.unique(index[cc==group])) if n>1 else "")
    bins=np.asarray([len(xyz),len(pairs)],'<i4').tobytes()+xyz.astype('<f4').tobytes()+np.asarray(pairs,'<i4').tobytes()
    (DEST/"guides.bsv").write_bytes(bins)

def atlas():
    h=sheet(field('altitude','<f'))
    history=sheet(field("survey","u1",4))/255.
    w=sheet(field("weights","u1",4))/255.
    shore=w[:,:,3]
    sun=history[:,:,1]
    hard=w[:,:,0]
    sand=w[:,:,1]
    clay=w[:,:,2]
    base=sheet(field("ground","u1",4))
    turf=unit((base[:,:,1]-base[:,:,0]+3.)*.087)*unit(1.2-hard)
    hypsometry=unit((blur(h,4.)-83.)/273.)
    # Three relief scales to keep direction legible in the miniature too.
    lift=slope(blur(h,.68))*0.54+slope(blur(h,6.))*.31+slope(blur(h,21.))*.15
    raised=history[:,:,3]**2*82.
    shade=history[:,:,0]
    cover=unit(raised/6.)
    canopy=unit(blur(cover,3.8)*5.)*unit(1.-hard)
    contact=unit(blur(cover,1.)*.88)
    ridges=unit((h-blur(h,13.))*.095+.5)-.5
    contour=np.exp(-np.square(np.abs((h+12.5)%25.-12.5)/.88))*unit(1.25-lift)
    pigment=base[:,:,:3].mean(axis=-1)
    # Copper bench cuts and blue-green forests with a pale rim at altitude.
    result=np.empty((len(h),len(h),3),'u1')
    shore_dist=cv2.distanceTransform((shore>.01).astype('u1'),cv2.DIST_L2,3)
    deep=unit(np.log1p(shore_dist)/5.7)
    spec=unit(sun*.56+shade*.34)
    for i,(soil,amber,mud,granite,pine,pier,water,deepwater) in enumerate([
            (74,179,93,167,17,93,68,17),
            (92,142,85,155,48,99,167,72),
            (73,89,61,141,46,99,166,96)]):
        col=soil+(1.-turf)*9.+(pigment-87.)*.41
        col+=hypsometry*(granite-col)
        col+=sand*(amber-col)+clay*(mud-col)
        col+=canopy*(pine-col)*.83
        col+=hard*(pier-col)
        col*=(.73+.46*lift+.37*ridges-.15*contact)
        col+=contour*14.
        col+=((unit(raised/4.)*24.+cover*9.)*(1.-canopy))
        col*=.89-.29*spec
        col+=np.clip(raised-blur(raised,2.1),-13.,15.)*2.7
        col+=unit(shore*83.)*(water+(deepwater-water)*deep-col)
        result[:,:,i]=np.clip(col,0.,255.).astype('u1')
    roads_and_guide(result)
    ok,encoded=cv2.imencode('.webp',result[:,:,::-1],[cv2.IMWRITE_WEBP_QUALITY,96])
    if not ok: raise OSError("map texture encoding failed")
    (DEST/"contours.bsv").write_bytes(encoded.tobytes())
    print("relief",result.shape,len(encoded))

if __name__=="__main__":
    atlas()
