"""Sheet 10/A. Ground prototype in millimetres. Y up, nose along Z.
Lofted deck and cut wheel arches share rails with the stripes, lamps and seals.
"""
from functools import lru_cache
from math import sin, cos, pi, tau, sqrt
from pinnacle_surface import fair, through, envelope, smoothstep, section_values
from veloce_form import V, X, Y, Z, SIDES, PIGMENTS, COLORS, grid, pipe, lathe, rod, rounded, plate, arc, ring, add

# z, half width, spine y, valley y, shoulder y, fender y, cheek y
STATIONS = [
    (-2200,918,635,638,640,662,577),(-2120,961,650,656,663,677,603),
    (-1930,983,687,683,709,711,643),(-1730,994,716,704,746,766,713),
    (-1510,1003,744,716,778,817,756),(-1340,1005,765,730,776,848,795),
    (-1120,996,763,727,742,806,750),(-948,978,754,713,717,752,682),
    (-715,944,740,693,690,708,626),(-468,902,722,674,657,666,604),
    (-90,888,712,657,642,646,577),(315,895,705,644,641,644,579),
    (623,918,680,621,649,667,601),(820,946,631,579,672,738,647),
    (988,977,570,526,695,789,716),(1160,992,518,478,702,831,776),
    (1340,999,471,436,693,857,812),(1505,992,436,407,658,829,771),
    (1650,981,410,391,592,745,696),(1812,963,372,361,491,621,569),
    (1990,937,339,337,408,468,417),(2116,914,313,316,348,386,350),
    (2194,888,302,307,323,348,323)
]
AXLE, RISE, OPEN = 1340, 360, 396
INNER, OUTER = AXLE-OPEN, AXLE+OPEN
REAR, NOSE = STATIONS[0][0], STATIONS[-1][0]
SEAM = 12


@lru_cache(maxsize=2048)
def curve(z):
    return section_values(STATIONS,z)


def arch(z):
    d=abs(abs(z)-AXLE)
    return RISE+sqrt(max(0,OPEN**2-d**2)) if d<=OPEN else 82


@lru_cache(maxsize=2048)
def deck(z):
    w,c,h,t,p,e=curve(z)
    e=envelope(e,arch(z)+14,32)
    p=envelope(p,e+28,28)
    a=626-294*smoothstep((z-796)/628)-173*smoothstep((-z-744)/561)
    inner=fair([(0,c),(.35*a,c),(.68*a,c+(h-c)*.32),(.89*a,c+(h-c)*.79),(a,h)],3)
    # A long shallow trough resolves into a pair of fluted wings. Preserve
    # the curvature as the deck rolls under the flared leading shoulders.
    u=p-h
    face=[(0,h),(.084,h+.031*u),(.18,h+.154*u),(.335,h+.56*u),
          (.49,t*.37+(p-.121*u)*.63),(.604,p-.051*u),(.71,p),
          (.81,p-.064*(p-e)),(.911,p-.26*(p-e)),(.984,p-.67*(p-e)),(1,e)]
    row=inner[:-1]+fair([(a+x*(w-a),y) for x,y in face],3)
    assert all(v[0]>u[0] for u,v in zip(row,row[1:])),("fold",z)
    return row


def height(x,z):
    row=deck(z)
    for (a,y),(b,q) in zip(row,row[1:]):
        if x<=b:
            return y+(q-y)*(x-a)/(b-a)
    return row[-1][1]


def sweep(x,z):
    return z-128*max(0,(z-1820)/374)**2*(x/888)**2+56*max(0,(-z-1780)/420)**2*(x/918)**2


def surf(s,x,z,off=0):
    return V((s*x,height(x,z)+off,sweep(x,z)))


def loft(s,z):
    return [V((s*x,y,sweep(x,z))) for x,y in deck(z)]


def fair_panel(label,rows,zs,s,start):
    panel=grid(label,"Jade",3,rows,flip=s>0)
    normals=[]
    for row,z in zip(rows,zs):
        prev=loft(s,max(REAR,z-.5))
        nxt=loft(s,min(NOSE,z+.5))
        for j,pt in enumerate(row):
            a=pt-row[max(0,j-1)]
            b=row[min(j+1,len(row)-1)]-pt
            side=a.normalized()+b.normalized()
            if j+start==0:side=X*s
            along=nxt[j+start]-prev[j+start]
            normal=along.cross(side).normalized()*s
            assert normal.y>0, ("fold",label,z,j)
            normals.append((normal.x,-normal.z,normal.y))
    panel.data.normals_split_custom_set_from_vertices(normals)


