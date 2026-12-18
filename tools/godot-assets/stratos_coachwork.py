"""09/A and 09/B. Stratos R, 4090 x 1640, 2480 mm between hubs.
Station rows interpolate width, spine, cowl, crown and shoulder in car axes.
Glass, livery, box sections and the lamp returns follow the same surface.
"""
from functools import lru_cache
from pinnacle_surface import fair, through, envelope, smoothstep
from math import sin, cos, pi, tau, sqrt
from veloce_form import V, X, Y, Z, SIDES, PIGMENTS, COLORS, grid, pipe, lathe, rod, rounded, plate, arc, ring, add

STATIONS = [
    (-1990,750,530,532,552,570,519), (-1870,789,555,558,588,604,542),
    (-1680,811,601,601,641,684,601), (-1510,817,643,644,691,769,701),
    (-1240,820,685,682,731,823,761), (-1040,815,699,695,715,788,716),
    (-878,804,706,699,701,733,671), (-626,769,710,698,690,699,647),
    (-362,743,704,690,685,688,637), (21,730,698,675,670,670,615),
    (403,733,684,661,657,664,598), (670,750,671,642,640,674,598),
    (815,781,649,619,642,699,616), (993,810,586,554,655,776,704),
    (1240,820,505,485,641,823,759), (1380,819,467,444,604,794,744),
    (1500,814,427,412,551,735,671), (1650,809,375,373,462,608,552),
    (1820,798,308,318,362,451,392), (1940,773,257,269,310,344,299),
    (1980,753,239,250,283,311,267),
]

@lru_cache(maxsize=2048)
def curve(z):
    """Slope limited cubic, preserving the extrema at both crowns."""
    i = next((i for i in range(len(STATIONS) - 1) if z <= STATIONS[i + 1][0]), len(STATIONS) - 2)
    a, b = STATIONS[i : i + 2]
    dz = b[0] - a[0]
    t = min(1.0, max(0.0, (z - a[0]) / dz))

    def slope(k, j):
        if k == 0 or k == len(STATIONS) - 1:
            return (b[j] - a[j]) / dz
        l, m, r = STATIONS[k - 1 : k + 2]
        u = (m[j] - l[j]) / (m[0] - l[0])
        v = (r[j] - m[j]) / (r[0] - m[0])
        return 2 * u * v / (u + v) if u * v > 0 else 0

    return [
        a[j]
        + (b[j] - a[j]) * t * t * (3 - 2 * t)
        + dz * t * (1 - t) * ((1 - t) * slope(i, j) - t * slope(i + 1, j))
        for j in range(1, 7)
    ]


def arch(z):
    d = abs(abs(z) - 1240)
    return 340 + sqrt(max(0, 374**2 - d**2)) if d <= 374 else 98


KEEL = 9


@lru_cache(maxsize=2048)
def deck(z):
    w,c,h,t,p,e = curve(z)
    e = envelope(e, arch(z)+13, 30)
    p = envelope(p,e+20,26)
    a = 584-254*smoothstep((abs(z)-795)/450)
    span = w-a
    rise,down = p-h,p-e
    inner = fair([(0,c),(.35*a,c),(.72*a,c+(h-c)*.48),(a,h)],3)
    profile = [(0,h),(.069,h+.029*rise),(.151,h+.18*rise),
               (.245,h+.50*rise),(.36,h+.76*rise),(.523,p-.04*rise),
               (.642,p+.015*down),(.758,p-.042*down),(.864,p-.197*down),
               (.955,p-.48*down),(.991,p-.77*down),(1,e)]
    outside = fair([(a+span*u,y) for u,y in profile], 3)
    section = inner[:-1]+outside
    assert all(v[0]>u[0] for u,v in zip(section,section[1:])), ("inverted Stratos section",z)
    return section


def height(x,z):
    row=deck(z)
    for (x0,y0),(x1,y1) in zip(row,row[1:]):
        if x<=x1:
            return y0+(y1-y0)*(x-x0)/(x1-x0)
    return row[-1][1]


