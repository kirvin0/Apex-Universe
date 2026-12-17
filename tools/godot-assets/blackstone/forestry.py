"""Plant communities, outcrops and lasting collision trunks for Blackstone.

All positions are derived from finished grade. The same transform is used
for the near mesh, far silhouette, solar footprint and physical trunk.
"""
from construction import *
import cv2
import argparse

G=np.random.default_rng(305194)
rand=G.random
strip=(HALF*2,HALF*2)
HEIGHT=np.array([17.4,20.2,17.,14.2,12.41,10.9,6.7,9.05])
BOLE=np.array([.297,.323,.351,.276,.233,.339,.232,.293])
RADIUS=np.array([3.015,2.77,3.65,2.873,3.84,4.52,3.25,3.33])
STONE=np.array([.826,.634,.715,.49,.384,.404,.22,.21])


def mosaic(m):
    return cv2.resize(G.normal(size=(m,m)).astype('f'),strip,interpolation=cv2.INTER_CUBIC)


def ix(p):
    x,z=np.floor(p+.5).astype('i4').T+HALF
    return (z.clip(0,N-1),x.clip(0,N-1))


def span(x,a,b):
    f=np.clip((x-float(a))/(b-a),0.,1.)
    return f*f*(3.-2.*f)


def cells(step,shake=.89):
    side=math.floor(4060./step)
    z,x=np.mgrid[:side,:side]
    return (xz2(x,z).reshape(-1,2)+.5+(rand((side*side,2))-.5)*shake)*step-step*side/2


def zone(p,c,a,b,tilt=0.):
    return np.linalg.norm(((p-xz(c))@frame(tilt).T)/[a,b],axis=-1)


def corridors(cache):
    # A safety margin measured from the road edge, including the shortcuts,
    # hard shoulders, plazas, hangars, tower feet and fence runs.
    mask=np.full(strip,255,'u1')
    for r in roads.values():
        trace=np.rint((r.p+HALF)*4.).astype('i4')
        cv2.polylines(mask,[trace],False,0,math.ceil(r.width),lineType=cv2.LINE_8,shift=2)
    for name in ('road','buildings','furniture'):
        shapes=np.load(cache/(name+'.npy'))
        rect=np.array([[-1,-1],[-1,1],[1,1],[1,-1]])
        for x,z,w,d,b,t,c,s,k in shapes:
            mat=np.array([[w*c,w*s],[-d*s,d*c]])
            poly=np.rint([x+HALF,z+HALF]+rect@mat).astype('i4')
            cv2.fillConvexPoly(mask,poly,0)
    for site in sites:
        x,_,z=site['at']
        cv2.circle(mask,(round(x)+HALF,round(z)+HALF),10,0,-1)
    return cv2.distanceTransform(mask,cv2.DIST_L2,5)