def stripe(s,zs):
    for lo,hi,group,rise in [(0,9,"Carbon",2),(13,174,"Pearl",2.4),(177,194,"Vanes",2.3),(198,204,"Pearl",2.45)]:
        n=max(1,int((hi-lo)/22))
        grid("Split ribbon",group,6,[[surf(s,lo+(hi-lo)*i/n,z,rise) for i in range(n+1)] for z in zs],flip=s>0)


def patches(s):
    keys=[REAR,-1842,-OUTER,-INNER,-780,704,INNER,OUTER,NOSE]
    for sign in SIDES:
        keys.extend(sign*round(AXLE+OPEN*cos(i*pi/46),4) for i in range(1,46))
    for z in range(REAR+28,NOSE,32):
        if INNER<=abs(z)<=OUTER or min(abs(z-q) for q in keys)<11:continue
        keys.append(z)
    zs=sorted(keys)
    rows=[loft(s,z) for z in zs]
    fair_panel("Coachwork pontoon",[r[SEAM:] for r in rows],zs,s,SEAM)
    for sl in (slice(0,zs.index(-1842)+1),slice(zs.index(704),None)):
        fair_panel("Spine scuttle",[r[:SEAM+1] for r in rows[sl]],zs[sl],s,0)
        stripe(s,zs[sl])
    grid("Carbon sill skin","Carbon",5,[[p[SEAM],(p[SEAM].x,108,z)] for z,p in zip(zs,rows)])
    for sign in SIDES:
        cut=[(z,r[-1]) for z,r in zip(zs,rows) if INNER<=z*sign<=OUTER]
        lip=[]; liner=[]
        for z,p in cut:
            y=arch(z)
            lip.append([p,(p.x+s*.9,max(y+9,p.y-17),z),(p.x+s*.2,y+5,z),(p.x-s*7,y,z)])
            liner.append([(p.x-s*6,y+1,z),(s*667,y+1,z)])
        grid("Rolled arch","Jade",3,lip,flip=s>0)
        grid("Wheel tub","Back",19,liner,flip=s<0)
        plate("Inner wheel house","Back",19,(s*667,0,AXLE*sign),
              [(-OPEN,85),(-OPEN,RISE)]+[((OPEN-1)*cos(i*pi/30),RISE+(OPEN-1)*sin(i*pi/30))
              for i in range(30,-1,-1)]+[(OPEN,85)],6,Z,Y)
        pipe("Inside rim","Carbon",5,[V(r[-1])+X*s*4 for r in lip],4,7)
    for sign in (-1,0,1):
        segment=[(z,r[-1]) for z,r in zip(zs,rows) if (abs(z)<=INNER if not sign else sign*z>=OUTER)]
        panels=[]
        for z,p in segment:
            w=abs(p.x)
            # Scallop the doors inwards between the broad shoulders.
            panels.append([p]+[(s*(w-d),y,p.z) for d,y in
                [(-.55,p.y-8),(1,p.y-24),(3,p.y-44),(9,p.y*.72),
                 (19,p.y*.48),(24,p.y*.29+30),(15,88),(59,82)]])
        grid("Door and return","Jade",3,panels,flip=s>0)
        for z,p in [segment[0],segment[-1]]:
            if abs(z) in (INNER,OUTER):
                grid("Fender return","Carbon",5,[[(s*668,360,z),(p.x,360,z)],
                    [(s*668,80,z),(p.x-s*15,80,z)]])
    # Referenced upper wing slots. Follow the actual crown beneath each vane.
    for j in range(5):
        z=1195+j*78
        def slot(u,v,offset):
            return surf(s,734+124*u+j*7,z+33*u+57*v,offset)
        grid("Wheel extractor","Back",19,[[slot(t/7,v,4) for v in (0,1)] for t in range(8)])
        grid("Extractor blade","Carbon",5,[[slot(t/7,v,d) for v,d in [(.75,5),(.92,16),(1,11),(1,3)]]
             for t in range(8)])
    livery(s)