def surf(s,x,z,offset=0):
    return V((s*x,height(x,z)+offset,z))


def sweep(x,z):
    return z-96*max(0,(z-1630)/350)**2*(x/753)**2 + 53*max(0,(-z-1640)/350)**2*(x/750)**2

def loft(s,z):
    return [V((s*x,y,sweep(x,z))) for x,y in deck(z)]


def fair_panel(label,rows,zs,s):
    """Use derivatives at each section, independent of the spacing at arch tangencies."""
    ob = grid(label, "Jade", 3, rows, flip=s>0)
    normals = []
    for row,z in zip(rows,zs):
        left = loft(s,max(-1990,z-.5))
        right = loft(s,min(1980,z+.5))
        start=0 if label.startswith("Spine") else KEEL
        for j,pt in enumerate(row):
            a=row[j]-row[max(0,j-1)]
            b=row[min(j+1,len(row)-1)]-row[j]
            side=a.normalized()+b.normalized()
            if j+start==0:side=X*s
            along=right[j+start]-left[j+start]
            normal=along.cross(side).normalized()*s
            assert normal.y>0, ("fold",label,z,j)
            normals.append((normal.x,-normal.z,normal.y))
    ob.data.normals_split_custom_set_from_vertices(normals)


def patches(s):
    # Accumulate more samples at the four vertical wheel openings. Keep
    # exact endpoints and avoid almost coincident stations in the remainder.
    keys = [-1990,-1614,-820,-866,690,866,1614,1980]
    for sign in SIDES:
        keys.extend(sign*round(1240+374*cos(i*pi/42),4) for i in range(1,42))
    for z in range(-1970,1980,37):
        if 866<=abs(z)<=1614 or min(abs(z-q) for q in keys)<14:continue
        keys.append(z)
    zs=sorted(keys)
    rows=[loft(s,z) for z in zs]
    for sub in (slice(0,zs.index(-820)+1),slice(zs.index(690),None)):
        fair_panel("Spine scuttle",[r[:KEEL+1] for r in rows[sub]],zs[sub],s)
    fair_panel("Coachwork pontoon",[r[KEEL:] for r in rows],zs,s)
    # Mirror the white stripe on matching rails even around the curved nose.
    for sub in (slice(0,zs.index(-820)+1),slice(zs.index(690),None)):
        paint=[]
        for z in zs[sub]:
            paint.append([(s*x,height(x,z)+1.4,sweep(x,z)) for x in range(0,115,19)])
        grid("Le Mans centre band","Pearl",6,paint,flip=s==1)
    grid("Carbon sill skin","Carbon",5,[[p[KEEL], (p[KEEL].x,109,z)] for z,p in zip(zs,rows)])
    for sign in SIDES:
        f = sign == 1
        cut = [(z, r[-1]) for z, r in zip(zs, rows) if 866 <= z * sign <= 1614]
        lip = []
        for z, pt in cut:
            y = arch(z)
            lip.append([pt, (pt.x + s * 0.7, y + 9, z), (pt.x - 1 * s, y + 1, z), (pt.x - 12 * s, y, z)])
        # Continue a narrow rim around the hub without triangular tails
        # of paint running vertically down the two open ends of the arch.
        band=[]
        housings=[]
        for a,b,c,d in lip:
            y=max(b[1]+1,a.y-22)
            seam=V((a.x+s*.7,y,a.z))
            band.append([a,seam])
            housings.append([seam,b,c,d])
        grid("Rolled arch","Jade",3,band,flip=s==1)
        grid("Arch return","Carbon",5,housings,flip=s==1)
        liner = [[(r[1][0] - s * 6, arch(z) + 2, z), (s * 594, arch(z) + 2, z)] for (z, _), r in zip(cut, lip)]
        grid("Wheel tub", "Back", 19, liner, flip=s < 0)
        plate(
            "Inner wheel house",
            "Back",
            19,
            (s * 594, 0, 1240 * sign),
            [(-374, 101), (-374, 340)]
            + [(373 * cos(i * pi / 24), 340 + 373 * sin(i * pi / 24)) for i in range(24, -1, -1)]
            + [(374, 101)],
            5,
            Z,
            Y,
        )
    for side in (-1,0,1):
        segment=[(z,row[-1]) for z,row in zip(zs,rows)
                 if (abs(z)<=866 if not side else side*z>=1614)]
        panels=[]
        for z,pt in segment:
            w=abs(pt.x)
            panels.append([pt]+[(s*(w-d),y,pt.z) for d,y in [
                (-1.35,pt.y-9),(-.8,pt.y-25),(0,pt.y-44),
                (2,pt.y*.72),(6,pt.y*.48),(12,pt.y*.29+32),(17,95),(53,92)]])
        grid("Door and return","Jade",3,panels,flip=s>0)
        for z,p in [segment[0], segment[-1]]:
            if abs(z) in (866,1614):
                grid("Fender return","Carbon",5,[
                    [(s*594,340,z),(p.x,340,z)],
                    [(s*594,92,z),(p.x-s*17,92,z)]])
    livery(s)


