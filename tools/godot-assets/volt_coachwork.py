"""08/A. Volt E-RS. The doors, graphic, glass and end returns use one set of stations in mm."""
from math import sin, cos, pi, tau, sqrt
from veloce_form import V, X, Y, Z, SIDES, COLORS, PIGMENTS, grid, add, plate, rod, rounded, lathe, pipe, ring
from kerbside_coachwork import bolt

P, B, C, M, W = "Mint", "Black", "Cladding", "Steel", "Pearl"
# longitudinal station, beam/2, outside of the shoulder, centre of the bonnet/tail
STATIONS = [
    (-2200,827,923,986),(-2150,887,945,991),(-1950,925,957,995),
    (-1680,948,954,989),(-1390,953,948,979),(-1080,941,935,968),
    (-790,930,923,958),(-450,923,909,951),(0,920,894,941),(490,922,884,926),
    (715,928,880,919),(958,939,874,903),(1210,950,858,873),
    (1390,953,833,833),(1570,950,804,787),(1740,943,763,736),
    (1930,923,700,683),(2060,896,640,635),(2150,854,592,606),(2190,805,562,592)
]


def loft(z):
    a = STATIONS
    i = next((i for i in range(len(a)-1) if z <= a[i+1][0]), len(a)-2)
    l, p, q, r = a[max(i-1, 0)], a[i], a[i+1], a[min(i+2, len(a)-1)]
    d = q[0] - p[0]
    t = min(1., max(0., (z-p[0])/d))
    return [(1-t*t*(3-2*t))*p[k] + t*t*(3-2*t)*q[k] +
            d*t*(1-t)*((1-t)*(q[k]-l[k])/(q[0]-l[0])-t*(r[k]-p[k])/(r[0]-p[0]))
            for k in (1,2,3)]


def low(z):
    d = abs(abs(z)-1390)
    if d <= 384:
        return 350+sqrt(max(0,384**2-d*d))
    if d <= 400:
        return 350-(d-384)*11
    return 174+max(0,abs(z)-1790)*(.118 if z<0 else .015)


def width(z,y):
    w,h,_ = loft(z)
    t = max(0,min(1,(h-y)/720))
    return w - 39*t*t - 19*sin(t*pi)**2 + 11*sin(t*3*pi) - 7*max(0,(t-.89)/.11)


BOLT = [(-.54,-.08),(-.05,.60),(.43,.60),(.06,.13),(.55,.13),(-.32,-.61),(-.06,-.08)]


def flash(g, p, a, up, size, f=3):
    plate("Flash",g,f,p,[(size*x,size*y) for x,y in BOLT],1.6,a,up)


