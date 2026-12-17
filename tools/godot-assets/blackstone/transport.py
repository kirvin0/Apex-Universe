"""Hand-specified cross-sections, spans, tunnels and road furniture."""
import argparse
from construction import (np, Path, math, bed, unit, left, roads, altitude, RoadZone,
    PIER, RAIL, MASONRY, Bounds, Blocks, xz, xz2, xyz, paint, UP, band, beams, cuboids,
    path_at, contact_pack, DEST)
from roadbook import ease

# Paint: 1 solid, 2 broken, 3 12 m dashed, 4 course edge, 5 runway dashed,
# 6 aiming pad, 7 repair, 8 industrial hazard, 9 taxiway. Structures: 10
# tarmac, 11 concrete, 12 galvanised, 13 light, 14 rock, 15 arch intrados.
WHITE=paint('e1ded1',1)
CREAM=paint('e2a840',1)
CARBON=paint('2a3036',1)
RIM=paint('d9d4c3',4)
ASPHALT=paint('46484b',10)
CEMENT=paint('9e9a91',11)
SLATE=paint('696a67',11)
INOX=paint('929b9f',12)
IRON=paint('383b3c',12)
INK=paint('283139',12)
AMBER=paint('e9a433',12)
LIGHT=paint('fff0cd',13)
ECHO=paint('494b4e',15)
STONE=paint('716e67',14)
HONEY=paint('ffb23c',13)
RED=paint('e24425',13)
GREEN=paint('39dcb4',13)


def segment_points(s,r,delta,h=.009):
    return path_at(r,s,delta,h)[0]


def join(c,r,start,stop,offset,width,tone,tex=0):
    # Discrete marking on the runway or a flat apron.
    x=np.arange(start,stop,1.7)
    s=np.r_[x,stop]
    a=segment_points(s,r,offset-width*.5)
    b=segment_points(s,r,offset+width*.5)
    band(c,a,b,tone,st=s+tex)


def thresholds(c,r):
    # Runway 15/33. Two full touchdown bars per end and 3.2 m numbers.
    for sign in (-1,1):
        for j in range(1,7):
            for side in (-1,1):
                k=-sign*r.length*.5+r.length*.5+sign*16.
                start=k if sign>0 else k-33.
                join(c,r,start,start+33.,(j*3.47+1.3)*side,1.95,WHITE)
        for side in (-1,1):
            for u,length,count in [(138,24,3),(232,37,1),(356,20,2),(458,22,1)]:
                for j in range(count):
                    start=u if sign>0 else r.length-u-length
                    join(c,r,start,start+length,side*(12.+j*3.6),7.2 if u==232 else 1.94,WHITE)
        for i,k in enumerate("15" if sign>0 else "33"):
            segments={'1':'bc','3':'abcdg','5':'afgcd'}[k]
            for label,cx,cy,w,h in zip('abcdefg',[0,3.2,3.2,0,-3.2,-3.2,0],
                                 [0,5,14,19,14,5,9.5],[8.,1.7,1.7,8.,1.7,1.7,8.],
                                 [1.73,9.,9.,1.73,9.,9.,1.83]):
                if label in segments:
                    y=82.-cy
                    centre=y if sign>0 else r.length-y
                    dx=0. if k!='1' else -2.8
                    join(c,r,centre-h*.5,centre+h*.5,sign*(cx+dx+(i-.5)*12.),w,WHITE)


def paint_lines(c,r,crossings):
    if r.kind=='trail':return
    s=r.s
    a=r.width*.5
    def stripe(off,width,tone,exclude=0.,start=0.,end=0.):
        xy=r.p+r.side*off
        if exclude>0.:
            mask=crossings.margin(xy,r.key,r.y)>exclude+.1
        else:mask=r.strip.copy()
        mask&=(s>=start)&(s<=r.length-end)
        on=mask[:-1]&mask[1:]
        l=segment_points(s,r,off-width*.5)
        h=segment_points(s,r,off+width*.5)
        band(c,l,h,tone,on,s)
    if r.kind=='runway':
        stripe(0.,.86,paint("e9ebe5",5),0,99,99)
        for edge in (-1,1):stripe((a-.86)*edge,.49,WHITE)
        thresholds(c,r)
    elif r.kind=='taxi':
        stripe(0,.27,paint("eaab36",9),1)
        for edge in (-1,1):stripe(edge*(a-1.),.24,CREAM,.7)
    elif r.kind=='drift':
        for edge in (-1,1):
            stripe(edge*(a-.30),.28,WHITE,.6)
            stripe(edge*(a+.58),1.37,RIM,1.3)
    elif r.kind=='factory':
        if r.width>13:
            stripe(.0,.225,paint('ecd8a1',2),1.4)
            for edge in (-1,1):stripe(edge*(a-.52),.18,paint('ded8bc',1),.7)
    else:
        if r.kind=='dual':
            for edge in (-1,1):
                stripe(edge*.46,.225,CREAM,.1)
                stripe(edge*(a*.457+.25),.224,paint('e8e4de',3),.4)
                stripe(edge*(a-1.42),.236,WHITE,1.)
        else:
            if r.kind!='circle':
                if r.kind in ('alpine','link'):
                    stripe(.0,.243,paint('ecda9d',1),1.2)
                else:stripe(.0,.217,paint('ede2b8',2),1.2)
            else:stripe(0.,.225,paint('ffde9e',2))
            for edge in (-1,1):stripe(edge*(a-.67),.208,WHITE,.7)