def livery(s):
    def skin(z,y,gap=0):
        w,*_,h=curve(z)
        u=y/h
        return V((s*(w-17+22*u+gap), y, z))
    zs=list(range(-847,859,22))+[865]
    for bottom,top in [(237,295),(312,356),(373,454)]:
        rows=[]
        for z in zs:
            shift=15-z*.041
            rows.append([skin(z,y+shift,4.2) for y in (bottom,top)])
        grid("Triple sill graphic","Pearl",6,rows)
    for z in (-435,573):
        pipe("Door shut","Vanes",4,[skin(z+(y-300)*.064,y,3) for y in range(159,618,15)],2.1,7)
    for y,material,width in [(361,"Pearl",458),(361,"Back",441)]:
        grid("Number panel",material,6 if material=="Pearl" else 19,
             [[skin(z,j,7 if material=="Pearl" else 9) for j in (y-width*.444,y+width*.444)]
              for z in (178-width/2,80,209,298,178+width/2)])
    plate("Race number","Pearl",6,skin(178,361,12),
          [(24,-132),(24,133),(-17,133),(-73,88),(-73,43),(-30,70),(-30,-132)],
          2,-Z*s,Y,0)
    # Vent immediately aft of the door. Canted slats follow the concave inlet.
    def inlet(u,v,d):
        return skin(-815+397*u+79*(1-v)*(1-u),254+314*v-24*u,d)
    grid("Intake screen","Back",19,[[inlet(k/9,v,7) for v in (0,1)] for k in range(10)])
    for u in (0,.18,.38,.58,.78,1):
        grid("Cooling strake","Carbon",5,[[inlet(u,v,7),inlet(u+.032,v,26),
              inlet(u+.055,v,26),inlet(u+.065,v,7)] for v in (0,1)])
    pipe("Ram air gasket","Vanes",4,[inlet(u,v,9) for u,v in [(0,0),(0,1),(1,1),(1,0)]],6,9,True)
    skirt=[]
    for z in zs:
        w=curve(z)[0]
        skirt.append([(s*(w+extra),y,z) for extra,y in
                      [(-42,157),(0,158),(13,128),(34,100),(35,83),(-40,80)]])
    grid("Carbon rocker","Carbon",5,skirt,True,cap=True)
    for z in range(-768,838,184):
        p=skin(z,133,18)
        rod("Dzus fastener","Bright",8,p,p+s*X*9,4,8)
    # Nose pinstripes run up to the open arch.
    grid("Nose flick","Pearl",6,[[(p.x+s*4,y,p.z) for y in (252+(.19*(1950-z)),266+(.19*(1950-z)))]
         for z in range(1614,1950,14) for p in (loft(s,z)[-1],)])