def livery(s):
    def skin(z,y,gap=0):
        w,*_,h=curve(z)
        return V((s*(w-32+38*y/h+gap),y,z))
    zs=list(range(-938,938,16))+[938]
    def belt(z):
        fall=smoothstep((z-540)/459)
        back=smoothstep((-z-330)/461)
        return 149+50*back+195*fall,curve(z)[-1]-24-17*fall
    for group,lo,hi,d in [("Carbon",0,1,6),("Pearl",.763,.953,9),("Vanes",.732,.75,9)]:
        rows=[]
        for z in zs:
            low,high=belt(z)
            rows.append([skin(z,low+(high-low)*v,d) for v in (lo,hi)])
        grid("Sill graphic",group,6,rows)
    for z in (-478,631):
        pipe("Door shut","Vanes",4,[skin(z+(y-300)*.116,y,12) for y in range(151,599,13)],2,7)
    grid("Number panel","Back",19,[[skin(z,y,15) for y in (135,541)] for z in range(83,509,14)])
    plate("Race number","Pearl",6,skin(292,344,32),
          [(17,-126),(42,126),(0,126),(-63,64),(-64,17),(-17,55),(-30,-126)],
          2,-Z*s,(Y+.058*X*s).normalized())
    def inlet(u,v,d):
        return skin(-934+408*u+155*(1-v),211+405*v-65*u+12*sin(pi*u),d)
    grid("Cooling inlet","Back",19,[[inlet(k/12,v,16) for v in (0,1)] for k in range(13)])
    grid("Intake mesh","Louvres",19,[[inlet(k/12,v,19) for v in (.04,.96)] for k in range(13)])
    grid("Intake scoop","Carbon",5,[[inlet(u,v,offset) for u,offset in
        [(0,18),(.15,49),(.35,55),(.39,52),(.46,21)]] for v in (0,.25,.5,.75,1)])
    pipe("Ram air gasket","Vanes",4,[inlet(u,v,21) for u,v in
        [(0,0),(.4,0),(1,0),(1,1),(.36,1),(0,1)]],6,9,True)
    skirt=[]
    for z in zs:
        w=curve(z)[0]
        skirt.append([(s*(w+extra),y,z) for extra,y in
                      [(-42,131),(0,136),(16,111),(54,87),(55,68),(-53,68)]])
    grid("Carbon rocker","Carbon",5,skirt,True,cap=True)
    for z in range(-887,925,186):
        p=skin(z,109,40)
        rod("Dzus fastener","Bright",8,p,p+s*X*9,4,8)
    for z in (1821,2033):
        p=loft(s,z)[-1]
        rod("Body rivet","Bright",7,p-s*X*10-Y*65,p+s*X*5-Y*65,5,8)