def skin(s):
    cuts = sorted({t[0] for t in STATIONS} | set(range(-2180,2190,43)) |
                  {i*1390+j*d for i in SIDES for j in SIDES for d in
                   (0,40,80,120,160,197,230,260,288,313,333,349,362,370,376,380,383,384,400)})
    rows = []
    top = []
    for z in cuts:
        w,h,c = loft(z)
        y = low(z)
        flank = [h-(h-y)*k for k in (0,.05,.12,.25,.37,.53,.67,.79,.87,.94,1.)]
        rows.append([(s*x,v,z) for x,v in [(w-129,h+54),(w-92,h+49),(w-52,h+37),
                     (w-22,h+23),(w-8,h+12)] + [(width(z,b),b) for b in flank]+
                     [(width(z,y)-10,y-2),(width(z,y)-36,y+3)]])
        a = min(1,max(0,(z-690)/420),max(0,(2110-z)/440))
        dx = 94*max(0,min(1,(z-735)/1455))
        top.append([(s*x,v,z) for x,v in [(0,c+4),(146,c+3),(295-dx,c+1),(427-dx,c),
                   (508-dx,c+11*a),(538-dx,c+18*a),(580-dx,c+19*a),
                   (633-dx,.5*(c+12*a)+.5*(h+54)),(w-177,h+55),(w-129,h+54)]])
    grid("Swept quarter",P,3,rows,flip=s>0)
    for i,j in [(0,cuts.index(-1950)),(cuts.index(715),len(cuts)-1)]:
        grid("Shoulder",P,3,top[i:j+1],flip=s>0)
    grid("Window sill",P,3,[[(s*634,h+27,z),(s*(w-129),h+54,z)]
             for z in cuts if -1950<=z<=715 for w,h,c in [loft(z)]],flip=s>0)
    pipe("Panel gap",B,19,[V(r[-2])+Y*.7 for r in top if r[0][2]>=715],1.4,6)
    for center in (-1390,1390):
        edge=[(z, low(z)) for z in cuts if abs(z-center)<=400]
        grid("Arch return",B,19,[[(s*(width(z,y)-17),y+1,z),(s*576,y+6,z)] for z,y in edge],flip=s>0)
        roll=[]
        for z,y in edge:
            tangent=V((0,max(0,y-350),z-center)).normalized()
            roll.append([V((s*(width(z,y)+dx),y,z))+tangent*d for dx,d in
                         [(-7,-1),(1,0),(6,6),(7,19),(5,30),(-7,50)]])
        grid("Flared arch",B,4,[row[:4] for row in roll],flip=s<0)
        grid("Arch crown",P,3,[row[3:] for row in roll],flip=s<0)
        rounded("Wheel well",B,19,(s*565,453,center),791,593,45,95,10,Z,Y,3)
    # A thin, continuous skin from the corners into the recessed centre of each bumper.
    for index, direction in [(0,-1),(-1,1)]:
        rear = direction<0
        edge = top[index]+rows[index][1:6]
        end = []
        for x,y,z in edge:
            dx = abs(x)/abs(edge[-1][0])
            corner = 25*dx**4
            height = 886+16*dx**3 if rear else 514+36*dx**3
            end.append((x,height,direction*(2233-corner)))
        grid("Returned deck",P,3,[[V(p).lerp(V(q),t)+Z*direction*13*sin(t*pi)
                     for p,q in zip(edge,end)] for t in [0,.16,.46,.74,1]],flip=s*direction>0)
        profile = [(0,0,1),(.12,1,1),(.28,-4,.993),(.44,-15,.982),(.54,-14,.979),
                   (.62,0,.979),(.72,6,.976),(.88,-4,.963),(1,-18,.941)]
        fascia = []
        for t,dz,k in profile:
            row = []
            for x,y,z in end:
                bottom = 217 if rear else 158
                row.append((x*k,y*(1-t)+bottom*t,z+direction*dz))
            fascia.append(row)
        grid("Apron",P,3,fascia,flip=s*direction>0)
        # Include the whole boundary even where row counts differ.
        rim = [V(p) for p in rows[index][5:-2]]+[V(row[-1]) for row in reversed(fascia[1:])]
        mid = sum(rim,V((0,0,0)))/len(rim)+s*X*7
        add("Corner radius",P,3,rim+[mid],[(i,(i+1)%len(rim),len(rim))[::(-1 if direction*s>0 else 1)]
            for i in range(len(rim))])
    def mark(z,y,k=3.0):
        return V((s*(width(z,y)+k),y,z))
    for f,h,g in [(0,32,"Teal"),(32,153,W),(153,329,"Teal")]:
        stripes=[]
        for i in range(53):
            t=i/52
            z=-990+1980*t
            foot=366-130*t+15*sin(3*t)
            stripes.append([mark(z,foot+d,4) for d in [f,(f+h)/3+f/3,(f+2*h)/3,h]])
        grid("Swept graphic",g,6,stripes,flip=s<0)
    for z0,k in [(662,-.011),(-275,.005),(-1163,.073)]:
        path=[]
        for y in range(174,int(loft(z0)[1])+6,13):
            z=z0+k*(y-571)
            if y>=low(z)-1:path.append(mark(z,y,5 if 215<=y<=691 else .9))
        path.extend([(s*(loft(z)[0]-23),loft(z)[1]+22,z),(s*798,loft(z)[1]+53,z)])
        pipe("Door shut line",B,19,path,1.9,6)
    def decal(name,mat,f,points,offset):
        def at(z,y):return mark(z+(y-482)*.085,y,offset)
        for i in range(len(points)-1):
            lo,hi=points[i:i+2]
            grid(name,mat,f,[[at(402+s*u,y) for u in (left,right)] for y,left,right in (lo,hi)],flip=True,smooth=False)
    for k,g in [(0,W),(7,B)]:
        decal("Number surround",g,6,[(290+k,-163+k,163-k),(412,-163+k,163-k),
                     (560,-163+k,163-k),(750-k,-163+k,163-k)],8+k*.24)
    decal("Competition numeral",W,6,[(360,-43,49),(398,-43,49),(399,-25,28),(581,-25,28),
          (582,-25,79),(620,-25,79),(680,-25,16)],14)
    for h,z in ((792,-113),(830,-972)):
        p=mark(z,h)
        rounded("Door handle recess",B,19,p,213,42,19,17,5,Z,Y,4)
        rounded("Flush pull",P,3,p+s*X*7,203,32,20,14,5,Z,Y,4)
    rounded("Sill",P,3,(s*855,169,0),1998,59,86,14,4,Z,Y,3)
    rounded("Rocker blade",B,4,(s*848,131,0),2014,37,177,11,4,Z,Y,3)
    rounded("Satin edge",M,7,(s*931,139,0),1967,5,4,2,1,Z,Y,2)