def ends(s):
    # Connect the bonnet leading edge to the grille. Leave a real throat for the mesh.
    front=loft(s,1980)
    upper, outer, recess = [],[],[]
    def rim(x,y,offset=0):
        return V((s*x,y,sweep(x,1980)+offset))
    for p in front:
        x=abs(p.x)
        upper.append([p, rim(x,p.y-7,1),rim(x,p.y-17,-2),rim(x,212,-9)])
    grid("Rolled leading edge","Jade",3,upper,flip=s==1)
    for i in range(13):
        v=i/12
        y=212-127*v
        x=381+100*v
        outer.append([rim(x+(753-x)*k/15,y,-9+9*v) for k in range(16)])
        recess.append([rim(x,y,-9+9*v),rim(x-4,y,-18),rim(x-51,y,-126)])
    grid("Nose cheeks","Jade",3,outer,flip=s>0)
    grid("Intake return","Vanes",4,recess)
    grid("Overhang","Carbon",5,[[rim(x,212,-10),rim(x,208,-126)] for x in range(0,395,14)])
    if s==1:plate("Cellular screen","Louvres",19,(0,149,1880),[(-469,-80),(469,-80),(351,80),(-351,80)],15)
    grid("Stripe lip","Pearl",6,[[rim(x,height(x,1980)+1.4,1),rim(x,height(x,1980)-7,2.4),
          rim(x,height(x,1980)-17,-.55),rim(x,212,-7)] for x in range(0,115,19)])
    span=V((s,.152,-.19)).normalized()
    up=V((-.144*s,.982,.123)).normalized()
    center=rim(552,250,6)
    for label,group,f,w,h,d,r,offset in [
        ("Projector bezel","Vanes",4,296,49,20,20,0),
        ("Lamp chamfer","Bright",7,251,29,6,12,12),
        ("Daylight blade","Leds",20,237,19,6,9,16),
    ]:
        rounded(label,group,f,center+Z*offset,w,h,d,r,2,span,up,N=5)
    rounded("Direction strip","Amber",11,center+span*134+Z*16,13,16,6,4,1,span,up)
    pipe("Splitter bead","Bright",7,[(s*x,83,z) for x,z in [(0,2044),(380,2026),(634,1983),
          (752,1942),(821,1840),(814,1644)]],2.65,7)
    plate("Corner fence","Carbon",5,(s*790,0,0),
          [(1660,86),(1670,129),(1731,129),(1890,85)],11,Z,Y,3)
    for z in (1134,):
        x=289
        cap=surf(s,x,z)
        rod("Quick release","Bright",7,cap-Y*7,cap+Y*6,16,20,1)
        rod("Stem","Vanes",5,cap+Y*5,cap+Y*11,7,10)
        rod("Linchpin","Bright",8,cap+Y*13-Z*21,cap+Y*13+Z*21,2.3,8)
    for x in [57,209,397,588,705]:
        p=rim(x,79,31)
        rod("Countersunk cap","Bright",7,p,p+Y*9,6,9)
    # Continuous lamp valley over the rear diffuser.
    tail=loft(s,-1990)
    grid("Tail shoulder","Jade",3,[[p,(p.x,p.y-13,p.z-3),(p.x,479,p.z-3),
          (p.x,349,p.z+6),(p.x,298,p.z-1),(p.x,280,p.z+13)] for p in tail],flip=s<0)
    grid("Rear band","Pearl",6,[[(x*s,height(x,-1990)+1.3,sweep(x,-1990)-.5),
         (x*s,516,sweep(x,-1990)-5),(x*s,470,sweep(x,-1990)-5)] for x in range(0,115,19)])
    grid("Tail skirt","Jade",3,[[ (s*x,280,sweep(x,-1990)+13),
        (s*x,190,sweep(x,-1990)+20),(s*x,101,sweep(x,-1990)+22)]
        for x in [604,637,690,725,750]])
    for idx, (tag,f,y,w,h,d,r) in enumerate([
        ("Vanes",4,416,390,85,32,28),("Ruby",11,416,358,67,33,23),
        ("Stop",11,417,324,26,12,12)]):
        rounded("Light guide",tag,f,(s*440,y,-1998-idx*13),w,h,d,r,4,N=5)
    rounded("Repeater","Amber",11,(s*602,416,-2030),23,18,8,7,2)
    rounded("Backup lens","Reverse",8,(s*572,262,-2001),36,11,8,5,1)
    for x in (221,381,554):
        plate("Diffuser fence","Carbon",5,(s*x,0,-1848),
              [(-190,282),(134,229),(295,78),(-157,68),(-190,87)],12,Z,Y,3)
        rod("Fence lock","Bright",7,(s*x,243,-2030),(s*x,243,-2043),5,8)
    # Each roof scoop slat spans the flat middle of the tail.
    for i in range(7):
        z=-889-i*108
        w=446-7*i
        grid("Rear louvre","Carbon",5,[
            [(s*x,height(x,z)+dy,z+dz) for dy,dz in [(6,-37),(18,-39),(56,35),(54,53),(41,47),(5,-28)]]
            for x in (0,160,287,w)],True,cap=True)
    pipe("Deck gasket","Vanes",5,[surf(s,457,z,9) for z in range(-1620,-780,21)],8,9)
    for x in (525,):
        foot=surf(s,x,-1531)
        rounded("Wing shoe","Carbon",5,foot,84,48,178,15,7)
        plate("Swan support","Carbon",5,(s*x,0,0),
              [(-1598,foot.y),(-1511,foot.y),(-1777,1111),(-1858,1111)],29,Z,Y,6)
        for z in (-1746,-1801):
            rod("Wing fixture","Bright",8,(s*501,1052,z),(s*550,1052,z),9,10,1)
    rounded("Foil endplate","WingLip",3,(s*787,0,0),256,110,24,33,7,Z,Y,N=6)
    pipe("Airfoil edge","Wing",5,[V((s*x,16,-86)) for x in (0,772)],5,8)
    if s<0:return
    plate("Splitter","Carbon",5,(0,73,0),[
        (-815,1643),(-822,1842),(-753,1944),(-634,1984),(-380,2027),(0,2045),
        (380,2027),(634,1984),(753,1944),(822,1842),(815,1643)],24,X,Z,7)
    rounded("Plenum","Back",19,(0,163,1682),1230,172,267,31,9)
    rounded("Tail reveal","Vanes",4,(0,414,-1961),1370,160,72,65,19,N=9)
    rounded("Wire guard","Louvres",4,(0,414,-1996),1320,120,11,52,5,N=9)
    rounded("Lower mesh","Louvres",19,(0,190,-1961),1250,197,36,14,4)
    rounded("Carbon valance","Carbon",5,(0,287,-1981),1230,21,71,7,2)
    rounded("Diffuser ramp","Carbon",5,(0,96,-1805),1250,30,398,11,2)
    rounded("Heat shield","Vanes",4,(0,189,-1986),428,155,49,28,8)
    ring("Stainless tip","Bright",8,(0,198,-2019),285,130,62,38,10,N=8)
    ring("Inconel inner","Gold",16,(0,198,-2023),268,114,55,30,10,N=8)
    rounded("Tailpipe throat","Back",19,(0,198,-2015),248,96,7,49,2,N=8)
    rounded("Cooling grille","Vanes",4,(0,546,-1223),802,22,814,10,3)
    for i in range(15):
        z=-1610+i*55
        rounded("Undertray grille","Vanes",4,(0,height(0,z)+1,z),824,16,65,3,1,N=1)
    grid("Mainplane","Wing",5,[[(x,y,z) for z,y in [
        (115,5),(100,14),(17,18),(-66,12),(-101,17),(-100,8),(-28,-11),(53,-14),(104,-9)]]
        for x in (-789,-761,0,761,789)],True,cap=True)



