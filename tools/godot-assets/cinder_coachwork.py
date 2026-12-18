"""07/A. Cinder fastback. Hard points in mm, +Z forwards, +X left, Y up."""
from math import sin, cos, pi, tau, sqrt
from veloce_form import V, X, Y, Z, SIDES, COLORS, PIGMENTS, grid, add, plate, rod, rounded, lathe, pipe, ring
from kerbside_coachwork import bolt

P, B, C, M, W = "Copper", "Black", "Cladding", "Steel", "Pearl"
# z, half beam, shoulder height, centre plane. Upper door and both decks
# meet at the same section instead of intersecting several scaled boxes.
STATIONS = [
    (-2390, 794, 748, 804), (-2345, 843, 785, 837), (-2210, 873, 822, 853),
    (-1910, 901, 873, 870), (-1600, 927, 907, 879), (-1400, 930, 910, 876),
    (-1150, 919, 893, 869), (-845, 883, 849, 849), (-520, 861, 830, 841),
    (0, 854, 830, 842), (520, 861, 836, 858), (810, 873, 850, 874),
    (1170, 913, 888, 859), (1420, 930, 897, 850), (1640, 924, 883, 843),
    (1920, 894, 847, 826), (2180, 852, 787, 786), (2310, 817, 745, 744),
    (2380, 774, 704, 715)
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
    d = abs(abs(z)-1420)
    if d <= 406:
        return 370+sqrt(max(0,406**2-d*d))
    if d <= 419:
        return 370-(d-406)*(12 if abs(z)>1420 else 15)
    return 175+max(0,abs(z)-1839)*(.155 if z<0 else .015)


def width(z,y):
    w,h,_ = loft(z)
    t = max(0,min(1,(h-y)/660))
    return w - (43*t*t+6*t) + 4*sin(t*2*pi)


def skin(s):
    cuts = sorted({t[0] for t in STATIONS} | set(range(-2380,2380,56)) |
                  {i*1420+j*d for i in SIDES for j in SIDES for d in
                   (0,40,80,120,160,197,230,260,288,316,337,355,369,382,392,399,404,406,419)})
    rows = []
    top = []
    for z in cuts:
        w,h,c = loft(z)
        y = low(z)
        flank = [h-(h-y)*k for k in (0,.05,.22,.46,.74,.92,1.)]
        rows.append([(s*x,v,z) for x,v in [(w-70,h+26),(w-40,h+22),(w-18,h+15),(w-4,h+5)] +
                     [(width(z,b),b) for b in flank]+[(width(z,y)-10,y-2),(width(z,y)-36,y+3)]])
        # Crown, pair of stamped bonnet ribs and rolled shoulders
        bulge = max(0,min(1,(z-860)/240,(2350-z)/340))
        top.append([(s*x,v,z) for x,v in [(0,c+4),(187,c+3),(240,c+2),
                   (317,c),(366,c+bulge*21),(388,c+bulge*23),(408,c+bulge*12),
                   (517,.53*c+.47*(h+26)),(612,.22*c+.78*(h+26)),(w-70,h+26)]])
    grid("Swept quarter",P,3,rows,flip=s>0)
    for name,g,a,b in [("Graphite centre stripe",B,0,1),("Ivory edging",W,1,2),("Shoulder",P,2,9)]:
        for i,j in [(0,cuts.index(-1910)),(cuts.index(810),len(cuts)-1)]:
            grid(name,g,3,[r[a:b+1] for r in top[i:j+1]],flip=s>0)
    # Close both deck edges down onto the lamp panels. Start exactly on the
    # last loft ring (including the outer quarter) instead of a flat gap filler.
    for index, direction in [(0,-1),(-1,1)]:
        edge = top[index]+rows[index][1:5]
        finish = 663 if direction > 0 else 742
        def rolled(point, t, depth):
            x,y,z = point
            radius = max(0., (abs(x)-661)/(abs(edge[-1][0])-661))
            end_y = finish-39*radius*radius
            end_z = (2399-25*radius*radius)*direction
            return (x*(1-.027*radius*t),y+(end_y-y)*t,z+(end_z-z)*depth)
        strips = [edge]+[[rolled(point,t,depth) for point in edge]
                         for t,depth in [(.22,.62),(.53,.97),(1.,1.)]]
        strips.append([(x*.955,y-19,z-48*direction) for x,y,z in strips[-1]])
        for i,j,g in ([(0,1,B),(1,2,W),(2,len(edge)-1,P)] if direction>0 else [(0,len(edge)-1,P)]):
            grid("Returned deck",g,3,[row[i:j+1] for row in strips],flip=s*direction>0)
    # Continuous sill return behind the arch rolls.
    grid("Window sill",P,3, [[(s*608,c-5,z),(s*(w-70),h+26,z)]
            for z in cuts if -1910<=z<=810 for w,h,c in [loft(z)]],flip=s>0)
    for group in [[r for r in top if r[0][2]>=810],[r for r in top if r[0][2]<=-1910]]:
        pipe("Panel gap",B,19,[V(r[-2])+Y*1 for r in group],1.8,6)
    for center in (-1420,1420):
        edge=[(z, low(z)) for z in cuts if abs(z-center)<=419]
        grid("Arch return",B,19,[[(s*(width(z,y)-18),y+1,z),(s*576,y+6,z)] for z,y in edge],flip=s>0)
        roll=[]
        for z,y in edge:
            tangent=V((0,max(0,y-370),z-center)).normalized()
            roll.append([V((s*(width(z,y)+dx),y,z))+tangent*d for dx,d in
                         [(-7,-1),(1,0),(5,5),(5,19),(2,30),(-8,51)]])
        grid("Flared arch",P,3,roll,flip=s<0)
        rounded("Wheel well",B,19,(s*564,485,center),796,615,46,99,10,Z,Y,3)
    # Drape all vinyl on the same curved skin. There is deliberately no sponsor lettering.
    def mark(z,y,k=3.0):
        return V((s*(width(z,y)+k),y,z))
    for f,h,g in [(0,40,W),(40,148,B),(148,241,W),(241,283,M)]:
        stripes=[]
        for i in range(41):
            t=i/40
            z=-999+1998*t
            foot=295-7*t-105*t**5+13*sin(3*t)
            stripes.append([mark(z,foot+d*(1+.18*t),4) for d in [f,(f+h)/2,h]])
        grid("Swept graphic",g,6,stripes,flip=s<0)
    for z0,k in [(754,.036),(-658,-.039)]:
        pipe("Door shut line",B,19,[mark(z0+k*(y-571),y,6 if y<635 else 1.2) for y in range(177,844,37)],2.2,6)
    def decal(name,mat,f,points,offset):
        def at(z,y):return mark(z+(y-482)*(-s*.16),y,offset)
        for i in range(len(points)-1):
            lo,hi=points[i:i+2]
            grid(name,mat,f,[[at(135+s*u,y) for u in (left,right)] for y,left,right in (lo,hi)],flip=True,smooth=False)
    for k,g in [(0,W),(8,B)]:
        decal("Number surround",g,6,[(267+k,-190+k,190-k),(410,-190+k,190-k),
                     (561,-190+k,190-k),(703-k,-190+k,190-k)],8+k*.24)
    decal("Competition numeral",W,6,[(332,-57,46),(359,-57,46),(360,-27,33),(555,-27,33),
          (556,-27,80),(594,-27,80),(639,-27,22)],14)
    rounded("Door handle recess",B,19,(s*855,726,-480),183,63,22,14,4,Z,Y,3)
    rounded("Door handle",M,8,(s*866,733,-480),165,32,28,8,4,Z,Y,3)
    bolt((s*864,722,-588),s*X,9)
    rounded("Sill",P,3,(s*801,166,0),1998,66,79,14,4,Z,Y,3)
    rounded("Rocker blade",B,4,(s*807,127,0),1997,32,144,10,3,Z,Y,2)
    rounded("Satin edge",M,7,(s*878,135,0),1967,7,4,2,1,Z,Y,2)
    for z in range(-890,891,222):
        bolt((s*866,143,z),Y,3)


def canopy(s):
    # Pillar hardpoints are shared between the curved panes, cappings and rain gutters.
    wind = [(717,851,810),(696,909,732),(611,1251,114),(589,1296,38)]
    back = [(598,1305,-1104),(614,1276,-1177),(703,882,-1864),(714,859,-1910)]
    for name,group,edge,sign in [("Windshield","Clear",wind,1),("Backlight","Smoked",back,-1)]:
        strip=[[(s*x*t,y+13*(1-t*t),z+sign*24*(1-t*t)) for t in (0,.24,.46,.66,.85,1)] for x,y,z in edge]
        grid(name,group,4,strip,flip=s<0)
        for row in [strip[0],strip[-1]]:
            pipe("Rubber capping",B,4,row,14,9)
        pipe("Pillar",B,4,[r[-1] for r in strip],32,12)
        pipe("Bright gutter",M,7,[V(r[-1])+X*29*s+Y*12 for r in strip],5,7)
    roof=[]
    for z, h, wid in [(67,1299,579),(33,1320,599),(-84,1344,610),(-322,1356,615),
                      (-638,1359,615),(-923,1347,610),(-1060,1331,606),(-1136,1302,596)]:
        roof.append([(s*x,h+v,z) for x,v in [(0,6),(187,4),(240,3),(444,0),(wid-29,-11),
                    (wid,-25),(wid+8,-41),(wid-14,-61),(wid-34,-57)]])
    for a,b,g in [(0,1,B),(1,2,W),(2,8,P)]:
        grid("Arched fastback roof",g,3,[row[a:b+1] for row in roof],flip=s<0)
    for row in [roof[0],roof[-1]]:
        pipe("Header",B,4,[(x,y-14,z) for x,y,z in row[:6]],19,9)
    def pane(name,group,path):
        v=[V((s*x,y,z)) for x,y,z in path]
        add(name,group,4,v,[(0,1,2,3)],False)
        pipe("Weather strip",B,4,v,16,10,True)
        return v
    side=pane("Door lite","SideL" if s>0 else "SideR",[(713,864,777),(597,1278,50),(616,1298,-703),(713,854,-703)])
    quarter=pane("Quarter lite","Smoked",[(715,854,-773),(618,1298,-771),(603,1280,-1040),(716,891,-1640)])
    grid("B post",B,4,[[side[2],quarter[1]],[side[3],quarter[0]]],flip=s<0)
    grid("Sail panel",P,3,[[quarter[2],(s*620,1304,-1124),(s*586,1302,-1132)],
                      [quarter[3],(s*737,902,-1827),(s*703,874,-1915)]],flip=s<0)
    pipe("Top seal",B,4,[(x,y-10,z) for x,y,z in [row[-2] for row in roof]],21,9)
    grid("Lower glass flange",B,4,[[v,(v.x,v.y-42,v.z),(v.x+s*56,v.y-36,v.z)]
             for v in [side[0],side[3],quarter[0],quarter[3],V((s*714,871,-1910))]],flip=s<0)
    # Upright welded to the belt moulding and to the back of the mirror.
    pod="PodL" if s>0 else "PodR"
    rounded("Mirror housing",pod,4,(0,0,36),194,99,64,23,17,N=4)
    ring("Mirror surround",pod,4,(0,0,1),192,96,19,10,11,X,-Y,4)
    rounded("Base",B,4,(s*768,858,496),119,116,22,22,6,X,Z,3)
    pipe("Mirror pedestal",C,10,[(s*749,835,485),(s*783,875,490),(s*892,893,491),(s*933,909,487)],19,10)


# The deck hinge sets the *absolute* angle in degrees. The reference profile
# is the 10 degree road position. Bench and car share the same blade section.
def ducktail(tier=0, angle=0):
    a = (angle - 10) * pi / 180
    rows = []
    for x, delta in [(-752,-42),(-721,-16),(-666,-3),(-410,0),(0,0),(410,0),(666,-3),(721,-16),(752,-42)]:
        row = []
        for y,z in [(-8,18),(22,-57),(88,-192),(75,-204),(0,-166),(-23,-110)]:
            y += delta + tier * max(-z,0) * .046
            row.append((x, cos(a)*y-sin(a)*z, sin(a)*y+cos(a)*z))
        rows.append(row)
    return rows


def ends():
    rounded("Flat floor",B,19,(0,157,-26),1246,68,4460,45,9)
    rounded("Torque box",B,19,(0,175,0),1610,64,2002,24,7)
    for k in SIDES:
        rounded("Bulkhead",B,19,(0,437,k*1521),1178,506,1480,26,12)
        z=k*2383
        # A radius around the grille on all four sides, with the nose rolled over the top edge.
        rounded("Front valance" if k>0 else "Tail panel",P,3,(0,454 if k>0 else 490,z-k*78),
                1570 if k>0 else 1624,514 if k>0 else 612,184,99,44,N=6)
        for s in SIDES:
            pts=[]
            for zz in ([2232,2310,2379] if k>0 else [-2180,-2324,-2390]):
                w,h,_=loft(zz)
                pts.append([(s*(width(zz,low(zz))-19),low(zz)+2,zz),(s*667,186 if k>0 else 240,zz)])
            grid("Lower return",P,3,pts,flip=s<0)
    # Front and rear lights are separate emitting lenses inside black rubber carriers.
    rounded("Upper grille", "Louvres",19,(0,559,2406),1497,219,38,77,12,N=6)
    ring("Recess",B,19,(0,559,2397),1534,253,85,36,21,N=6)
    ring("Thin brightwork",C,7,(0,559,2426),1523,238,83,9,4,N=6)
    for s in SIDES:
        rounded("Lamp well",B,19,(s*539,574,2429),392,79,22,17,5,N=3)
        for i in range(3):
            rounded("Crystal segment","Leds",20,(s*(414+125*i),575,2441),117,43,9,5,2,N=2)
        rounded("Indicator","Amber",11,(s*692,502,2429),72,12,6,6,1,N=3)
        bolt((s*714,377,2397),Z,7)
    plate("Lower intake","Louvres",19,(0,0,2403),[(-526,180),(526,180),(429,315),(367,331),(-367,331),(-429,315)],21,bevel=9)
    pipe("Lower reveal",B,19,[(-531,174,2418),(-433,311,2418),(-388,338,2418),
                             (388,338,2418),(433,311,2418),(531,174,2418)],13,10)
    plate("Splitter",B,4,(0,130,0),[(-841,1994),(-837,2324),(-770,2427),(-536,2465),(536,2465),(770,2427),(837,2324),(841,1994)],
          32,X,Z,7)
    pipe("Splitter lip",C,10,[(-835,144,2312),(-766,144,2421),(-531,144,2459),(531,144,2459),(766,144,2421),(835,144,2312)],5,7)
    for s in SIDES:
        plate("Fence", B,4,(s*774,0,0),[(2126,125),(2428,132),(2399,220),(2324,371),(2263,309)],18,Z,Y,5)
        plate("Dive plane",C,10,(s*652,0,0),[(2144,151),(2427,153),(2393,192),(2312,266)],237,Z,Y,5)
        for x in (136,385,692):
            bolt((s*x,147,2441 if x<530 else 2427),Y,4)
        # Flush hood latch with wire loop.
        p=V((s*596,loft(2110)[1]+24,2110))
        n=(Y+.21*Z).normalized()
        rod("Pin plate",M,8,p-n*5,p+n*2,36,20)
        rod("Latch",M,7,p,p+n*20,8,10)
        pipe("Pull ring",M,8,[p+n*(22+14*cos(i*tau/15))+X*14*sin(i*tau/15) for i in range(15)],2.5,6,True)
    # Scoop intake faces the slipstream; screen sits behind the rolled mouth.
    grid("Ram air scoop", B,4,[[(x*w,y+h*t,z) for x,t in
          [(-1,0),(-.96,.21),(-.91,.86),(-.84,1),(.84,1),(.91,.86),(.96,.21),(1,0)]]
          for z,y,h,w in [(868,870,4,236),(944,865,95,241),(1164,850,113,247),(1505,843,121,251),(1534,841,115,250)]],flip=True)
    rounded("Scoop grille","Louvres",19,(0,903,1521),457,96,17,11,3,N=3)
    ring("Mouth",B,19,(0,903,1517),477,112,17,19,10,N=4)
    rounded("Tail fascia",B,19,(0,612,-2403),1529,261,53,60,13,N=5)
    ring("Panel surround",C,4,(0,612,-2413),1525,261,59,25,9,X,-Y,5)
    rounded("Tail insert",C,10,(0,612,-2432),512,218,14,9,3)
    bolt((0,611,-2440),-Z,12)
    rounded("Rear diffuser",B,4,(0,287,-2361),1513,214,129,48,18,N=4)
    rounded("Exhaust grille","Louvres",19,(0,280,-2426),655,161,12,12,4)
    rounded("Ducktail base",B,4,(0,834,-2268),1444,41,147,14,6,X,Y,3)
    grid("Short lip spoiler","Wing",4,ducktail(),True,cap=True)
    rod("Hinge barrel",B,4,(-668,849,-2207),(668,849,-2207),16,12)
    for s in SIDES:
        rounded("Tail bezel",B,4,(s*494,612,-2426),461,215,26,29,6)
        for y in (549,611,673):
            rounded("Lens","Ruby",11,(s*491,y,-2440),411,44,16,19,6)
            rounded("Brake","Stop",11,(s*491,y,-2449),394,20,7,9,2,N=3)
            rounded("Tail filament","Hot",11,(s*491,y+1,-2453),381,6,4,3,1,N=2)
        rounded("Reversing light","Reverse",8,(s*689,435,-2395),85,15,12,6,2)
        for x in (188,614,741):
            bolt((s*x,421,-2398),-Z,6)
        for x in (443,594):
            p=V((x*s,289,-2276))
            lathe("Tip",M,8,p,-Z,[(0,57),(130,63),(161,72),(184,72),(187,68),(186,59),(157,55),(45,51)],36,True)
            lathe("Soot",B,19,p,-Z,[(0,53),(154,57),(165,56),(155,53),(32,46)],28,True)
            rod("Pipe throat",B,19,p,p-Z*78,57,20)
        for x in (313,702):
            rounded("Diffuser fin",B,19,(s*x,237,-2269),22,199,342,9,4,N=2)


def corner(s):
    a=s*X
    tag="L" if s>0 else "R"
    rubber,g,b="Tyre"+tag,"Rim"+tag,"Brake"+tag
    # Moulded tyre, tread ribs and drainage grooves. Radii from the physics profile.
    carcass=[(-111,278),(-124,290),(-129,321),(-126,342),(-111,360),(-98,366)]
    for x in (-65,-25,25,65):
        carcass += [(x-6,370),(x-3,361),(x+3,361),(x+6,370)]
    carcass += [(97,368),(112,362),(125,346),(129,319),(126,292),(118,277)]
    lathe("Sport tyre",rubber,4,(0,0,0),a,carcass,52,True)
    for r in (290,301,336):
        lathe("Bead",rubber,4,(0,0,0),a,[(125,r-3),(131,r),(127,r+3)],52,False,False)
    for j in range(42):
        t=tau*j/42
        n=Y*cos(t)+Z*sin(t)
        d=a.cross(n)
        for side in SIDES:
            grid("Sipe",rubber,4,[[a*x*side+n*y+d*(v+off) for v in (-1.6,1.6)]
                 for x,y,off in [(72,370,0),(98,368,6),(111,362,13),(125,344,16)]],flip=side>0)
    for title,f,profile in [
        ("Barrel",10,[(-111,276),(-106,282),(98,282),(98,264),(-110,261)]),
        ("Forged step",7,[(30,261),(101,261),(117,268),(120,281),(115,285),(102,280)]),
        ("Polished edge",8,[(108,281),(121,283),(123,274),(118,272)]),
        ("Rotor",7,[(-12,187),(18,187),(21,183),(21,84),(28,72),(28,38),(-13,38)])]:
        lathe(title,g,f,(0,0,0),a,profile,52,True)
    rod("Hat",g,10,a*20,a*67,86,24,6)
    rod("Recess",g,7,a*52,a*86,78,24,4)
    rod("Badge",g,3,a*81,a*103,37,22,4)
    for j in range(5):
        t=j*tau/5
        r=Y*cos(t)+Z*sin(t)
        d=a.cross(r)
        grid("Brushed blade",g,8,[[r*h+a*(x+k)+d*m for m,k in
            [(-w,-19),(-w,1),(-w+4,6),(0,8),(w-4,6),(w,1),(w,-19)]]
            for h,x,w in [(42,79,29),(87,87,42),(164,105,38),(236,111,44),(271,95,52)]],
             True,cap=True,flip=True)
        for j in range(9):
            pt=r*(95+10*j)+d*(18+4*j)+a*22
            add("Rotor drill",g,19,[pt+r*3.4*cos(tau*m/6)+d*3.4*sin(tau*m/6) for m in range(6)],[tuple(range(6))],False)
        v=Y*cos(t+pi/5)+Z*sin(t+pi/5)
        rod("Lug base",g,19,v*58+a*83,v*58+a*90,14,10)
        rod("Lug",g,8,v*58+a*87,v*58+a*99,9,6,1)
    rounded("Six pot caliper",b,3,(s*11,0,-169),94,201,97,30,9,Z,Y,4)
    for y in (-60,0,60):
        rod("Piston boss",b,3,(s*44,y,-164),(s*66,y,-164),22,14,3)
    rod("Stub axle",b,7,(-174*s,0,0),(-6*s,0,0),43,14)
    rod("Damper",b,10,(-166*s,0,0),(-166*s,367,0),24,14)
    rod("Perch",b,10,(-166*s,245,0),(-166*s,257,0),51,16,2)


def body():
    COLORS.update({3:"ff6e12",5:"282932",12:"ff8132",18:"f96113"})
    PIGMENTS.update({P:"e7551c",B:"101116",C:"2f3035",M:"bcbdbf",W:"f9f8f6",
                        "Wing":"15171d","Coil":"e55c19","Hot":"ff6e58","Ruby":"961425","Louvres":"090b0e",
                        "Smoked":"242b3e","Clear":"3e505e"})
    for s in ("L","R"):
        PIGMENTS.update({"Side"+s:"33434f","Pod"+s:"28282e","Tyre"+s:"1c1c21","Brake"+s:"f25711"})
    ends()
    for s in SIDES:
        skin(s)
        canopy(s)
        corner(s)
    pipe("Compression spring","Coil",3,[(43*cos(i*tau/13),-120*i/78,43*sin(i*tau/13)) for i in range(79)],6,7)