def nose(s):
    def lip(x,y,z=0):
        return V((s*x,y,sweep(x,NOSE)+z))
    grid("Bonnet return","Jade",3,[[p,lip(abs(p.x),p.y-5,1.8),
         lip(abs(p.x),p.y-13,.7),lip(abs(p.x),283+abs(p.x)*.028,-6)] for p in loft(s,NOSE)],flip=s>0)
    for lo,hi,g in [(0,9,"Carbon"),(13,174,"Pearl"),(177,194,"Vanes"),(198,204,"Pearl")]:
        grid("Ribbon edge",g,6,[[surf(s,x,NOSE,2.4),lip(x,height(x,NOSE)-5,4),
               lip(x,height(x,NOSE)-13,3),lip(x,283+x*.028,-3)] for x in (lo,(lo+hi)*.5,hi)])
    # Three inlet mouths share a continuous rolled boundary at the splitter.
    grid("Throat roof","Carbon",5,[[lip(x,284+x*.028,-7),lip(x,282+x*.028,-155)] for x in range(0,899,22)])
    for i,base in enumerate([478,838]):
        ribs=[]
        for j in range(13):
            v=j/12
            x=base+(94 if not i else -61)*v
            y=(283+base*.028)*(1-v)+78*v
            ribs.append([lip(x+offset,y,d) for offset,d in
                  [(-28,-148),(-17,-19),(-14,1),(-7,8),(9,9),(16,2),(27,-132)]])
        grid("Vent bridge","Carbon" if not i else "Jade",3,ribs,flip=s==1)
    grid("Outer chin","Jade",3,[[lip(838-61*v,307-229*v,-4),lip(888-14*v,312-228*v,4),
         lip(886-20*v,317-231*v,-94)] for v in (0,.25,.5,.75,1)],flip=s>0)
    plate("Side radiator mesh","Louvres",19,(s*657,174,1971),[(-151,-90),(156,-90),(211,130),(-199,130)],10,s*X,Y)
    plate("Side throat","Back",19,(s*648,177,1961),[(-180,-104),(200,-104),(234,119),(-200,119)],9,s*X,Y)
    grid("Lower intake sill","Carbon",5,[[lip(x,78,6),lip(x,91,-161)] for x in range(0,897,16)])
    span=V((s,.099,-.22)).normalized()
    up=V((-.041*s,.984,.123)).normalized()
    p=lip(651,281,11)
    rounded("Headlight mask","Vanes",4,p,338,62,40,17,5,span,up,N=5)
    for j in range(4):
        q=p+span*((j-1.5)*75)+Z*22
        rounded("Light cup","Bright",7,q,70,37,9,7,3,span,up,N=3)
        rounded("Projector","Leds",20,q+Z*6,59,25,7,5,1,span,up,N=3)
    rounded("Turn repeater","Amber",11,p+span*158+Z*22,10,26,7,5,2,span,up)
    # Each canard wraps from the wheel return to the chin. In plan the
    # fairing tapers by nearly 100 mm, so a constant offset buries the foil.
    for k in range(2):
        rails=[]
        for z,inner,outer,y,step in through([(1770,932,981,236,96),(1830,916,995,214,85),
                (1950,886,990,174,68),(2030,860,970,146,52),(2090,842,913,122,37),
                (2110,820,848,112,29)],3):
            y-=k*step
            outer+=k*6
            rails.append([V((s*x,h,z)) for x,h in [(inner,y-11),(outer-8,y-5),
                          (outer,y),(outer-3,y+6),(outer-15,y+9),(inner,y+4)]])
        grid("Dive plane","Carbon",5,rails,True,cap=True)
        pipe("Plane bead","Bright",8,[r[3] for r in rails],2,6)
        for v in [2,8]:
            q=rails[v][4]
            rod("Winglet rivet","Bright",7,q-Y*2,q+Y*2,4,8)
    for x,z in [(194,2241),(450,2236),(738,2205),(914,2135)]:
        rod("Countersunk cap","Bright",8,(s*x,73,z),(s*x,81,z),7,8)
    for z in [1113]:
        q=surf(s,328,z)
        rod("Flush lock","Vanes",4,q-Y*6,q+Y*6,16,24)
        rod("Pin","Bright",7,q+Y*4,q+Y*8,9,16)
    if s<0:return
    plate("Carbon splitter","Carbon",5,(0,65,0),[(-958,1747),(-998,1996),(-944,2162),
          (-793,2224),(-496,2261),(0,2280),(496,2261),(793,2224),(944,2162),(998,1996),(958,1747)],28,X,Z,8)
    plate("Main radiator","Louvres",19,(0,179,2043),[(-558,-106),(558,-106),(476,110),(-476,110)],15)
    rounded("Radiator plenum","Back",19,(0,179,1935),1064,220,194,41,9)


