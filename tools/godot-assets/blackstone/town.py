"""Placement plan for the Blackstone works, air club, dam and colliery.

Anchor points belong to the same drawing as roadbook. Fit each footprint on
the actual terrain and reject intersection with a carriageway before export.
"""
import json
import math
import argparse
from collections import Counter,defaultdict
from construction import (np, Path, DEST, HALF, xz, xyz, uv, Bounds, frame, mapped,
    roads, unit, left, RoadZone, contact_pack, altitude, bed, places, paint, Blocks, cuboids)
from roadbook import GAME

# Footprints include roofs, overhangs and eaves. Special colliders are narrower.
SIZE={"BlueHall":(32.,56.,14.),"Northlight":(28.,49.,12.),"ColdStore":(20.,40.,11.),
    "JetBay":(60.,57.,20.),"Strip":(37.,31.,15.),"Dispatch":(31.,22.,14.),
    "Transfer":(67.,44.,18.),"Reservoir":(22.,22.,16.),"Kiln":(11.,11.,70.),
    "BatchPlant":(17.,13.,31.),"Charge":(44.6,23.2,6.6),"Pylon":(5.,1.4,12.),
    "Tower":(18.,18.,39.),"Trainer":(13.2,10.4,4.),"Hauler":(5.5,9.7,5.54),
    "Digger":(4.5,10.4,5.37),"Skeleton":(38.1,26.1,23.4),"Bent":(4.,15.4,20.),
    "TowerCrane":(8.1,8.1,52.),"Belt":(3.84,31.2,13.),"Shack":(12.6,10.4,5.4),
    "Pier":(3.5,19.5,.9),"Boat":(2.81,7.88,2.),"Club":(44.,19.4,11.),
    "Bleachers":(23.6,9.8,9.),"OilGate":(30.7,2.51,10.)}
for tint in ['Red','Blue','Teal','Ivory']:SIZE['Freight'+tint]=(2.5,12.3,2.57)
SIZE.update({
    "Reformer":(23.6,28.8,25.), "Cooling":(18.9,37.5,11.55),
    "TankFarm":(15.1,22.4,6.), "Flatbed":(3.55,14.24,4.5),
    "Pipeline":(30.2,5.5,11.3), "Woodpile":(3.49,8.7,2.1),
    "Cable":(4.96,5.12,2.46), "Pallet":(2.85,2.43,2.016),
    "Drums":(2.42,1.81,1.2), "Sections":(4.44,8.57,3.43),
    "Bundle":(1.524,1.524,1.28), "GarageTent":(12.88,11.34,5.15),
    "Beacon":(2.96,2.96,14.82),"SkidTrailer":(3.81,12.41,4.36),
    "Scrap":(5.58,12.94,5.31), "Feeder":(8.5,8.,20.82), "Forklift":(1.7,4.98,3.0),
    "Marshal":(2.42,5.26,2.38),"Tractor":(3.14,20.18,4.26),"Tanker":(3.14,20.18,3.88)
})
spawns=np.stack([np.asarray(s['at'])[[0,2]] for s in __import__('roadbook').sites])
ROAD=RoadZone()


# Model-local X/Z, full width/depth, lower and upper faces in metres.
# The same profiles place the runtime yard equipment (yards.gd).
CONTACTS=json.loads((GAME/'data/blackstone_contacts.json').read_text(encoding='utf-8'))