def canopy(s):
    wind=[(789,917,748),(765,990,628),(692,1310,164),(654,1417,2),(639,1442,-55)]
    back=[(661,1431,-1540),(692,1375,-1660),(775,1099,-1953),(790,981,-2054)]
    for name,g,edge,sign in [("Windshield","Clear",wind,1),("Backlight","Smoked",back,-1)]:
        strip=[[(s*x*t,y+13*(1-t*t),z+sign*44*(1-t*t)) for t in (0,.24,.46,.66,.85,1)] for x,y,z in edge]
        grid(name,g,4,strip,flip=s<0)
        for row in [strip[0],strip[-1]]:
            pipe("Rubber capping",B,4,row,17,9)
        pipe("Pillar",B,4,[r[-1] for r in strip],35,12)
        pipe("Bright gutter",M,7,[V(r[-1])+X*29*s+Y*17 for r in strip],4,7)
    roof=[]
    for z,h,wid in [(5,1439,638),(-64,1479,666),(-145,1498,677),(-303,1512,681),
                    (-606,1520,682),(-843,1522,684),(-1210,1510,685),(-1401,1498,681),
                    (-1520,1476,672),(-1609,1444,663)]:
        roof.append([(s*x,h+v,z) for x,v in [(0,6),(252,5),(512,0),(wid-49,-11),
                    (wid,-25),(wid+9,-44),(wid-7,-69),(wid-38,-64)]])
    grid("Panoramic roof","Smoked",4,[r[:3] for r in roof[2:8]],flip=s<0)
    for part in [roof[:3],roof[7:],[[r[0],r[1],r[2]] for r in roof[4:6]]]:
        grid("Roof header",B,4,[r[:3] for r in part],flip=s<0)
    grid("Roof rail",B,4,[r[2:] for r in roof],flip=s<0)
    for row in [roof[0],roof[-1]]:
        pipe("Header",B,4,[(x,y-14,z) for x,y,z in row[:6]],22,10)
    path=[(s*619,h,z) for z,h in ((-96,1465),(-211,1522),(-359,1564),(-605,1579),(-948,1581),(-1249,1560),(-1446,1524),(-1505,1462))]
    grid("Roof rack",M,7,[[(x+dx,y+dy,z) for dx,dy in [(-24,-15),(19,-14),(26,-6),(23,11),(12,17),(-18,17),(-26,12)]]
            for x,y,z in path],True,cap=True)
    for z,h in ((-778,1547),(-307,1515),(-1315,1517)):
        rounded("Rail foot",B,4,(s*619,h,z),58,76,63,13,6,N=3)
    def pane(name,g,path):
        v=[V((s*x,y,z)) for x,y,z in path]
        add(name,g,4,v,[tuple(range(len(v)))],False)
        pipe("Weather strip",B,4,v,17,9,True)
        return v
    side=pane("Door lite","SideL" if s>0 else "SideR",[(780,937,699),(665,1408,-19),(683,1430,-259),(791,962,-259)])
    rear=pane("Rear lite","Smoked",[(794,959,-327),(684,1431,-327),(684,1432,-1090),(796,987,-1151)])
    quarter=pane("Quarter lite","Smoked",[(794,990,-1222),(685,1432,-1171),(663,1385,-1528),(773,1006,-1889)])
    for name,v1,v2 in (("B post",side,rear),("C post",rear,quarter)):
        grid(name,B,4,[[v1[2],v2[1]],[v1[3],v2[0]]],flip=s<0)
        pipe(name,B,4,[(v1[2]+v2[1])*.5,(v1[3]+v2[0])*.5],37,10)
    grid("Sail panel",B,4,[[quarter[2],(s*684,1413,-1573),(s*659,1431,-1540)],
                      [quarter[3],(s*803,1007,-1985),(s*782,987,-2055)]],flip=s<0)
    pipe("Top seal",B,4,[(x,y-10,z) for x,y,z in [row[-2] for row in roof]],30,10)
    belt = [side[0],side[3],rear[0],rear[3],quarter[0],quarter[3],V((s*794,996,-2050))]
    grid("Lower glass flange",B,4,[[v,(v.x,v.y-42,v.z),(v.x+s*46,v.y-36,v.z)] for v in belt],flip=s<0)
    pipe("Glazing bead",M,7,[(p.x+s*12,p.y+5,p.z) for p in belt],4,7)
    pod="PodL" if s>0 else "PodR"
    rounded("Mirror housing",pod,4,(0,0,40),190,105,73,23,21,N=5)
    ring("Mirror surround",pod,4,(0,0,0),185,99,19,10,10,X,-Y,5)
    rounded("Mirror cap","CapL" if s>0 else "CapR",3,(0,14,43),194,80,83,24,20,N=5)
    rounded("Base",B,4,(s*808,924,365),107,147,29,25,9,X,Z,4)
    pipe("Mirror pedestal",B,4,[(s*799,910,360),(s*831,945,371),(s*916,963,372),(s*980,987,375),(s*991,1019,374)],24,12)