def aft(s):
    grid("Tail shoulder","Jade",3,[[p,(p.x,p.y-14,p.z-3),(p.x,580,p.z-2),
        (p.x,471,p.z+17),(p.x,348,p.z+8),(p.x,329,p.z+13)] for p in loft(s,REAR)],flip=s<0)
    grid("Tail skirt","Jade",3,[[(s*x,334,sweep(x,REAR)+9),(s*x,192,sweep(x,REAR)+12),(s*x,84,sweep(x,REAR)+23)]
        for x in [764,815,862,894,918]],flip=s<0)
    rounded("Tail reveal","Vanes",4,(s*509,510,-2188),619,134,92,42,18,N=6)
    rounded("Lamp trace","Ruby",11,(s*513,512,-2230),570,87,23,29,6,N=6)
    ring("Light pipe","Stop",11,(s*513,522,-2243),538,49,22,10,11,N=6)
    rounded("Stop strip","Stop",11,(s*513,521,-2248),498,11,7,4,1,N=3)
    rounded("Turn indicator","Amber",11,(s*771,484,-2241),40,10,9,4,1)
    rounded("Backup lens","Reverse",8,(s*718,411,-2223),49,13,9,4,1)
    grid("Tail scoop","Carbon",5,[[(s*x,y,z) for x,y,z in
         [(171,393,-2215),(236,425,-2218),(782,422,-2198),(853,352,-2196),(893,195,-2157)]],
         [(s*x,y,z) for x,y,z in [(165,391,-2104),(238,427,-2087),(791,429,-2098),(858,353,-2121),(895,197,-2120)]]])
    # Isolated twin hot tips, recessed cone and rolled Inconel edge.
    p=V((s*90,344,-2179))
    lathe("Inconel tip","Gold",16,p,-Z,[(-137,65),(32,64),(84,72),(92,71),(94,66),(87,63),(-92,57)],48,True)
    lathe("Rolled tailpipe","Bright",8,p,-Z,[(76,72),(90,72),(94,69),(93,66),(88,63)],48,True)
    rod("Exhaust dark core","Back",19,p+Z*41,p-Z*62,60,32)
    for x in [207,428,673,848]:
        plate("Diffuser fences","Carbon",5,(s*x,0,-2038),
              [(-233,377),(25,222),(306,74),(-204,62),(-233,81)],14,Z,Y,3)
        rod("Fence lock","Bright",7,(s*x,351,-2267),(s*x,351,-2275),5,8)
    # Pylon takes its load directly into the crown, independent of blade incidence.
    foot=surf(s,538,-1592)
    rounded("Wing shoe","Carbon",5,foot,98,40,179,14,7)
    plate("Pylon","Carbon",5,(s*538,0,0),[(-1661,foot.y-4),(-1504,foot.y-22),(-1844,1074),
          (-1875,1110),(-2016,1110),(-1871,1019)],34,Z,Y,5)
    for z in (-1891,-1941):
        rod("Foil hinge","Bright",8,(s*509,1084,z),(s*566,1084,z),9,12,1)
    rounded("Rear wing ear","Wing",5,(s*983,0,0),296,118,22,23,6,Z,Y,N=5)
    rounded("Endplate paint","WingLip",3,(s*984,50,0),288,23,24,10,3,Z,Y)
    if s<0:return
    rounded("Tail surround","Carbon",5,(0,497,-2165),1654,177,106,38,12)
    rounded("Exhaust shroud","Vanes",4,(0,339,-2202),422,207,79,59,8)
    rounded("Tail screen","Louvres",19,(0,265,-2153),1598,285,73,28,8)
    rounded("Tail void","Back",19,(0,280,-2077),1560,346,75,27,6)
    grid("Venturi tray","Carbon",5,[[(x,y,z) for z,y in [(-1711,61),(-1932,115),(-2120,197),(-2259,241)]]
        for x in (-864,-470,0,470,864)])
    grid("Airfoil","Wing",5,[[(x,y+8*(x/981)**2,z) for z,y in
         [(139,7),(123,20),(71,22),(-54,18),(-134,21),(-135,10),(-27,-15),(59,-23),(116,-15)]]
         for x in (-982,-949,-441,0,441,949,982)],True,cap=True)
    rounded("Gurney flap","Wing",5,(0,27,-131),1959,26,8,2,1)


def engine_bay(s):
    # The rear window is an actual aperture, with intake pipes behind it.
    edge=[-1842,-1600,-1400,-1200,-995,-785]
    grid("Engine bay lip","Carbon",5,[[surf(s,deck(z)[SEAM][0],z),V((s*422,684,z)),V((s*409,605,z))] for z in edge])
    pipe("Bay seal","Vanes",4,[(s*429,696,z) for z in edge],14,10)
    pipe("Cross brace","Carbon",5,[(s*436,703,-1732),(-s*432,855,-830)],16,13)
    for z in [-1742,-870]:
        rod("Bay stud","Bright",7,(s*392,647,z),(s*392,733,z),12,8)
    rounded("Cam box","Vanes",4,(s*208,573,-1290),293,151,675,51,9)
    rounded("Valve cover","Carbon",5,(s*246,657,-1290),170,73,570,28,9)
    for i in range(4):
        z=-1085-i*137
        rod("Ignition cap","Bright",7,(s*269,684,z),(s*269,703,z),15,9)
        pipe("Header","Gold",16,through([(s*285,546,z),(s*366,549,z),(s*348,580,-1571)],4),21,9)
    p=V((s*192,654,-1524))
    lathe("Turbo shroud","Bright",7,p,Z,[(-92,69),(-80,91),(7,96),(40,82),(59,62)],30)
    path=through([(s*192,654,-1471),(s*192,659,-1349),(s*181,665,-1216),(s*135,676,-1087),(s*55,633,-1011)],5)
    pipe("Charge duct","Bright",8,path,49,22)
    for z in (-1467,-1418,-1380,-1344,-1235):
        rod("Duct cuff","Vanes",4,(s*189,660,z),(s*189,660,z+13),53,22)
        rod("Duct clamp","Bright",7,(s*189,660,z+4),(s*189,660,z+9),54,22)
    if s>0:
        rounded("Engine floor","Back",19,(0,442,-1335),963,104,1139,22,6)
        rounded("Motor spine","Carbon",5,(0,585,-1234),211,190,688,46,16)
        rounded("Tail crossmember","Carbon",5,(0,609,-1791),971,185,123,14,3)