def safety_rails(r,net,detail,coarse,contacts):
    if r.kind not in ('alpine','dual','link','country','drift'):return
    half=r.width*.5
    for side in (-1,1):
        off=side*(half+.72 if r.kind!='drift' else half+5.)
        road,f=path_at(r,r.s,off)
        xz=road[:,[0,2]]
        safe=(net.margin(xz,r.key,r.y)>4.)&~r.hole
        if not r.loop:safe&=(r.s>=14.)&(r.s<r.length-14.)
        side_height=altitude(xz+r.side*side*15.)
        drop=r.y-side_height
        if r.kind=='alpine':choose=(drop>1.3)|(r.key=='pass')&(drop>-.65)
        elif r.kind=='dual':choose=(drop>.92)|((np.cos(.0083*r.s+side*.76)>.29)&(np.abs(r.cam)>.002))
        elif r.kind=='drift':
            # Runoff into a skidpan should never be fenced off.
            choose=(side*r.cam>.0083)&(bed(xz)[:,0]%16>2)
        else:choose=(drop>2.32)|(np.abs(r.cam)>.024)
        safe&=(choose|r.arch)
        if r.arch.any():
            d=np.where(r.arch,side*(half+.04),off)
            road,f=path_at(r,r.s,d)
            xz=road[:,[0,2]]
            safe|=r.arch
        # A continuous folded W-section rail with tapered ends and posts
        # alternating amber/white retroreflectors.
        span=safe[:-1]&safe[1:]
        if not span.any():continue
        axis=xyz(r.side*side,np.zeros(len(r.s)))
        valid=np.flatnonzero(span)
        a,b=road[:-1][span],road[1:][span]
        contacts.span(a[:,[0,2]],b[:,[0,2]],.24,np.minimum(a[:,1],b[:,1])-.15,np.maximum(a[:,1],b[:,1])+.94)
        profile=[(.0,.36),(-.088,.445),(.0,.59),(-.088,.73),(.0,.834),(.11,.84)]
        for (u,y),(v,h) in zip(profile,profile[1:]):
            band(coarse,road+axis*u+UP*y,road+axis*v+UP*h,INOX,span,r.s,reverse=side<0)
        use=valid[::2]
        q=xz[use]+axis[use][:,[0,2]]*.079
        turn=np.arctan2(f[use,1],f[use,0])
        cuboids(detail,q,turn,road[use,1]-.12,.135,.14,.97,IRON)
        lens=road[use[::4]]+UP*.68-axis[use[::4]]*.125
        beams(detail,lens-UP*.058,lens+UP*.058,.21,.057,HONEY if side<0 else LIGHT,False)
        ends=np.flatnonzero(np.diff(np.r_[False,span,False]))
        cuboids(detail,xz[ends],np.arctan2(f[ends,1],f[ends,0]),road[ends,1]+.17,.23,.26,.7,AMBER)