class Biome:
    def __init__(self,cache):
        self.cache=cache
        self.cover=field('soil','u1',4)[:,:,0]%16
        self.water=field('soil','u1',4)[:,:,2]
        self.h=field('altitude','<f')
        self.slope=np.hypot(*np.gradient(self.h))
        self.margin=corridors(cache)
        self.solids=Bounds()
        self.blocks=[]
        self.rooms=mosaic(31)*.72+mosaic(76)*.57+mosaic(205)*.32
        self.families=mosaic(68)+mosaic(27)*.62+mosaic(225)*.5
        self.surface=np.zeros(strip,'f')
        self.shade=np.zeros(strip,'f')
        self.occupied=np.zeros(strip,'u1')
        self.lake=cv2.distanceTransform((self.water==0).astype('u1'),cv2.DIST_L2,3)

    def canopy(self,p,bottom,tall,radius,pointed=False):
        # Slice the crown into nested ellipses; only the outermost silhouette
        # facing the sun is needed for the indirect and distant lighting.
        x,z=np.floor(p+.5).astype('i4').T+HALF
        for fraction in (1.,.72,.44,.17):
            visible=(1.-(.41 if pointed else .26)*fraction**1.67)
            q=np.rint(radius*fraction).astype('i4')
            for size in np.unique(q):
                take=q==size
                xs=x[take]
                zs=z[take]
                y=(bottom+tall*visible)[take]
                for dz in range(-size,size+1):
                    edge=int((size*size-dz*dz)**.5)
                    for dx in range(-edge,edge+1):
                        valid=(xs+dx>=0)&(xs+dx<N)&(zs+dz>=0)&(zs+dz<N)
                        lookup=(zs[valid]+dz,xs[valid]+dx)
                        np.maximum.at(self.surface,lookup,y[valid])
                        self.occupied[lookup]=255
                        np.maximum.at(self.shade,lookup,(.86 if pointed else 1.)*(1.15-.59*fraction))

    def plant(self,key,p,wide,tall,colour,angle=None,base=None,lean=0.,size=96,basis=None):
        count=len(p)
        if not count:return
        if angle is None:angle=rand(count)*math.tau
        if base is None:base=altitude(p)
        # Keep repeating values bit-identical to make the stream compressible.
        # Centimetre placement, 256 azimuths. Trunk pivots also used by physics.
        a=np.rint(angle*(256./math.tau))*(math.tau/256.)
        co=np.cos(a)
        si=np.sin(a)
        sx=np.rint(wide*100)*.01
        sy=np.rint(tall*100)*.01
        arr=np.zeros((count,16),'<f')
        arr[:,0]=co*sx
        arr[:,2]=-si*sx
        arr[:,4+1]=sy
        arr[:,8]=si*sx
        arr[:,10]=co*sx
        arr[:,1]=co*lean*sy
        arr[:,9]=si*lean*sy
        if basis is not None:arr[:,:12].reshape(-1,3,4)[:,:,:3]=basis
        arr[:,3:12:4]=np.rint(xyz(p,base)*100.)*.01
        arr[:,12:15]=np.rint(np.clip(colour,0.,1.)*255.)/255.
        arr[:,15]=np.rint(rand(count)*255)/255.
        # The three orthographic profiles share a batch across all species.
        # Keep the random draws above for deterministic survey and later rocks.
        if key.min()>=8 and key.max()<16:
            arr[:,15]=(key-8)/7.
            key=np.full(len(p),8)
        region=np.floor((p+HALF)/size).astype('i4')
        code=region[:,0]+64+256*(region[:,1]+64)+65536*key.astype('i4')
        order=np.argsort(code,kind='stable')
        data=arr[order]
        codes,start,n=np.unique(code[order],return_index=True,return_counts=True)
        for tag,i,m in zip(codes.tolist(),start.tolist(),n.tolist()):
            mesh=tag//65536
            cx=(tag%256-64+.5)*size-HALF
            cz=(tag//256%256-64+.5)*size-HALF
            self.blocks.append((mesh,cx,cz,size,m,data[i:i+m]))
        print("instances",count,"groups",len(codes))
        return arr

    def trees(self):
        p=cells(5.33,.79)
        hit=ix(p)
        typ=self.cover[hit]
        z=self.h[hit]
        wet=self.lake[hit]
        slope=self.slope[hit]
        dz=self.rooms[hit]
        pine=self.families[hit]
        forest=span(zone(p,(772,203),725,820,-.10),1.2,.7)
        fen=span(zone(p,(1205,164),478,510,.2),1.4,.74)
        airport=span(zone(p,(1089,721),466,788,-.48),1.1,.89)
        pit=span(zone(p,(300,432),660,473,.06),1.1,.74)
        urban=span(zone(p,(510,707),897,773),1.1,.86)
        scrub=span(wet,0.,34.)
        fit=np.array([0,0,0,.60,.83,.94,1.,.84,.045,.01,.32,.14,0])[typ]
        shore=span(zone(p,(1175,412),663,445,.13),1.19,.73)
        fit=np.where((shore>.58)&(wet>8.)&(typ==8),.486,fit)
        fit*=span(slope,.879,.49)*span(z,467.,371.)*span(self.water[hit],22,2.)
        fit*=span(self.margin[hit],1.72,5.9)*span(z,3.1,5.4)
        cluster=span(dz,-1.23,.74)
        highbelt=span(z,127.,203.)*span(z,371.,316.)
        foot=span(np.abs(p).max(axis=1),1670.,1970.)
        grove=span(zone(p,(547,829),704,473),1.116,.919)
        # Clustered stands and rock gardens around the pit, higher tree
        # line on the sheltered north flank, clear infield on the strip.
        pinebelt=span(z,55.,83.)*span(z,171.,142.)*pit
        limits=(1.-(.902-.227*grove)*urban)*(1.-airport)*(1.-.78*pit)*(1.-.63*fen)
        prob=fit*((.082+.79*cluster+.29*forest)*limits+(.29*highbelt+.41*foot+.44*pinebelt)*(.12+.88*cluster))
        prob+=fit*span(wet,44.,9.)*span(dz,.2,1.3)*.361*span(z,10.93,17.)
        # Large gravel lots and the pit are kept clear for heavy vehicles.
        prob*=np.where((typ==3)&(z<69.),np.where((pit+urban)>.36,0.,.122),1.)
        prob*=span(self.margin[hit],3.24,6.42)
        isle=((zone(p,(1013,363),49,34)<1.02)|(zone(p,(1296,376),130,97,.36)<1.04))&(z>11.)
        prob[isle]+=span(self.margin[hit][isle],3.24,6.42)*.49
        sand=(shore>.03)&(z<16.)&(typ==8)
        prob[sand]*=.076
        keep=rand(len(p))<prob
        p=p[keep]
        slight=rand(len(p))
        fir=pine[keep]*.67+z[keep]*.0055+forest[keep]*.58+.76+G.normal(0,.63,len(p))
        key=G.choice(4,len(p),p=[.31,.24,.23,.22])
        key[fir<.31]=np.where(slight<.71,4,5)[fir<.31]
        willow=((scrub[keep]<.6)&(forest[keep]<.7))|(fen[keep]>.65)
        key[willow]=np.where(slight<.21,7,np.where(slight<.78,6,4))[willow]
        key[rand(len(p))<.021]=7
        scale=G.uniform(.69,1.14,len(p))*(.83+.285*cluster[keep])
        scale*=np.where((rand(len(p))<.09)|(z[keep]>349.),.62,1.058)
        angle=rand(len(p))*math.tau
        lean=G.uniform(-.041,.041,len(p))
        # Deliberate sight cues for the unmarked north-east trail.
        path=roads["secret-willow"]
        j=path.closest(799,379)
        fork=path.p[j]+path.side[j]*5.85
        print("Forked pine",fork,"road delta",self.margin[ix(fork[None])])
        p=np.vstack([p,fork-path.fwd[j]*.17,fork+path.fwd[j]*.17])
        key=np.r_[key,1,1]
        scale=np.r_[scale,1.245,1.12]
        angle=np.r_[angle,math.atan2(*-path.fwd[j,::-1]),math.atan2(*path.fwd[j,::-1])]
        lean=np.r_[lean,.177,.196]
        tint=np.array([[.243,.38,.162],[.21,.344,.169],[.285,.401,.163],[.305,.398,.157],
                       [.47,.557,.182],[.342,.455,.157],[.311,.392,.159],[.434,.411,.321]])[key]
        autumn=span(self.families[ix(p)],.34,1.8)*np.isin(key,[4,5,6])
        tint+=autumn[:,None]*[.266,-.052,-.026]
        tint*=G.uniform(.77,1.21,len(p))[:,None]
        wide=scale*G.uniform(.956,1.201,len(p))
        base=altitude(p)-.09
        self.plant(key,p,wide,scale,tint,angle,base,lean,64)
        self.plant(key+8,p,wide,scale,tint,angle,base,lean,256)
        self.solids.cylinder(p,wide*BOLE[key]*.94,base-.64,scale*HEIGHT[key]*.68+1.23,TREE)
        self.canopy(p,base,scale*HEIGHT[key],RADIUS[key]*wide*.902,True)

    def skyline(self):
        # The watershed continues beyond the driveable map. The far stands
        # only need the profiles; no detailed mesh, physics or terrain state.
        raw=zstd.ZstdDecompressor().decompress((DEST/"massif.bsv").read_bytes())
        tax=np.frombuffer(raw,"u1").reshape(2048,2048,4)
        h=(tax[:,:,0].astype('f')+256.*tax[:,:,1])/25.
        slope=np.hypot(*np.gradient(ndi.gaussian_filter(h,.72),10.))
        step=8.51
        edge=int(3390/step)
        rows,cols=np.mgrid[-edge:edge,-edge:edge].astype("f")
        p=xz2(cols,rows).reshape(-1,2)
        p=step*(p+rand(p.shape))
        p=p[np.max(np.abs(p),axis=-1)>2061.]
        def sample(a):
            return ndi.map_coordinates(a,p.T[::-1]*.1+1024.,order=1,mode='nearest')
        s=sample(slope)
        y=sample(h)
        r=np.abs(p).max(axis=-1)
        w=span(r,2046.,2094.)
        y+=np.where(w<1.,(altitude(p)-y)*(1.-w),0.)
        local=sample(tax[:,:,2].astype("f"))
        cluster=sample(cv2.resize(G.normal(size=(217,217)).astype('f'),(2048,2048),interpolation=cv2.INTER_CUBIC))
        cluster+=.54*sample(cv2.resize(G.normal(size=(539,539)).astype('f'),(2048,2048),interpolation=cv2.INTER_CUBIC))
        fit=span(s,.786,.383)*span(y,561.,307.)*span(r,3364.,2677.)
        odds=fit*(.105+.878*span(cluster-.015*(local-121.),-1.11,1.58))
        keep=rand(len(odds))<odds
        p=p[keep]
        cluster=cluster[keep]
        y=y[keep]
        key=G.choice(4,len(p),p=[.3,.28,.18,.24])
        birch=(rand(len(p))<.124)&(y<179.)
        key[birch]=4
        tint=np.array([[.203,.313,.141],[.21,.362,.162],[.241,.369,.167],[.316,.381,.137],[.419,.519,.176]])[key]
        tint*=G.uniform(.68,1.162,len(p))[:,None]
        size=G.uniform(.757,1.28,len(p))*(.84+.24*span(cluster,-.49,1.64))
        self.plant(key+8,p,size*G.uniform(1.,1.41,len(p)),size,tint,base=y-.51,size=256)

    def rocks(self):
        p=cells(6.,.94)
        hit=ix(p)
        grade=self.slope[hit]
        z=self.h[hit]
        seam=self.rooms[hit]*.46+self.families[hit]*.55
        stone=np.isin(self.cover[hit],[3,4,8,9])
        wet=self.lake[hit]
        # Joint sets emerge in cliffs, talus, cut faces and rocky inlets.
        veins=span(seam,.33,1.39)
        threshold=span(grade,.24,.68)*span(grade,1.28,.75)*(.021+.39*veins)
        threshold+=span(wet,7.,.1)*span(z,2.1,5.1)*.115+stone*.0052
        scale=G.uniform(.46,2.05,len(p))+span(grade,.39,.87)*G.uniform(.1,2.74,len(p))
        ok=(self.margin[hit]>scale+1.15)&(self.water[hit]<140)&(self.occupied[hit]==0)
        ok&=(self.cover[hit]>=3)&(rand(len(p))<threshold)&((z>54.)|(wet<9.)|(grade>.45))
        p=p[ok]
        scale=scale[ok]
        # Smaller neighbouring blocks align with the exposed seam. They are
        # low and flat at the edge of a bank, tall and splintered up-slope.
        dz,dx=np.gradient(self.h)
        a=np.arctan2(-dx[ix(p)],dz[ix(p)])
        delta=scale[:,None]*perp(a)*G.uniform(-1.41,1.33,len(p))[:,None]
        new=p+delta
        check=ix(new)
        take=(self.margin[check]>scale+.85)&(self.occupied[check]==0)&(np.abs(new).max(axis=1)<2033.)&(self.water[check]<62)
        p=np.vstack([p,new[take]])
        scale=np.r_[scale,scale[take]*G.uniform(.213,.689,take.sum())]
        key=G.choice(4,len(p),p=[.28,.32,.24,.16])
        tall=scale*G.uniform(.69,1.22,len(p))
        path=roads["secret-willow"]
        j=path.closest(840,349)
        monolith=path.p[j]-path.side[j]*8.3
        print("Ford rock",monolith,"road delta",self.margin[ix(monolith[None])])
        p=np.vstack([p,monolith,monolith+path.fwd[j]*3.42])
        scale=np.r_[scale,3.52,1.44]
        tall=np.r_[tall,4.6,2.4]
        key=np.r_[key,0,2]
        angle=np.arctan2(dx[ix(p)],-dz[ix(p)])+G.uniform(-.627,.627,len(p))
        ochre=span(zone(p,(305,427),780,630),1.16,.83)
        tint=G.uniform(.72,1.08,len(p))[:,None]*([.657,.778,.93]+ochre[:,None]*[.308,.143,-.04])
        base=altitude(p)-tall*G.uniform(-.164,.089,len(p))
        self.plant(key+24,p,scale,tall,tint,angle,base,size=128)
        self.solids.add(p,scale*.887,scale*.588,base-tall*.571,tall*1.14,angle,BOX)
        self.canopy(p,base,tall*.56,scale*.91)

    def scrub(self):
        # Meadow islands, heather, ferns, fireweed, crushed aggregate and reeds.
        for start in range(4):
            p=cells(3.21,.98)
            hit=ix(p)
            side=self.margin[hit]
            grade=self.slope[hit]
            cover=self.cover[hit]
            water=self.water[hit]
            mask=self.rooms[hit]
            band=self.families[hit]
            under=self.shade[hit]
            shore=self.lake[hit]
            odds=span(band,-1.47,1.258)
            live=span(grade,.63,.184)*span(side,.12,2.6)
            grasses=np.isin(cover,[4,5,6,7])
            verge=span(side,8.,1.)
            edge=span(shore,6.,0.)*span(water,87,9)
            base=span(mask,-.74,1.34)
            plant=grasses*live*(.014+.103*base+.112*odds+.19*verge)
            cane=edge*live*(.12+odds*.38)*span(self.h[hit],9.85,11.86)
            talus=np.isin(cover,[3,4,8,9])*span(side,.0,1.07)*span(water,24.,.0)*(.018+.06*odds+.064*verge)
            keep=rand(len(p))<(plant+cane+talus)
            p=p[keep]
            key=G.choice([0,1,2],len(p),p=[.36,.41,.23])
            key[np.logical_and(odds[keep]>.8,rand(len(p))<.32)]=4
            shrub=((odds[keep]<.52)&(rand(len(p))<.36)&(side[keep]>1.459))|(under[keep]>.41)
            key[shrub]=G.choice([5,6,7],shrub.sum(),p=[.55,.265,.185])
            key[cane[keep]>.0]=G.choice([2,3],(cane[keep]>.0).sum(),p=[.21,.79])
            key[(talus[keep]>.0)&(cane[keep]==.0)]=G.integers(12,16,((talus[keep]>.0)&(cane[keep]==.0)).sum())
            key+=16
            tint=np.array([[.46,.501,.171],[.503,.539,.199],[.524,.536,.218],[.568,.518,.253],
                            [.604,.561,.263],[.354,.504,.14],[.378,.419,.146],[.282,.384,.147],
                            [.657,.604,.573]])[np.minimum(8,key-16)]
            tint*=G.uniform(.78,1.13,len(p))[:,None]
            tint+=(.19*(mask[keep]+1.54).clip(0,2.))[:,None]*[.35,-.056,-.052]
            scale=np.where(key>27,G.uniform(.038,.328,len(p)),G.uniform(.62,1.32,len(p)))
            self.plant(key,p,scale*G.uniform(.93,1.28,len(p)),scale,tint,size=64)

    def save(self):
        # Combine duplicate cell/mesh pairs. A GPU group is one region and
        # species; branch, leaf, flower and stem are drawn together.
        regions=defaultdict(list)
        for mesh,x,z,side,n,data in self.blocks:regions[mesh,x,z,side].append(data)
        index=[]
        buffers=[]
        count=0
        for key in sorted(regions):
            instances=np.concatenate(regions[key],axis=0)
            count+=len(instances)
            index.append(struct.pack("<IffII",*key,len(instances)))
            buffers.append(instances.tobytes())
        data=struct.pack("<I",len(index))+b"".join(index)+b"".join(buffers)
        write_blob(DEST/"bank.bsv",data)
        print("Total",count,"groups",len(regions),"packed",round((DEST/"bank.bsv").stat().st_size/1e6,2),"MB")
        self.solids.save(self.cache/'flora.npy')
        contact_pack([self.cache/x for x in ('road.npy','buildings.npy','furniture.npy','flora.npy')])
        np.savez(self.cache/'crown.npz',surface=self.surface,shade=self.shade)


if __name__=="__main__":
    cli=argparse.ArgumentParser()
    cli.add_argument('cache',type=Path)
    world=Biome(cli.parse_args().cache)
    world.trees()
    from talus import populate
    populate(world,cells,ix,span,zone)
    world.rocks()
    world.scrub()
    world.skyline()
    world.save()