def canopy(s):
    # Outer rails run the full length of the glasshouse. The rear frame
    # follows the cutout around the exposed V8 rather than blanking it off.
    guides=[
        (855,623,751,599,608,767,642,579),
        (778,694,678,679,603,654,660,635),
        (589,848,514,831,580,511,667,649),
        (415,997,341,974,543,381,670,649),
        (289,1096,244,1075,523,239,671,653),
        (203,1153,172,1120,505,136,675,654),
        (81,1182,66,1147,494,0,678,660),
        (-260,1194,-266,1158,492,-252,681,665),
        (-497,1181,-506,1150,497,-495,681,671),
        (-600,1168,-625,1131,495,-649,675,682),
        (-705,1140,-722,1105,477,-852,666,704),
        (-938,1061,-942,1036,454,-1161,609,729),
        (-1260,929,-1258,903,433,-1378,549,752),
        (-1590,812,-1588,795,419,-1635,493,711),
        (-1854,699,-1850,685,412,-1850,477,682)]
    top=[]; side=[]; sill=[]
    for z,y,ze,ye,w,zb,wb,yb in through(guides,3):
        line=[V((s*w*t,y+(ye-y)*t**3.25,z+(ze-z)*t*t)) for t in (i/28 for i in range(29))]
        top.append(line)
        edge=V((s*wb,yb,zb))
        side.append([line[-1].lerp(edge,t)+X*s*sin(pi*t)*min(21,(ye-yb)*.076) for t in (i/10 for i in range(11))])
        sill.append([edge+Y*9,edge,edge-X*s*46-Y*95])
    grid("Panoramic windscreen","Clear",4,top[:16],flip=s<0)
    grid("Roof cap","Jade",3,top[15:28],flip=s<0)
    grid("Inspection pane","Clear",4,top[27:],flip=s<0)
    # Satin central cap, twin pin lines and a thin machined gutter.
    grid("Roof spine","Carbon",5,[[p+Y*2.7 for p in r[:12]] for r in top[15:28]])
    pipe("Rain channel","Vanes",4,[r[25] for r in top[15:28]],4,7)
    grid("Canopy return","Carbon",5,side[:4])
    grid("Bodyside pane","SideL" if s==1 else "SideR",4,side[3:28],flip=s<0)
    grid("Quarter glass","Clear",4,side[27:32],flip=s<0)
    grid("Rear buttress","Carbon",5,side[31:])
    grid("Lower frame","Carbon",5,sill)
    pipe("A pillar","Carbon",5,[r[0] for r in side],24,18)
    pipe("Roof bow","Carbon",5,top[15],16,12)
    pipe("B pillar","Carbon",5,side[27],26,14)
    pipe("Rear bow","Carbon",5,top[27],17,10)
    pipe("Deck trim","Carbon",5,top[-1],11,10)
    pipe("Door seal","Vanes",4,[r[-1]+Y*12 for r in side],15,10)
    pipe("Cowl seal","Vanes",4,top[0],14,10)
    grid("Scuttle lip","Carbon",5,[top[0],[(p.x,578,642) for p in top[0]]])
    name="PodL" if s==1 else "PodR"
    grid("Mirror casting",name,5,[[(x,y,z) for x,y in arc(w,h,r,5)]
        for z,w,h,r in fair([(-4,183,83,21),(11,190,84,24),(41,172,79,25),
              (71,127,59,25),(94,48,29,12)],2)],True)
    rounded("Mirror cap",name,5,(0,0,93),54,34,8,12,2,N=4)
    ring("Mirror seal",name,4,(0,0,-5),186,85,21,6,9,N=5)
    pipe("Mirror stay","Carbon",5,through([(s*736,620,505),(s*752,697,469),
        (s*840,753,440),(s*948,805,432)],5),17,14)
    rounded("Mirror foot","Carbon",5,(s*730,height(730,501),501),90,45,103,16,6)
    for i in range(2):
        rod("Mirror screw","Bright",7,(s*730,649,474+54*i),(s*730,667,474+54*i),5,7)