def bridge(r,net,coarse,detail,contacts):
    ii=np.nonzero(r.arch)[0]
    s=r.s[ii]
    half=r.width*.5
    length=s[-1]-s[0]
    def rail(d,h):
        return segment_points(s,r,d,h)
    band(coarse,rail(-half-.45,.004),rail(half+.45,.004),ASPHALT,st=s)
    # Main concrete box girder and steel inspection walkway, open below.
    cross=[(half+.45,0.),(half+.45,-.66),(half*.62,-1.23),
           (half*.56,-2.),(-half*.56,-2.),(-half*.62,-1.23),(-half-.45,-.66),(-half-.45,0.)]
    for (x,y),(u,v) in zip(cross,cross[1:]):
        band(coarse,rail(x,y),rail(u,v),SLATE if y<-.79 else CEMENT,st=s)
    for side in (-1,1):
        ax=side*half
        band(coarse,rail(ax-.22*side,.0),rail(ax-.22*side,.24),SLATE,st=s)
        band(coarse,rail(ax-.22*side,.24),rail(ax+.422*side,.24),CEMENT,st=s)
        band(coarse,rail(ax+.422*side,.24),rail(ax+.422*side,.0),SLATE,st=s)
        band(coarse,rail(ax+.457*side,-.06),rail(ax+.457*side,-.31),AMBER,st=s)
        band(coarse,rail(ax+.457*side,-.54),rail(ax+.457*side,-.65),IRON,st=s)
        for h in (1.01,1.25):
            band(detail,rail(ax,h),rail(ax,h+.068),IRON,st=s)
        loc=rail(ax,.1)[::2]
        beams(detail,loc,loc+UP*1.22,.065,.09,INOX)
    cap_count=round(length/(50 if r.key=='pass' else 36))
    for k in range(1,cap_count):
        # Preflight pier footprints on the road below the interchange; nudge
        # a support along the deck clear of both through lanes and merge slips.
        centre=s[0]+k*length/cap_count
        probes=np.clip(centre+np.array([.0,-5,5,-11,11,-16,16,-21,21]),s[0]+11,s[-1]-11)
        trial=lambda a:path_at(r,probes,a*half*.357)[0][:,[0,2]]
        head=net.margin(np.stack([trial(-1),trial(0),trial(1)]),r.key).min(0)
        possible=np.flatnonzero(head>4.7)
        if not len(possible):continue
        station=probes[possible[0]]
        v,f=path_at(r,station)
        yaw=np.arctan2(f[1],f[0])
        q=v[[0,2]]
        wide=half*.48
        y=v[1]
        lower=float(altitude(q))
        if lower>=y-3.1:continue
        cuboids(coarse,q,yaw,y-3.3,3.7,half*1.31,1.40,CEMENT,True)
        cuboids(coarse,q,yaw,y-3.51,3.15,half*1.25,.25,SLATE,True)
        for d in (-1.,1.):
            p=q+left(f)*wide*.74*d
            h=min(altitude(p)-1.4,y-4.)
            # Keep the shaft buried even when the horizon mesh interpolates
            # across a ravine. Physical pedestals sit on the surveyed bed.
            foot=h-(55. if r.key=='pass' else 6.)
            cuboids(coarse,p,yaw,foot,2.4,1.91,y-3.36-foot,SLATE)
            cuboids(coarse,p,yaw,h-1,4.2,4.1,3.7,CEMENT)
            cuboids(coarse,p,yaw,y-4.9,2.85,2.17,1.52,CEMENT)
            contacts.add(p,1.2,.96,h,y-3.36-h,yaw,PIER)
            contacts.add(p,2.1,2.05,h-1.,3.7,yaw,PIER)
            for pitch in (-.77,.77):
                cuboids(detail,p+f*pitch+left(f)*.96*d,yaw,h, .17,.10,y-4.-h,IRON)
        if y-lower>22:
            for z in np.arange(lower+8.,y-7.,11.):
                cuboids(coarse,q,yaw,z,1.5,wide*1.55,1.13,CEMENT,True)
        join(detail,r,station-.055,station+.055,0.,r.width-.4,IRON)