class Lot:
    def __init__(self):
        self.items=defaultdict(list)
        self.titles=[]
        self.hard=Bounds()
        self.rpl=[]
        self.areas=defaultdict(list)
        self.empty=[]
        self.decks=Blocks(420)
        self.stock=Counter()
        self.rand=np.random.default_rng(954413)
        self.custom=[]

    def occupied(self,p,yaw,w,d,room=1.):
        # SAT on horizontal axes. Occupies the whole space of the module
        # including a service margin, even when the centre is driveable.
        if not self.rpl:return False
        x,z=np.floor(p/96.).astype(int)
        candidates=[entry for row in range(z-1,z+2) for col in range(x-1,x+2)
                    for entry in self.areas[col,row]]
        if not candidates:return False
        dims=np.array([w*.5,d*.5])+room
        axes=frame(yaw)
        for q,u,extent in candidates:
            matrix=np.abs(axes@u.T)
            sep=np.abs(axes@(p-q))-dims-matrix@extent
            if sep.max()>0.:continue
            if (np.abs(u@(p-q))-extent-matrix.T@dims).max()>0.:continue
            return True
        return False

    def hit(self,name,p,yaw,y,w,d,h):
        def pillar(x,z,width,depth,base=-.9,height=h+.87):
            self.hard.add(mapped(p,yaw,x,z),width*.5,depth*.5,y+base,height,yaw)
        profile='Freight' if name.startswith('Freight') else 'Tractor' if name=='Tanker' else name
        if profile in CONTACTS:
            for x,z,width,depth,low,high in CONTACTS[profile]:
                pillar(x,z,width,depth,low,high-low)
        elif name=='BatchPlant':
            # Leave the drive-through aisle under the twin hoppers clear.
            for x in (-4.2,4.2):
                for z in (-2.7,2.7):
                    pillar(x,z,5.72,.32,-.96,10.63)
                pillar(x,0.,7.8,7.8,3.8,27.2)
            pillar(0,5.55,.97,.4,-1.1,35.)
        elif name=='Pipeline':
            for k in (-1,1):
                for edge in (-1,1):pillar(14.5*k,2.21*edge,1.21,1.27)
                pillar(14.5*k,0,.62,4.63,.93,6.49)
            pillar(0,0,w,d,8.48,2.8)
        elif name=='GarageTent':
            for k in (-1,1):pillar(6.26*k,0,.68,11.4)
            pillar(0,0,w,d,3.04,2.1)
        elif name=='Cooling':
            for x in (-7.92,0.,7.92):
                for z in range(-16,17,8):
                    pillar(x,z,.51,.54,-.48,7.56)
                    if z<16:
                        # The diagonal stay reaches roof height after ~2 m.
                        pillar(x,z+1.,.23,2.,.16,1.62)
            pillar(0,0,17.65,36.69,6.52,4.8)
        elif name=='Beacon':pillar(0.,0.,2.83,2.83)
        elif name=='Charge':
            for dx in [-15.,-5.,5.,15.]:pillar(dx,0.,2.05,14.89,height=6.9)
        elif name=='OilGate':
            for s in [-1,1]:pillar(s*14.37,0.,1.92,2.68,height=9.6)
        elif name=='Skeleton':
            for x in range(-18,19,9):
                for z in (-12.,0.,12.):pillar(x,z,1.81,1.81)
            pillar(-13.5,-5.,6.76,8.31)
            pillar(0,0,w,d,4.32,19.)
        elif name=='Bent':
            pillar(0.,0.,6.09,7.1)
            pillar(0.,0.,w,d,15.,5.)
        elif name=='Belt':
            for z in (-12.19,12.19):pillar(0,z,3.28,.741,-12.,14.)
            pillar(0,0,3.46,31.2,-.18,2.5)
        elif name=='Feeder':
            for x in (-3.1,3.1):
                for z in (-3.046,3.046):pillar(x,z,1.34,1.22)
            pillar(0.,0.,4.14,4.14)
            pillar(0.,.0,w,d,10.38,8.3)
        elif name in ['BlueHall','JetBay']:
            # The shed dimensions in SIZE include roof eaves. Cars meet
            # the doorway and its yellow uprights, not the roof projection.
            side,face=(15.5,27.) if name=='BlueHall' else (29.5,27.5)
            for s in (-1.,1.):
                pillar(s*(side-.4),0.,1.18,face*2+.24)
                for end in (-1,1):
                    pillar(s*(side+4.8)*.5,end*(face-.09),side-4.8,.74)
                    pillar(s*4.87,end*(face+.14),.44,.34,-.12,6.63)
            pillar(0,0,w,d,6.49,h-6.49)
        elif name in ('Northlight','ColdStore','Strip','Transfer','Club'):
            width,depth={'Northlight':(27.4,47.78),'ColdStore':(19.4,38.78),
                         'Strip':(36.4,29.78),'Transfer':(66.,43.26),'Club':(41.24,16.9)}[name]
            pillar(0.,0.,width,depth)
        elif name=='Kiln':self.hard.cylinder(p,5.14,y-2.4,h+2.4)
        elif name=='Reservoir':self.hard.cylinder(p,10.52,y-2.4,h+2.4)
        elif name=='Tower':pillar(0.,0.,13.72,13.72)
        elif name=='Pier':pillar(0.,0.,w,d,-1.8,2.12)
        elif name=='Dispatch':
            pillar(0.,0.,30.6,16.6)
            for s in (-1,1):
                for x in (-3.13,3.13):pillar(x,11.06*s,.27,.27,-.48,4.24)
                pillar(0.,9.67*s,7.13,3.66,3.31,.53)
        else:pillar(0.,0.,w-.05,d-.08)

    def put(self,name,p,deg=0.,height=None,passage=False,check=True,room=1.6,
            margin=2.7,relief=None,allow_grass=True):
        w,d,h=SIZE[name]
        yaw=np.deg2rad(deg)
        n=max(3,round(w/6)+1)
        m=max(3,round(d/6)+1)
        chart=mapped(p,yaw,np.linspace(-.5,.5,n)[:,None]*w,np.linspace(-.5,.5,m)*d)
        sample=chart.reshape(-1,2)
        ground=altitude(sample)
        y=float(np.median(ground)) if height is None else height
        inclined=relief if relief is not None else (.47 if h<6 else 1.15)
        if check:
            if self.occupied(p,yaw,w,d,room):return False
            if np.ptp(ground)>inclined or np.any(bed(sample)[:,2]>.5):return False
            if not allow_grass and np.any((bed(sample)[:,0]%16)>3):return False
            if not passage and ROAD.margin(sample,search=40.).min()<margin:return False
            if np.min(np.linalg.norm(sample[:,None]-spawns[None],axis=-1))<5.2:return False
        gain=float(self.rand.uniform(.866,1.072))
        self.stock[name]+=1
        self.items[name].append([round(float(x),4) for x in [p[0],y,p[1],yaw,gain]])
        self.rpl.append((p,frame(yaw),np.asarray([w,d])*.5))
        self.areas[tuple(np.floor(p/96.).astype(int))].append(self.rpl[-1])
        self.hit(name,p,yaw,y,w,d,h)
        return True

    def place(self,name,x,z,deg,shift=26,**opts):
        p=xz((x,z))
        for a,b in self.nearby(shift):
            if self.put(name,p+[a,b],deg,**opts):return True
        self.empty.append((name,x,z))
        return False

    @staticmethod
    def nearby(radius):
        yield (0.,0.)
        for rad in np.arange(4,radius+1,4):
            for t in np.arange(14)*.4487989505:
                yield (rad*np.cos(t),rad*np.sin(t))

    def along(self,name,street,x,z,flip=False,facing=0.,offset=0.,**opts):
        r=roads[street]
        i=r.closest(x,z)
        p=r.p[i]+r.side[i]*offset
        angle=np.rad2deg(np.arctan2(-r.fwd[i,0],r.fwd[i,1]))
        return self.put(name,p,angle+facing+180*flip,**opts)

    def stack(self,x,z,deg,columns,rows=2,stories=2,space=3.14):
        colours=['Red','Blue','Teal','Ivory']
        p=xz((x,z))
        for i in range(columns):
            for j in range(rows):
                q=mapped(p,np.deg2rad(deg),(i-.5*(columns-1))*space,(j-.5*(rows-1))*13.21)
                name='Freight'+self.rand.choice(colours)
                if self.put(name,q,deg,room=.3,margin=1.37,relief=.245):
                    last=self.items[name][-1]
                    for level in range(1,stories):
                        if self.rand.uniform()<.36:break
                        typ='Freight'+self.rand.choice(colours)
                        self.items[typ].append([last[0],round(last[1]+2.565*level,3),*last[2:]])
                        self.stock[typ]+=1

    def works(self):
        # The gate at (285,633) is centred and tangent to a bowed alley.
        self.along('BlueHall','through',285,633,offset=-3.29,facing=-.47,check=False)
        self.place('Charge',766,710,0.,0)
        self.place('Pylon',747,726,0,9)
        self.place('ColdStore',787,716,90.,13)
        self.place('Dispatch',748,696,0.,12)
        for x,z,d in [(435,719,178),(401,687,0),(652,581,-76),(781,607,0),(589,606,0)]:
            self.place('Dispatch',x,z,d)
        for x,z,d in [(408,575,-7),(628,678,-7),(503,638,12),(794,648,181),(599,555,91)]:
            self.place('Transfer',x,z,d,49)
        for x,z in [(331,635),(343,635),(355,635),(331,619),(344,619),(358,618),
                    (498,605),(517,604),(645,640),(653,640),(667,638),(570,685),(580,685)]:
            self.place('Reservoir',x,z,0,19)
        for x,z in [(643,615),(489,578),(506,576),(580,567),(577,586),(308,689),(355,563)]:
            self.place('Kiln',x,z,0,17)
        for x,z in [(446,607),(571,625),(586,627),(415,709),(273,634),(640,606),(358,639)]:
            self.place('BatchPlant',x,z,-6,16)
        for x,z,d,key in [(344,577,-93,'Northlight'),(362,587,-94,'ColdStore'),
                    (296,618,85,'Northlight'),(275,617,85,'ColdStore'),(344,685,84,'BlueHall'),
                    (349,709,89,'ColdStore'),(402,622,-6,'ColdStore'),(421,621,-6,'ColdStore'),
                    (437,631,7,'Northlight'),(452,684,0,'ColdStore'),(409,714,-10,'ColdStore'),
                    (435,666,90,'Northlight'),(415,696,-1,'BlueHall'),(391,681,0,'ColdStore'),
                    (490,557,-8,'Northlight'),(548,558,-4,'BlueHall'),(605,565,92,'ColdStore'),
                    (522,601,-9,'Northlight'),(532,606,-7,'ColdStore'),(524,645,1,'BlueHall'),
                    (510,709,-7,'Northlight'),(496,714,-6,'Northlight'),(530,715,0.,'ColdStore'),
                    (553,719,-1,'BlueHall'),(575,724,1,'Northlight'),(597,720,-2,'Northlight'),
                    (563,668,91,'BlueHall'),(592,672,1,'ColdStore'),(628,597,90,'BlueHall'),
                    (651,562,90,'Northlight'),(650,662,-8,'Northlight'),(669,661,-8,'BlueHall'),
                    (671,623,3,'ColdStore'),(660,708,1,'Northlight'),(737,605,-4,'ColdStore'),
                    (733,624,-4,'ColdStore'),(733,643,-4,'ColdStore'),(733,662,-4,'ColdStore'),
                    (788,616,0,'Northlight'),(802,616,0,'Northlight'),(815,616,0,'ColdStore'),
                    (804,664,86,'BlueHall'),(726,657,0.,'ColdStore'),(705,595,87,'Northlight')]:
            self.place(key,x,z,d,27)
        for x,z,n,d in [(327,696,11,-4),(352,721,13,-95),(423,662,9,-91),
                           (575,644,16,83),(644,710,15,-9),(644,722,16,-7),(461,726,10,89),
                           (529,567,6,0),(744,634,8,3),(692,571,10,-8),(398,571,18,0),
                           (571,609,9,-8),(512,668,13,93),(655,551,13,89),(489,630,9,-3),
                           (332,667,11,0),(326,716,11,0),(818,635,7,-4)]:
            self.stack(x,z,d,n,3,3)

    def airclub(self):
        self.place('Tower',938,748,0.,13)
        self.place('Dispatch',925,778,-19.,24)
        self.place('ColdStore',939,779,-19.,28)
        self.place('ColdStore',1217,701,-19.,30)
        for x,z,a in [(1129,603,78),(1173,592,72),(1201,599,72),
                      (1176,633,72),(1210,635,75),(1239,676,78)]:
            self.place('JetBay',x,z,a,35)
        for x,z,a in [(928,760,-18),(929,810,-24),(952,803,-24),(971,797,-24),
                      (1197,649,72),(1219,655,72),(1258,676,-4),(1260,694,-4),
                      (1161,621,72),(1142,609,72)]:
            self.place('Strip',x,z,a,30)
        for x,z,a in [(944,765,-19),(947,770,-26),(951,797,-126),(1150,646,131),
                      (1161,652,115),(1113,632,109),(1184,626,-73),(1139,595,-160),
                      (1238,695,78),(1262,703,19),(963,811,144),(1174,610,193)]:
            self.place('Trainer',x,z,a,19)

    def pits(self):
        # A continuous belt with overlapping bearing flanges. Never search
        # for individual spans; both towers and every pier share one axis.
        # Keep the east hopper feet outside the full pit-entry carriageway.
        start=xz((268,473))+[0.,-5.2]
        for m in range(3):
            assert self.put('Belt',start+[31.16*m,0.],90.,height=24.32,check=False)
        for t in (-17.28,79.67):
            assert self.put("Feeder",start+[t,.0],90.,height=13.,check=False)
        self.place("BatchPlant",253,474,90.,19,relief=1.4)
        self.place("BatchPlant",249,474,90.,18,relief=1.4)
        self.place("ColdStore",287,486,91.,20,relief=.79)
        for name,x,z,a in [('Digger',263,475,-128.),('Digger',332,485,28.),('Digger',348,489,76.),
                ('Hauler',345,483,55.),('Hauler',271,491,212.),('Hauler',291,489,107.),
                ('Hauler',320,335,174.),('Shack',342,330,-93.),('Shack',350,486,19.),
                ('Shack',268,473,20.),('Hauler',184,471,26.)]:
            self.place(name,x,z,a,22,relief=.33 if name!='Shack' else 1.49)
        for name,x,z,a in [('Skeleton',104,814,12.),('Skeleton',117,800,102.),('TowerCrane',114,815,34.),
                ('Shack',88,809,90.),('Digger',118,831,34.),('Hauler',122,821,45.),
                ('Hauler',103,778,-84.),('Hauler',94,778,-84.),('Digger',108,775,59.),
                ('Digger',219,918,88.),('Hauler',188,930,-148.),('Shack',221,897,133.),
                ('TowerCrane',208,928,-34.),('Digger',237,950,138.),('Shack',211,944,144.)]:
            self.place(name,x,z,a,29,relief=.41 if name in ('Digger','Hauler') else 1.48)
        # Derelict viaduct. The open gaps straddle the graded gravel track.
        for i in range(13):
            self.place('Bent',120+i*12.,804+i*12.7,-28.,15,margin=2.3,relief=1.62)
        self.stack(197,898,-30.,7,2)
        self.stack(89,791,7.,6,2)

    def club(self):
        self.along('OilGate','s-ribbon',725,773,check=False)
        self.along('OilGate','clover',516,863,check=False)
        self.place('Club',511,754,-7,26)
        self.place('Club',561,751,-12,28)
        self.place('BlueHall',484,755,87,27)
        self.place('Shack',650,861,75,31,relief=.58)
        for tag,x,z,k in [('clover',446,780,-1),('clover',430,784,-1),
                              ('clover',464,779,-1),('s-ribbon',791,771,-1),
                              ('s-ribbon',802,774,-1),('clover',681,850,-1),
                              ('clover',424,848,-1),('clover',664,905,-1),
                              ('s-ribbon',753,846,-1),('s-ribbon',816,928,-1)]:
            r=roads[tag]
            i=r.closest(x,z)
            angle=np.rad2deg(np.arctan2(r.fwd[i,1],r.fwd[i,0]))+(180. if k>0 else 0.)
            p=r.p[i]+r.side[i]*(r.width*.5+14.)*k
            a,b=uv(p)
            self.place("Bleachers",a,b,angle,12,margin=3.0,relief=.7)
        self.stack(521,760,-9.,6,2,2)

    def shore(self):
        for x,z,a in [(897,407,-90.),(903,402,-76.),(919,414,-104.),(924,419,-106.),
                     (909,392,-90.),(852,419,109.),(844,415,130.),(835,423,25.),
                     (767,348,42.),(596,35,0.),(362,122,0.),(1083,536,-144.)]:
            self.place('Shack',x,z,a,31,relief=.77)
        pier=xz((936,424))
        self.put('Pier',pier,-84.,height=10.62,check=False)
        self.put('Pier',mapped(pier,math.radians(-84.),0.,-19.35),-84.,height=10.62,check=False)
        self.put('Pier',mapped(pier,math.radians(-84.),0.,19.35),-84.,height=10.62,check=False)
        self.put('Pier',mapped(pier,math.radians(-84.),0.,30.73),6.,height=10.62,check=False)
        self.put('Boat',mapped(pier,math.radians(-84.),4.,17.),102.,height=10.06,check=False)
        for x,z,t in [(967,419,129.),(1031,464,232.),(1015,426,-25.),(1182,358,67.),(1192,459,139.)]:
            p=xz((x,z))
            if bed(p)[2]>90:self.put("Boat",p,t,height=10.095,check=False)

    def process_lines(self):
        for name,x,z in [('stack',547,635),('silos',569,697),
                           ('freight',391,658),('mill',404,603),('mill',543,582),
                           ('eastmill',614,629),('switchyard',313,617),
                           ('machine-shop',760,648),('core',510,625),('storage',576,541)]:
            r=roads[name]
            i=r.closest(x,z)
            for k in (0,-3,3,-7,7,-11,11):
                m=max(1,min(len(r.s)-2,i+k))
                p=r.p[m]
                yaw=np.arctan2(-r.fwd[m,0],r.fwd[m,1])
                feet=mapped(p,yaw,np.asarray([-14.5,14.5])[:,None],np.array([-2.21,2.21]))
                if ROAD.margin(feet).min()<2.75:continue
                if self.put("Pipeline",p,math.degrees(yaw),passage=True,room=2.):break
        # Additional industrial lines share the axes of their loading streets.
        # Leave the central skid courtyards, the forecourt and access routes open.
        for start,end,theta,types,nz in [
            ((279,556),(347,595),-4,("Cooling","BlueHall","TankFarm","Reservoir"),2),
            ((384,569),(461,598),-7,("Transfer","Cooling","Reformer"),2),
            ((474,541),(658,575),-6,("Northlight","Cooling","ColdStore","Reformer"),2),
            ((317,607),(374,642),0,("TankFarm","Reformer","TankFarm","Reservoir"),3),
            ((463,586),(655,623),-5,("Reservoir","TankFarm","Cooling","Reformer"),2),
            ((420,661),(458,722),0,("ColdStore","Northlight","BlueHall"),2),
            ((393,609),(452,644),-8,("Reformer","Cooling","Flatbed","TankFarm"),2),
            ((486,627),(586,655),2,("Reformer","TankFarm","Reservoir","ColdStore"),2),
            ((547,668),(605,692),4,("ColdStore","Transfer","Reformer"),2),
            ((628,625),(681,695),0,("Cooling","Reformer","TankFarm","Northlight"),3),
            ((710,591),(744,657),87,("ColdStore","Cooling","BlueHall"),3),
            ((781,600),(822,668),0,("ColdStore","BlueHall","Transfer"),3),
            ((500,702),(641,727),-5,("Northlight","BlueHall","Cooling","TankFarm"),1),
            ((361,674),(407,717),85,("Reformer","ColdStore","TankFarm"),2)]:
            for i,x in enumerate(np.linspace(start[0],end[0],int((end[0]-start[0])/14)+1)):
                for j,z in enumerate(np.linspace(start[1],end[1],nz)):
                    kind=types[(i+j*3)%len(types)]
                    if not self.place(kind,x,z,theta,10,room=4.8,margin=5.1):
                        self.place("TankFarm",x,z,theta+90,5,room=3.1,margin=4.2)
        for key,x0,z0,bearing,n,space in [('Flatbed',457,601,6,9,5.4),('Flatbed',644,683,0,9,6.53),
            ('Flatbed',298,686,0,6,5.8),('Flatbed',590,592,-83,9,5.44),
            ('Flatbed',739,657,0,9,5.73),('Flatbed',397,681,86,14,5.66),
            ('Flatbed',791,677,179,8,6.33),('Cable',407,603,-6,9,6.31),
            ('GarageTent',543,760,-9,4,14.2),('GarageTent',528,747,3,7,14.3),
            ('GarageTent',541,776,0,11,14.3),('GarageTent',645,820,-18,4,14.2),
            ('GarageTent',738,781,0,4,14.2),('GarageTent',938,781,-21,4,13.7),
            ('GarageTent',1117,643,70,6,14.8),('GarageTent',452,759,0.,4,14.),
            ('Flatbed',1133,645,72,8,5.42),('Flatbed',950,746,-21,7,5.3),
            ('ColdStore',1189,626,70,5,25.9),('Strip',946,797,-24,4,38.2),
            ('Beacon',1132,821,-24,1,1.),('Beacon',1003,581,-24,1,1.),('Beacon',1151,908,-24,1,1.),
            ('Beacon',1075,647,-24,1,1.),('Beacon',965,747,-24,1,1.)]:
            origin=xz([x0,z0])
            for i in range(n):
                if n>5 and i%7==3:continue
                p=mapped(origin,np.deg2rad(bearing),space*(i-.5*(n-1)),0.)
                self.put(key,p,bearing,room=.77,margin=2.8,relief=.56)
        for key,x,z,yaw in [('Reformer',585,577,-5),('Reformer',504,689,-1),
            ('Cooling',637,578,-6),('Cooling',592,580,80),('TankFarm',511,687,0),
            ('GarageTent',538,759,0.),('Beacon',967,776,0.),('SkidTrailer',489,770,-91.),
            ('SkidTrailer',102,812,12.),('SkidTrailer',230,944,-30.),
            ('SkidTrailer',342,490,82.),('SkidTrailer',536,750,7.)]:
            self.place(key,x,z,yaw,48,room=2.1,margin=3.5)

    def fleet(self):
        # Vehicles are parked beside service doors. The throat of a
        # drive-through bay and the swept area of the petrol station stay free.
        rng=np.random.default_rng(625179)
        assignments={
            "JetBay":("Marshal","Tanker","Forklift"),"Strip":("Marshal","Forklift"),
            "Reservoir":("Tanker",),"ColdStore":("Tractor","Forklift"),
            "Transfer":("Tractor","Tractor","Forklift"),"BlueHall":("Forklift","Marshal"),
            "Northlight":("Tractor","Forklift"),"Kiln":("Tanker",),"Dispatch":("Marshal","Marshal"),
            "Skeleton":("Marshal","Forklift"),"Club":("Marshal",),"BatchPlant":("Tanker",)}
        for k,options in assignments.items():
            w,d,_=SIZE[k]
            for x,y,z,yaw,gain in self.items[k]:
                for tag in options:
                    if rng.random()<.196:continue
                    for i in range(7):
                        long=tag in ["Tractor","Tanker"]
                        dx=rng.choice([-1,1])*(w*.5+rng.uniform(3.6,8.74))
                        p=mapped(np.array([x,z]),yaw,dx,rng.uniform(-.358,.358)*d)
                        deg=np.rad2deg(yaw)+rng.uniform(-1.6,1.6)+rng.choice([0,180] if long else [0,90,180,270])
                        if self.put(tag,p,deg,margin=4.61,relief=.156 if long else .12,room=1.116):break

    def scraps(self):
        rng=np.random.default_rng(1907)
        for x,z,d,n in [(111,806,13,16),(122,780,11,8),(80,799,12,16),(128,783,-31,10),
                        (205,919,-33,24),(221,927,-31,18),(176,925,-30,14),(247,949,-30,9),
                        (248,472,4,12),(292,486,81,12),(330,485,3,11),(338,332,5,7)]:
            for i in range(n):
                tag=rng.choice(['Sections','Scrap','Cable','Sections','Scrap','Scrap','Pallet',
                                 'SkidTrailer','Drums','Digger','Flatbed'] if z>600 else
                                ['Sections','Cable','Drums','Hauler','Pallet','Digger','Drums','Scrap'])
                p=mapped(xz((x,z)),np.deg2rad(d),rng.uniform(-46.,46.),rng.uniform(-42.,42.))
                self.put(tag,p,d+float(rng.choice([0,0,90,90,180]))+rng.uniform(-4,4),
                    room=1.1,margin=3.1,relief=.54)
        for k in ("Shack","ColdStore","Northlight","Transfer","Reformer","Reservoir","Club",
                  "BlueHall","JetBay","Cooling","BatchPlant","SkidTrailer","Strip","GarageTent"):
            for x,y,z,yaw,gain in self.items[k]:
                w,d,_=SIZE[k]
                for i in range(7):
                    side=rng.choice([-1,1])
                    dx,dz=(side*(w*.5+rng.uniform(3.,7.)),rng.uniform(-d*.41,d*.41)) if i<4 else (rng.uniform(-w*.5,w*.5),side*(d*.5+rng.uniform(3.,6.)))
                    if k in ["BlueHall","JetBay","GarageTent"] and abs(dx)<7.:continue
                    p=mapped(np.array([x,z]),yaw,dx,dz)
                    tag=rng.choice(["Pallet","Drums","Drums","Cable","Pallet","Flatbed","Pallet"] if k not in ["Club","GarageTent"] else ["Pallet","Drums","Bundle","Bundle"])
                    self.put(tag,p,np.rad2deg(yaw)+rng.uniform(-6.,6.),room=.41,margin=2.9,relief=.26)
        for path in ["logging","pines","river-road","timberline","reed-gate","basin"]:
            r=roads[path]
            for i in range(14,len(r.s)-18,57):
                k=rng.choice([-1.,1.])
                angle=math.degrees(np.arctan2(-r.fwd[i,0],r.fwd[i,1]))
                for n in range(4):
                    p=r.p[i]+k*r.side[i]*(r.width*.5+5.+n*1.72)
                    if self.put("Woodpile",p,angle,margin=2.2,relief=.75):break
        for path in ("clover","s-ribbon","hairpin","diagonal"):
            r=roads[path]
            for s in np.arange(19.,r.length-21.,34.5):
                i=np.searchsorted(r.s,s)
                k=np.sign(r.cam[i]) or 1.
                ang=math.degrees(np.arctan2(r.fwd[i,1],r.fwd[i,0]))
                for d in (0,1.6,3.2,4.8):
                    p=r.p[i]+r.side[i]*k*(r.width*.5+4.)+r.fwd[i]*d
                    if bed(p)[0]%16>2:self.put("Bundle",p,ang,room=.05,margin=2.,relief=.421)

    def build(self,cache):
        self.works()
        self.airclub()
        self.pits()
        self.club()
        self.shore()
        self.process_lines()
        self.fleet()
        self.scraps()
        assert len(self.items)==len(SIZE),set(SIZE)-set(self.items)
        print('accepted',sum(self.stock.values()),'modules',self.stock)
        print('unfitted candidates',len(self.empty))
        print('lots',len(self.rpl))
        self.hard.save(cache/'buildings.npy')
        contact_pack([cache/x for x in ('road.npy','buildings.npy','furniture.npy','flora.npy') if (cache/x).is_file()])
        (GAME/'data/blackstone_sites.json').write_text(json.dumps(self.items,separators=(',',':'))+'\n',encoding='utf-8',newline='\n')


if __name__=="__main__":
    cli=argparse.ArgumentParser()
    cli.add_argument('cache',type=Path)
    Lot().build(cli.parse_args().cache)