def canopy(s):
    # Centre / roof rail / door seal stations. A-post follows screen tangency.
    guides = [
        (760,657,688,644,569,675,598,626),
        (679,733,613,711,564,577,624,649),
        (525,873,465,851,543,470,639,655),
        (357,1019,301,996,512,328,647,660),
        (235,1121,191,1092,489,190,650,663),
        (162,1164,131,1129,474,96,650,664),
        (93,1178,66,1146,469,0,650,668),
        (-102,1194,-112,1164,465,-192,650,674),
        (-481,1192,-484,1160,462,-487,650,689),
        (-608,1181,-607,1146,464,-611,646,697),
        (-679,1168,-674,1132,471,-697,637,703),
        (-747,1086,-730,1081,482,-768,613,702),
        (-825,707,-826,699,567,-834,597,694),
    ]
    top = []
    side = []
    sill = []
    for z, y, ze, ye, w, zb, wb, yb in through(guides, 3):
        line = [
            V((s * w * t, y + (ye - y) * t**3.25, z + (ze - z) * t * t))
            for t in (i/28 for i in range(29))
        ]
        top.append(line)
        edge = V((s * wb, yb, zb))
        side.append(
            [
                line[-1].lerp(edge, t) + X * s * sin(pi * t) * min(21, (ye - yb) * 0.076)
                for t in (i/10 for i in range(11))
            ]
        )
        sill.append([edge + Y * 12, edge, edge - X * s * 47 - Y * 84])
    grid("Panoramic windscreen","Clear",4,top[:16],flip=s<0)
    grid("Roof cap","Jade",3,top[15:31],flip=s<0)
    grid("Rear screen","Clear",4,top[30:],flip=s<0)
    grid("Roof band","Pearl",6,[[r[0].lerp(r[7],i*114/(6*abs(r[7].x)))+Y*1.95
        for i in range(7)] for r in top[15:31]],flip=s<0)
    grid("Canopy return","Carbon",5,side[:4])
    grid("Bodyside pane","SideL" if s==1 else "SideR",4,side[3:28],flip=s<0)
    grid("Quarter glass","Clear",4,side[27:],flip=s<0)
    grid("Lower frame","Carbon",5,sill)
    pipe("A pillar","Carbon",5,[r[0] for r in side],24,18)
    pipe("Roof bow","Carbon",5,top[15],16,12)
    pipe("B pillar","Carbon",5,side[27],26,14)
    pipe("Rear bow","Carbon",5,top[30],17,10)
    pipe("Quarter brace","Carbon",5,through([side[29][0],
         V((s*496,1024,-803)),V((s*549,704,-1098))],6),21,12)
    pipe("Door seal","Vanes",4,[r[-1]+Y*12 for r in side],15,10)
    pipe("Cowl seal","Vanes",4,top[0],14,10)
    grid("Scuttle lip","Carbon",5,[top[0],[(p.x,616,632) for p in top[0]]])
    # Mirror pods use the saved glass pivots. A derivative through the
    # centre of each foot keeps it flush with the shoulder.
    name = "PodL" if s == 1 else "PodR"
    grid(
        "Mirror casting",
        name,
        5,
        [
            [(x, y, z) for x, y in arc(w, h, r, 4)]
            for z, w, h, r in fair([
                (-4, 177, 76, 25),
                (5, 182, 79, 26),
                (35, 169, 74, 27),
                (61, 135, 63, 26),
                (77, 64, 28, 12),
            ], 2)
        ],
        True,
        cap=False,
    )
    rounded("Mirror cap", name, 5, (0, 0, 76), 66, 31, 5, 13, 1, N=3)
    ring("Mirror seal", name, 4, (0, 0, -6), 178, 77, 24, 7, 8, N=3)
    pipe("Mirror stay","Carbon",5,through([(s*676,640,525),(s*699,697,494),
         (s*780,764,444),(s*850,806,449)],5),14,14)
    rounded("Mirror foot","Vanes",4,(s*681,height(681,524),522),72,30,102,13,5)