def rock_cut(r,idx,panel,blocks,contacts):
    """Continuous outcrop over the actual road clearance, tied into both banks.

    The far bank on the pass also carries a trail 76 m below the tunnel.
    Blend towards each side's surveyed bed independently. Joint lines are
    anchored in world coordinates, not parallel to the winding carriageway.
    """
    from scipy import ndimage as ndi

    knots=r.s[idx]
    t=np.linspace(knots[0],knots[-1],len(knots)*2-1)
    wall=np.minimum(t-t[0],t[-1]-t)[:,None]
    rim=ease(wall/27.)
    def project(values):
        return np.stack([np.interp(t,knots,v) for v in values[idx].T],-1)[:,None]
    crown=project(r.p)
    side=unit(project(r.side))
    y=np.interp(t,knots,r.y[idx])[:,None]
    rng=np.random.default_rng(7051+len(knots))
    texture=rng.standard_normal((95,85))

    def seam(pitch,u,v):
        return ndi.map_coordinates(texture,[u/pitch,v/pitch],mode='grid-wrap',order=3)
    scale=np.linspace(-1,1,69)[None,:]
    wide=21.+3.3*np.clip(seam(24.,t[:,None],np.zeros_like(wall)),-1.,1.)
    radius=panel+3.9+rim*wide
    off=scale*radius
    q=crown+side*off[...,None]
    bed_y=altitude(q)
    # A variable crest and broken strata, with separate undercut shoulders.
    u=q[...,0]+.31*q[...,1]
    v=q[...,1]-.42*q[...,0]
    hard=seam(14.,u,v)
    cross=seam(8.7,u*.83,v*1.72)
    rift=seam(3.47,u,v)
    erosion=seam(1.86,u*.77,v*1.35)
    spine=off+2.7*hard
    crag=3.63*hard+1.93*cross+1.28*(.8-np.abs(rift))+.56*erosion
    peak=20.-.47*np.abs(spine)+np.clip(crag,-9.,12.)
    shoulder=ease((np.abs(off)-panel-2.85)/np.maximum(.3,radius-panel-3.18))
    cut=y+9.61+rim*peak
    fade=np.maximum(0.,cut-bed_y)
    # On a near-vertical escarpment retain facets all the way down the face.
    fracture=(.061*rift+.07*cross+.041*erosion).clip(-.163,.163)
    shoulder+=fracture*(4.*shoulder*(1.-shoulder))*rim*ease(fade/22.)
    high=(1.-shoulder)*cut+shoulder*(bed_y-1.6)
    points=xyz(q,high)
    normals=unit(np.cross(np.gradient(points,axis=1),np.gradient(points,axis=0)))
    assert np.min(high[np.abs(off)<panel]-np.broadcast_to(y,high.shape)[np.abs(off)<panel])>9.5
    def faces(m):
        return np.stack((m[:-1,:-1],m[:-1,1:],m[1:,1:],m[1:,:-1]),axis=2).reshape(-1,4,3)
    # Preserve real fractures without showing the strip sampling direction.
    a=faces(points)
    flat=unit(np.cross(a[:,2]-a[:,0],a[:,3]-a[:,1]))
    normal=unit(faces(normals)*.75+flat[:,None,:]*.25)
    lichens=np.clip(.27*hard+.18*cross+.48*normals[...,1],0.,1.)
    open_sky=np.clip(1.-.086*(ndi.gaussian_filter(high,1.64)-high),.49,1.085)
    ink=(np.array([84.,82.,79.])+lichens[...,None]*np.array([7.,9.,.5]))*open_sky[...,None]
    col=np.pad(faces(ink).astype('u1'),((0,0),(0,0),(0,1)),constant_values=14)
    blocks.quads(a,col,normals=normal)
    # Lift the swept collision envelope only over exposed side ledges.
    for sign in (-1,1):
        for j in range(34):
            a=34+sign*j
            b=a+sign
            h=np.maximum(high[:,a],high[:,b])
            floor=np.minimum(bed_y[:,a],bed_y[:,b])
            mask=(h-floor>1.25)&(np.abs(off[:,a])>=panel+2.+12.*rim[:,0])
            on=mask[:-1]&mask[1:]
            if not np.any(on):continue
            mid=(q[:,a]+q[:,b])*.5
            width=radius[:,0]/34.
            contacts.span(mid[:-1][on],mid[1:][on],width[:-1][on]+.11,
                          np.minimum(floor[:-1],floor[1:])[on]-1.,
                          np.maximum(h[:-1],h[1:])[on],MASONRY,.12)