def ends():
    flash(W,(0,658,2018),X,V((0,.389,-.921)),88)
    # Continuous lamp strip with a separate dark lens, running light and brake light.
    for g,y,h,z in ((B,879,69,-2238),("Ruby",880,51,-2242),("Hot",875,17,-2246),("Stop",892,11,-2246)):
        grid("Tail ribbon",g,4,[[(x,y+6*(x/800)**2+d,z+25*(x/817)**4+k) for d,k in
             [(-h*.5,12),(-h*.5,3),(-h*.5+3,0),(h*.5-3,0),(h*.5,3),(h*.5,12)]]
             for x in range(-800,801,40)],True,cap=True)
    rounded("Liftgate recess",P,3,(0,601,-2202),1421,417,41,43,16,N=5)
    pipe("Tailgate cut",B,19,[(-699,1000,-2141),(-727,912,-2216),(-721,789,-2218),(-708,523,-2213),
           (-684,473,-2226),(-625,463,-2230),(0,463,-2241),(625,463,-2230),(684,473,-2226),
           (708,523,-2213),(721,789,-2218),(727,912,-2216),(699,1000,-2141)],2,7)
    rounded("Diffuser",B,4,(0,282,-2111),1628,259,259,73,34,N=6)
    plate("Undertray",C,10,(0,239,-2240),[(-261,-73),(261,-73),(302,71),(-302,71)],17,bevel=7)
    rounded("Roof spoiler","Wing",4,(0,1460,-1669),1421,62,317,31,22,X,Y,6)
    rounded("High brake light","Stop",11,(0,1448,-1829),592,13,9,6,2)
    rounded("Floor",B,19,(0,166,0),1252,93,3956,32,12,N=4)
    rounded("Air dam",B,19,(0,153,2091),1697,56,322,31,20)
    plate("Heat exchanger","Louvres",19,(0,216,2233),[(-668,-55),(668,-55),(587,47),(566,56),(-566,56),(-587,47)],23,bevel=8)
    rounded("Chin strip",M,8,(0,144,2118),1681,9,272,4,2)
    for s in SIDES:
        rounded("Rear valance",C,4,(s*528,223,-2224),441,125,94,32,11,N=4)
        pipe("Tidal edge","Trace",3,[(s*x,y,-2272) for x,y in [(327,288),(635,288),(669,281),(734,205),(747,187)]],5,8)
        rounded("Reverse","Reverse",8,(s*689,354,-2243),140,13,13,6,3)
        rounded("Rear repeater","Amber",11,(s*758,877,-2236),67,8,7,3,1)
        for name,g,k,off in (("Projector bezel",B,1,1),("Daytime running","Leds",.60,6)):
            grid(name,g,6,[[(x*s, y+h*d*k,2242-24*(x/810)**4+off+z)
                for d,z in ((-1,-12),(-1,-2),(-.87,0),(.86,0),(1,-2),(1,-12))]
                for x,y,h in [(328,510,4),(351,510,14),(418,515,20),(588,525,29),(739,537,35),(774,541,30),(795,542,3)]],
                True,cap=True,flip=s>0)
        for x in [667,701,735]:
            rounded("Lens cell",M,8,(s*x,535,2237),3,29,5,1.3,1)
        for g,depth,w,h in ((B,24,79,237),("Leds",30,34,205)):
            rounded("Upright blade",g,6,(s*733,307,2198+depth),w,h,30,12,8,X,V((-.19*s,.982,0)))
        for x in [391,713]:
            for sign,y in [(1,364),(-1,449)]:
                bolt((s*x,y,sign*((2225 if sign>0 else 2240)-22*(x/830)**4)),sign*Z,7)