def wheels(s):
    g,b=("RimL","BrakeL") if s>0 else ("RimR","BrakeR")
    a=s*X
    lathe("Radial carcass","TyreL" if s>0 else "TyreR",4,(0,0,0),a,[
        (-98,257),(-112,282),(-119,307),(-117,333),(-107,351),(-96,357),(-79,360),
        (79,360),(96,357),(107,351),(117,333),(119,307),(112,282),(98,257)],96,True)
    for name,f,pr in [
        ("Barrel",19,[(-105,260),(-105,267),(111,266),(108,253),(-105,246)]),
        ("Forged rim",7,[(31,249),(104,249),(114,255),(116,271),(106,274),(93,260)]),
        ("Burnished edge",8,[(113,274),(118,270),(118,259),(114,254)]),
        ("Ventilated rotor",7,[(-6,194),(15,194),(20,190),(20,82),(31,73),(31,38),(-8,48)])]:
        lathe(name,g,f,(0,0,0),a,pr,72,True)
    lathe("Drive flange",g,7,(0,0,0),a,[(23,69),(60,74),(67,59),(74,55)],42)
    lathe("Centre bell",g,3,(0,0,0),a,[(69,51),(81,52),(86,47),(86,34)],48)
    lathe("Centre lock",g,3,(0,0,0),a,[(81,40),(94,40),(104,34),(104,26),(97,25)],10,True)
    rod("Centre socket",g,19,a*87,a*101,26,24)
    for j in range(5):
        angle=tau*j/5
        r=Y*cos(angle)+Z*sin(angle)
        d=a.cross(r)
        grid("Concave forged five spoke",g,8,[[r*h+a*x+d*u+a*t for u,t in
            [(-w,-17),(-w,1),(-w+4,6),(0,7),(w-4,6),(w,2),(w,-17)]]
            for h,x,w in [(44,63,33),(73,74,38),(131,97,32),(213,108,33),(242,104,34),(258,97,48)]],True,cap=True)
        for k in range(13):
            t=angle+.077*k+.27
            p=(Y*cos(t)+Z*sin(t))*(92+22*(k%5))+a*20.8
            add("Rotor drilling",g,19,[p+r*(3.4*cos(tau*m/6))+d*(3.4*sin(tau*m/6))
                                      for m in range(6)],[tuple(range(6))],False)
        rod("Socket",g,19,r*58+a*70,r*58+a*78,9,12)
        rod("Lock bolt",g,10,r*58+a*77,r*58+a*81,6.4,6)
    plate("Six piston caliper",b,10,(s*4,0,0),
          [(-127,92),(-124,-77),(-164,-105),(-202,-63),(-215,0),(-201,73),(-164,107)],78,Z,Y,5)
    rod("Upright",b,10,(-158*s,-107,0),(-158*s,136,0),22,12)
    for y in (-65,0,65):
        rod("Bridge bolt",b,7,(s*43,y,-170),(s*54,y,-170),10,8,1)


def palette():
    COLORS.update({3:"deec15",5:"282830",12:"e3ed47",18:"dceb02"})
    PIGMENTS.update({"Jade":"d2dc32","Carbon":"1c1c23","Clear":"344044","SideL":"37444c",
        "SideR":"37444c","WingLip":"d2dc32","Wing":"171722","PodL":"22242b","PodR":"22242b",
        "TyreL":"202128","TyreR":"202128","BrakeL":"cc130c","BrakeR":"cc130c",
        "Coil":"e6ed23","Gold":"bc8f68","Ruby":"9f1021"})


def body():
    palette()
    for s in SIDES:
        patches(s)
        nose(s)
        aft(s)
        engine_bay(s)
        wheels(s)
        canopy(s)
    pipe("Compression spring","Coil",3,[(38*cos(i*tau/10),-119*i/60,38*sin(i*tau/10))
                                      for i in range(61)],5.4,6)
    rounded("Structural pan","Back",19,(0,103,0),1334,40,3680,17,N=3)
    rounded("Rear carrier","Back",19,(0,275,-1399),1314,339,1245,40,N=3)
    rounded("Front crash box","Back",19,(0,207,1298),1297,216,1092,36,N=3)