def wheels(s):
    g,b=("RimL","BrakeL") if s>0 else ("RimR","BrakeR")
    a=s*X
    lathe("Radial carcass","TyreL" if s>0 else "TyreR",4,(0,0,0),a,[
        (-83,258),(-99,277),(-103,302),(-100,319),(-91,334),(-81,339),(-72,340),
        (72,340),(81,339),(91,334),(100,319),(103,302),(99,277),(83,258)],84,True)
    for name,f,pr in [
        ("Barrel",19,[(-94,260),(-93,267),(92,266),(91,255),(-94,247)]),
        ("Forged rim",7,[(31,249),(89,249),(97,256),(100,268),(94,271),(81,260)]),
        ("Burnished edge",8,[(96,269),(101,266),(101,259),(98,256)]),
        ("Ventilated rotor",7,[(-6,176),(15,176),(20,169),(20,82),(31,73),(31,38),(-8,48)])]:
        lathe(name,g,f,(0,0,0),a,pr,72,True)
    lathe("Drive flange",g,7,(0,0,0),a,[(23,69),(60,74),(67,59),(74,55)],42)
    lathe("Centre bell",g,3,(0,0,0),a,[(69,51),(81,52),(86,47),(86,34)],48)
    lathe("Centre lock",g,3,(0,0,0),a,[(81,40),(94,40),(104,34),(104,26),(97,25)],10,True)
    rod("Centre socket",g,19,a*87,a*101,26,24)
    for j in range(6):
        angle=tau*j/6
        r=Y*cos(angle)+Z*sin(angle)
        d=a.cross(r)
        grid("Brushed six spoke",g,8,[[r*h+a*x+d*u+a*t for u,t in
            [(-w,-17),(-w,1),(-w+4,6),(0,7),(w-4,6),(w,2),(w,-17)]]
            for h,x,w in [(44,63,29),(73,68,31),(131,79,27),(213,89,29),(242,88,31),(258,82,39)]],True,cap=True)
        for k in range(9):
            t=angle+.077*k+.27
            p=(Y*cos(t)+Z*sin(t))*(91+17*(k%5))+a*20.8
            add("Rotor drilling",g,19,[p+r*(3.4*cos(tau*m/6))+d*(3.4*sin(tau*m/6))
                                      for m in range(6)],[tuple(range(6))],False)
        rod("Socket",g,19,r*58+a*70,r*58+a*78,9,12)
        rod("Lock bolt",g,10,r*58+a*77,r*58+a*81,6.4,6)
    plate("Four piston monobloc",b,10,(s*4,0,0),
          [(-106,64),(-112,-61),(-149,-81),(-178,-53),(-186,0),(-177,54),(-153,81)],78,Z,Y,5)
    rod("Damper",b,10,(-186*s,0,0),(-186*s,351,0),21,12)
    rod("Upper seat",b,10,(-186*s,318,0),(-186*s,329,0),48,16)
    for y in (-37,37):
        rod("Bridge bolt",b,7,(s*43,y,-154),(s*54,y,-154),10,8,1)


def body():
    COLORS.update({3:"9952e4",5:"322c3d",12:"b688ea",18:"9243d4"})
    PIGMENTS.update({"Jade":"7958c8","Carbon":"1c1c23","Clear":"344044","SideL":"37444c",
        "SideR":"37444c","WingLip":"7958c8","PodL":"22242b","PodR":"22242b",
        "TyreL":"202128","TyreR":"202128","BrakeL":"46444b","BrakeR":"46444b",
        "Coil":"9450db","Gold":"df9d60","Ruby":"9f1021"})
    for s in SIDES:
        patches(s)
        ends(s)
        wheels(s)
        canopy(s)
    pipe("Compression spring","Coil",3,[(41*cos(i*tau/10),-120*i/60,41*sin(i*tau/10))
                                      for i in range(61)],5.4,6)
    rounded("Structural pan","Back",19,(0,115,0),1150,40,3580,18,N=3)
    rounded("Rear carrier","Back",19,(0,302,-1399),1160,396,1132,50,N=3)
    rounded("Front crash box","Back",19,(0,226,1226),1150,228,889,38,N=3)