def corner(s):
    a=s*X
    tag="L" if s>0 else "R"
    rubber,g,b="Tyre"+tag,"Rim"+tag,"Brake"+tag
    # Moulded tyre, tread ribs and drainage grooves. Radii from the physics profile.
    carcass=[(-111,278),(-124,290),(-129,310),(-126,322),(-111,340),(-98,346)]
    for x in (-65,-25,25,65):
        carcass += [(x-6,350),(x-3,341),(x+3,341),(x+6,350)]
    carcass += [(97,348),(112,342),(125,326),(129,310),(126,292),(118,277)]
    lathe("Sport tyre",rubber,4,(0,0,0),a,carcass,64,True)
    for r in (290,301,316):
        lathe("Bead",rubber,4,(0,0,0),a,[(125,r-3),(131,r),(127,r+3)],64,False,False)
    for j in range(32):
        t=tau*j/32
        n=Y*cos(t)+Z*sin(t)
        d=a.cross(n)
        for side in SIDES:
            grid("Sipe",rubber,4,[[a*x*side+n*y+d*(v+off) for v in (-1.6,1.6)]
                 for x,y,off in [(72,350,0),(98,348,6),(111,342,13),(125,324,16)]],flip=side>0)
    for title,f,profile in [
        ("Barrel",10,[(-111,276),(-106,282),(98,282),(98,264),(-110,261)]),
        ("Forged step",7,[(30,261),(101,261),(117,268),(120,281),(115,285),(102,280)]),
        ("Polished edge",8,[(108,281),(121,283),(123,274),(118,272)]),
        ("Rotor",7,[(-12,187),(18,187),(21,183),(21,84),(28,72),(28,38),(-13,38)])]:
        lathe(title,g,f,(0,0,0),a,profile,64,True)
    rod("Hat",g,4,a*20,a*67,86,24,6)
    rod("Recess",g,10,a*52,a*93,69,32,4)
    rod("Badge",g,19,a*92,a*120,52,32,5)
    flash(g,a*122,-Z*s,Y,47)
    for j in range(5):
        phase=tau*j/5
        def spoke(h,t,x):
            return a*x+h*(Y*cos(phase+t)+Z*sin(phase+t))
        for f,offset,x0 in ((10,0,6),(4,pi/5,-11)):
            grid("Aero blade",g,f,[[spoke(h,offset+d*w,x+x0+k) for d,k in
                [(-1,-18),(-1,1),(-.95,6),(0,10),(.95,6),(1,1),(1,-18)]]
                for h,x,w in [(47,94,.31),(74,95,.29),(142,105,.267),(223,110,.251),(260,105,.25),(274,95,.238)]],
                 True,cap=True,flip=s>0)
        for k in range(9):
            h=95+k*18
            grid("Turbine rib",g,7,[[spoke(h+dh,pi/5+.237*i/3,99+7*sin((h-80)*pi/180)+dx)
                 for dh,dx in [(-1,0),(0,2),(1,0)]] for i in range(-3,4)],flip=s>0)
        for k in range(6):
            pt=spoke(93+k*15,.19+.016*k,22)
            add("Rotor drill",g,19,[pt+Y*3*cos(tau*m/6)+Z*3*sin(tau*m/6) for m in range(6)],[tuple(range(6))],False)
    rounded("Six pot caliper",b,3,(s*11,0,-169),94,201,97,30,9,Z,Y,4)
    for y in (-60,0,60):
        rod("Piston boss",b,3,(s*44,y,-164),(s*66,y,-164),22,14,3)
    rod("Stub axle",b,7,(-174*s,0,0),(-6*s,0,0),43,14)
    rod("Damper",b,10,(-166*s,0,0),(-166*s,367,0),24,14)
    rod("Perch",b,10,(-166*s,245,0),(-166*s,257,0),51,16,2)


def body():
    COLORS.update({3:"14d4ca",5:"282932",12:"2ae3d8",18:"05bfb6"})
    PIGMENTS.update({P:"69d6c1",B:"101116",C:"2f3035",M:"bcbdbf",W:"f9f8f6",
                        "Wing":"15171d","Teal":"0b373b","Trace":"34e6de","Coil":"19bab5","Hot":"ff3525",
                        "Ruby":"961425","Louvres":"090b0e","Smoked":"242b3e","Clear":"3e505e"})
    for s in ("L","R"):
        PIGMENTS.update({"Side"+s:"33434f","Pod"+s:"28282e","Cap"+s:"69d6c1","Tyre"+s:"1c1c21","Brake"+s:"19ada9"})
    ends()
    for s in SIDES:
        skin(s)
        canopy(s)
        corner(s)
    pipe("Compression spring","Coil",3,[(43*cos(i*tau/13),-120*i/78,43*sin(i*tau/13)) for i in range(79)],6,7)