def tunnel(r,net,coarse,detail,contacts):
    idx=np.flatnonzero(r.hole)
    s=r.s[idx]
    span=s[-1]-s[0]
    panel=r.width*.5+.68
    def at(offset,h):
        return xyz(r.p[idx]+r.side[idx]*np.broadcast_to(offset,(len(s),))[:,None],r.y[idx]+h)
    # Segmented horseshoe intrados, strip lights, service ducts, kerb
    # and contrasting edge strips. Rock fan above has its own shoulders.
    arc=np.linspace(np.pi,0.,15)
    profile=[(-panel,-1.2)]+list(zip(panel*np.cos(arc),3.1+3.99*np.sin(arc)))+[(panel,-1.2)]
    for j,((a,h),(b,w)) in enumerate(zip(profile,profile[1:])):
        p=at(a,h)
        q=at(b,w)
        band(coarse,p,q,ECHO,st=s,reverse=True)
        for end in (0,-1):
            # Portal headwall: the inner cut follows the curved opening.
            t=np.array([p[end],q[end],q[end].copy(),p[end].copy()])
            if j in (0,len(profile)-2):
                v=xyz(np.sign(a)*r.side[idx[end]]*4.15,0.)
                t[2:]+=v
            else:
                t[2:,1]=r.y[idx[end]]+9.65
            coarse.quads(t,CEMENT,reverse=end==0)
            edge=np.array([p[end],q[end]])+xyz(r.fwd[idx[end]]*.14*(-1 if end==0 else 1),0.)
            beams(detail,edge[0],edge[1],.32,.37,SLATE)
    for sign in (-1,1):
        for a,b,dt in [(.02,.61,SLATE),(.61,1.15,CEMENT),(1.15,1.42,AMBER),(1.42,2.4,CEMENT),(2.4,2.51,INK)]:
            band(detail,at(sign*(panel-.032),a),at(sign*(panel-.032),b),dt,st=s)
        for off in (.08,.19):
            band(detail,at(sign*(panel-.1),2.56+off),at(sign*(panel-.1),2.62+off),IRON,st=s)
        band(coarse,at(sign*(panel-.4),.192),at(sign*panel,.192),CEMENT,st=s)
        band(coarse,at(sign*(panel-.4),-.16),at(sign*(panel-.4),.192),SLATE,st=s)
        inside=at(sign*(panel-.06),0.)
        contacts.span(inside[:-1,[0,2]],inside[1:,[0,2]],.67,
                      inside[:-1,1]-2.,inside[:-1,1]+13.,MASONRY)
        lights=at(sign*2.83,6.52)
        band(detail,lights,at(sign*2.83,6.68),IRON,st=s)
        beams(detail,lights[:-1:4],lights[1::4],.215,.123,LIGHT)
        dots=inside[2::3]+UP*.82-xyz(sign*r.side[idx][2::3]*.16,0.)
        beams(detail,dots-UP*.092,dots+UP*.092,.122,.11,WHITE)
        # Buttresses keep both portal returns closed from an oblique angle.
        for end in (0,-1):
            p=r.p[idx[end]]
            yaw=np.arctan2(r.fwd[idx[end],1],r.fwd[idx[end],0])
            outward=r.side[idx[end]]*sign
            q=p+outward*(panel+2.)
            y=r.y[idx[end]]-1.
            cuboids(coarse,q,yaw,y,2.83,4.0,10.96,CEMENT,True)
            cuboids(coarse,p+outward*(panel+1.93),yaw,y+9.64,3.8,4.5,1.32,SLATE)
            contacts.add(q,1.4,2.0,y,11.,yaw,MASONRY)
            cuboids(detail,p+outward*(panel+.73),yaw,y+.28,3.11,.99,4.27,paint("d0ab58",8))
    # Cap extends back into exposed valley rock. Its crest varies on two
    # frequencies. The wider, stepped aprons are closed collision volumes.
    span_dist=np.minimum(s-s[0],s[-1]-s)
    collar=ease(span_dist/28.)
    rock_cut(r,idx,panel,coarse,contacts)
    for sign in (-1,1):
        width=2.4+collar*11.4
        qa=r.p[idx]+r.side[idx]*sign*(panel+.5*width)[:,None]
        contacts.span(qa[:-1],qa[1:],width[:-1]+.5, np.minimum(r.y[idx]-4.,altitude(qa)-3.)[:-1],
                      r.y[idx[:-1]]+27.,MASONRY,.32)


def runway_lamps(r,detail):
    s=r.s[::9]
    for side in (-1,1):
        p=segment_points(s,r,(r.width*.5+1.05)*side)
        beams(detail,p,p+UP*.32,.128,.145,AMBER)
        beams(detail,p+UP*.32,p+UP*.43,.21,.21,LIGHT,n=6)
    for sign in (0,1):
        p=segment_points(r.length*sign,r,np.linspace(-26.,26.,19))
        beams(detail,p,p+UP*.2,.211,.211,GREEN if sign==0 else RED,n=5)


def main(cache):
    cache.mkdir(parents=True,exist_ok=True)
    net=RoadZone()
    ink,detail,masonry,rails=Blocks(352),Blocks(224),Blocks(720),Blocks(320)
    contacts=Bounds()
    for r in roads.values():
        paint_lines(ink,r,net)
        if r.arch.any():bridge(r,net,masonry,detail,contacts)
        if r.hole.any():tunnel(r,net,masonry,detail,contacts)
        if r.kind=='runway':runway_lamps(r,detail)
        safety_rails(r,net,detail,rails,contacts)
    contacts.save(cache/'road.npy')
    contact_pack([cache/x for x in ('road.npy','buildings.npy','furniture.npy','flora.npy') if (cache/x).is_file()])
    for name,obj in [('lines',ink),('rail',rails),('civil',masonry),('roadkit',detail)]:
        obj.save(name)


if __name__=="__main__":
    cli=argparse.ArgumentParser()
    cli.add_argument('cache',type=Path)
    main(cli.parse_args().cache)
