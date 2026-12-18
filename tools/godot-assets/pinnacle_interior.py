"""05/B racing cell. The datum for the three thermometers, gates and hinge
axes is shared with the Godot moving parts (millimetres, driver +X)."""

from math import sin, cos, pi, tau
from veloce_form import V, X, Y, Z, SIDES, grid, pipe, lathe, rod, rounded, plate, arc, ring, thread, screw
from pinnacle_surface import fair, through, smoothstep

T = "Tub"


def box(label, p, w, h, d, f=5, r=4, b=0, a=X, u=Y, n=2):
    return rounded(label, T, f, p, w, h, d, r, b, a, u, n)


def trim_tunnel():
    # Keep the gate and the encoders on their original axes. Sink the
    # instrument plate into a returned shoulder, then narrow the armrest.
    rows=[]
    for z, w, h in fair([(-700,105,467),(-570,105,479),(-353,99,482),
                         (-219,97,479),(-121,98,471),(-77,103,468),(107,107,468),
                         (206,113,468),(264,116,494),(312,126,502)], 2):
        rim=[(w-37,h),(w-14,h-1),(w-6,h-4),(w-3,h-10),(w,h-24),(w+3,315)]
        rows.append([V((x,y,z)) for x,y in [(-x,y) for x,y in reversed(rim)]+rim])
    grid("Carbon console bridge",T,5,rows,flip=True)
    for i in [3,8]:
        pipe("Side cord",T,4,[r[i]+Y*1 for r in rows],3.7,7)
        thread("Tunnel fine welt",T,12,[r[i]+Y*5 for r in rows],.76,8.5)
    box("Console mat",(0,477,-161),135,86,6,9,13,2,X,Z)
    ring("Storage rim",T,10,(0,477,-161),144,92,16,6,3,X,Z,3)
    for i in range(-4,5):
        box("Mat grooves",(0,480,-161+i*7),119,3,2,4,1,0,X,Z)
    box("Arm support",(0,478,-425),166,386,23,2,36,9,X,Z,6)
    for s in SIDES:
        thread("Armrest welt",T,12,[(s*75,490,z) for z in (-580,-285)],.72,7)
    for z in [-91,136]:
        box("Console cross strip",(0,471,z),169,4,4,10,1,1)
        for side in SIDES:
            screw(V((side*89,471,z)),Y,T,3.8)


def trim_door(s):
    # A recessed carbon cartridge over the continuous inner skin. The
    # escutcheon and release sit above and aft of the two window switches.
    zs=[-658,-600,-510,-410,-300,-190,-80,20,115,205,272,377,492,619]
    lower=[]
    for z in zs:
        b=12*smoothstep((z-45)/385)
        lower.append([V((s*(x+b),y+b*.64,z)) for x,y in [
            (532,209),(521,223),(516,239),(511,287),(511,303),(505,323),
            (501,328),(501,349),(505,356),(518,376),(525,398)]])
    grid("Door arm rest",T,4,lower,flip=s>0)
    upper=[]
    for z in zs:
        b=12*smoothstep((z-144)/440)
        upper.append([V((s*x,y+b,z)) for x,y in [
            (527,395),(522,430),(516,446),(509,451),(506,461),
            (507,474),(510,488),(518,502),(520,513),(516,521),
            (509,526),(506,537),(508,562),(519,574),(538,578)]])
    grid("Carbon door cartridge",T,5,upper,flip=s>0)
    pipe("Top door seal",T,4,[row[10] for row in upper],4,8)
    pipe("Satin sill ledge",T,10,[r[4] for r in upper],3.3,8)
    pipe("Accent filament",T,12,[r[4]-X*s*2+Y*4 for r in upper],1.7,7)
    thread("Leather welt",T,12,[r[11]-X*s for r in upper],.64,8.2)
    # A pull strap, machined buckle and the latch.
    box("Catch pocket",(s*515,411,-111),132,60,15,19,17,4,Z,Y)
    ring("Handle bezel",T,10,(s*505,411,-111),139,63,18,8,4,Z,Y)
    box("Satin handle",(s*499,419,-113),84,12,12,7,5,2,Z,Y)
    ribbon = fair([(509,418,-98),(493,412,-86),(481,389,-66),
                   (484,380,-87),(499,391,-99),(507,407,-104)],3)
    grid("Door grip web",T,18,[[(x*s,y,z+t) for t in (-14,14)] for x,y,z in ribbon],flip=s>0)
    for y in (399,424):screw(V((s*503,y,-56)),X*-s,T,2.7)
    for z in [-412,165]:
        screw(V((s*506,469,z)),X*-s,T,3.3)
    # Blend each end into the A pillar and hide the painted return below the glass.
    grid("Window reveal",T,4,[[(s*x,y,z) for x,y in [(518,564),(529,581),(552,576),(597,546)]] for z in zs],flip=s>0)


def cell():
    box("Continuous cabin floor", (0, 154, -65), 1130, 52, 1748, 5, 21)
    box("Rear compartment", (0, 435, -813), 1095, 562, 79, 4, 36)
    box("Front footwell seal", (0, 390, 727), 1116, 478, 66, 9, 47)
    box("Rear helmet shelf", (0, 671, -848), 925, 207, 103, 4, 36)
    # Close liner follows the roof, with no slab projecting through the roof scoop.
    grid(
        "Roof headliner",
        T,
        14,
        [
            [(x, h - 59 * (abs(x) / 383) ** 3.2, z) for x in (-387, -335, -244, -141, 0, 141, 244, 335, 387)]
            for z, h in [(-701, 990), (-537, 1029), (-345, 1049), (-180, 1042), (-27, 1023), (17, 1017)]
        ],
    )
    box("Rear bulkhead seal", (0, 789, -742), 875, 166, 63, 5, 49, 6)
    box("Upper rear closeout", (0, 902, -719), 772, 103, 63, 14, 31, 5)
    box("Tunnel", (0, 315, -218), 207, 291, 1079, 5, 28, 5)
    trim_tunnel()
    for s in SIDES:
        box("Floor mat", (s * 317, 184, -5), 389, 908, 7, 17, 26, 1, X, Z)
        pipe("Footwell piping", T, 12, [(s * 317 + x, 188, z - 5) for x, z in arc(373, 889, 42, 3)], 1.9, 5, True)
        box("Door inner panel", (s * 549, 374, -39), 1461, 398, 49, 5, 42, 4, Z, Y)
        box("Door sill", (s * 537, 554, -61), 1369, 54, 55, 5, 20, 5, Z, Y)
        box("Window return", (s * 540, 413, -721), 178, 276, 51, 5, 25, 4, Z, Y)
        bar = [
            (s * 490, 344, -570),
            (s * 491, 335, -296),
            (s * 492, 342, 80),
            (s * 509, 380, 278),
            (s * 529, 461, 461),
        ]
        pipe("Door pull", T, 5, bar, 18, 9)
        pipe("Inlaid turquoise sill",T,12,[(x-s*14,y+11,z) for x,y,z in bar],2.7,8)
        trim_door(s)
        # Cockpit shoulder returns meet the frame even with either window down.
        pipe(
            "Canopy lining",
            T,
            14,
            through([
                (s * 488, 548, 670),
                (s * 486, 676, 515),
                (s * 469, 790, 372),
                (s * 444, 891, 211),
                (s * 414, 936, 89),
                (s * 397, 954, -16),
                (s * 393, 955, -405),
                (s * 396, 935, -540),
                (s * 415, 898, -674),
                (s * 425, 841, -800),
            ],3),
            20,
            14,
        )
        pipe(
            "Cage rear stay",
            T,
            10,
            [(s * 469, 500, -707), (s * 417, 884, -641), (s * 327, 976, -632), (0, 1009, -632)],
            23,
            10,
        )
        rod("Door lock", T, 7, (s * 531, 455, 209), (s * 520, 455, 209), 7, 9)
    pipe(
        "Header",
        T,
        14,
        [(x, 1027 - 67 * (abs(x) / 393) ** 3.2, -26) for x in (-399, -360, -281, -188, 0, 188, 281, 360, 399)],
        16,
        7,
    )


def seats():
    for s in SIDES:
        c = 282 * s
        # Hollow harness apertures in a profiled shell and separate thigh bolsters.
        box("Seat slider", (c, 198, -347), 326, 31, 544, 10, 9)
        box("Seat cushion upholstered", (c, 244, -320), 315, 93, 603, 2, 43, 12, n=4)
        rb = [
            (-126, -98),
            (-185, -51),
            (-207, 119),
            (-174, 189),
            (-97, 244),
            (-78, 329),
            (-61, 348),
            (61, 348),
            (78, 329),
            (97, 244),
            (174, 189),
            (207, 119),
            (185, -51),
            (126, -98),
        ]
        up = (Y - Z * 0.216).normalized()
        center = V((c, 541, -580))
        slots = [[(t * 56 + x, 200 + y) for x, y in arc(69, 32, 12, 3)] for t in SIDES]
        plate("Seat shell", T, 5, center, rb, 57, X, up, 6, slots)
        for t in SIDES:
            ring(
                "Belt grommet",
                T,
                4,
                center + up * 200 + X * t * 56 + up.cross(X) * -27,
                81,
                44,
                16,
                8,
                7,
                X,
                up,
                3,
            )
            box("Seat rail", (c + t * 157, 223, -350), 17, 42, 495, 4)
        box("Head pad",center+up*279+Z*40,158,113,42,14,32,11,X,up,6)
        for t in SIDES:
            edge=[center+up*y+X*t*x+Z*dz for x,y,dz in [
                  (170,70,26),(173,134,25),(151,185,26),(97,243,29),
                  (80,318,27),(75,338,28),(53,346,28),(0,346,28)]]
            pipe("Headrest piping",T,12,fair(edge,3),1.25,6)
        for i in range(-1,3):
            y=(i*89)-83
            box("Lumbar pad",center+up*y+Z*70,220,89,29,2,20,10,X,up,3)
            thread("Seat pleat",T,10,[center+up*(y+39)+Z*82+X*x for x in (-89,89)],.55,8.8)
        box("Quilted backrest", center - up * 46 + Z * 44, 246, 423, 71, 2, 47, 9, X, up, 4)
        for t in SIDES:
            points = [
                (192, 257, -30, 35, 54),
                (189, 267, -177, 38, 70),
                (182, 271, -397, 40, 77),
                (181, 314, -465, 38, 75),
                (174, 401, -472, 40, 74),
                (157, 513, -498, 40, 64),
                (149, 609, -524, 46, 74),
                (158, 673, -556, 41, 60),
                (141, 706, -584, 33, 36),
                (97, 746, -610, 21, 24),
                (84, 843, -622, 15, 19),
            ]
            points=fair(points,3)
            rows = []
            for j, (x, y, z, w, h) in enumerate(points):
                tangent = (
                    V(points[min(len(points) - 1, j + 1)][1:3]) - V(points[max(j - 1, 0)][1:3])
                ).normalized()
                normal = V((0, -tangent.y, tangent.x))
                rows.append(
                    [
                        V((c + t * (x + w * cos(i * tau / 20)), y, z)) + normal * (h * sin(i * tau / 20))
                        for i in range(20)
                    ]
                )
            grid("Seat bolster", T, 2, rows, True, cap=True, flip=t > 0)
            pipe("Seat bound edge", T, 12, [r[3] for r in rows], 1.28, 5)
            thread("Seat twin stitch", T, 12, [r[7] + Z * 0.8 for r in rows], 0.75, 8.6)
            # Seat belts path through the grommet, over the pad and into the lap buckle.
            path = [
                (56, 727, -703),
                (56, 736, -617),
                (59, 723, -565),
                (72, 690, -517),
                (80, 605, -478),
                (67, 526, -449),
                (52, 414, -401),
                (34, 327, -323),
                (14, 295, -288),
            ]
            grid(
                "Woven shoulder web",
                T,
                3,
                [
                    [(c + t * x + u, y, z - d) for u, d in [(-22, 1), (-20, 0), (0, -1), (20, 0), (22, 1)]]
                    for x, y, z in through(path,3)
                ],
                flip=True,
            )
            for sign in SIDES:
                pipe("Belt binding",T,18,[(c+t*x+sign*20,y,z+.25) for x,y,z in through(path,3)],.83,4)
            for x, y, z in [(70,541,-452),(46,386,-376)]:
                ring(
                    "Harness slide", T, 8, (c + t * x, y, z + 1), 59, 32, 6, 6, 4, X, (Y - Z * 0.4).normalized(), 2
                )
                rod("Belt retainer", T, 7, (c + t * x - 26, y, z + 6), (c + t * x + 26, y, z + 6), 3, 8)
            grid(
                "Lap harness",
                T,
                3,
                [
                    [(c + t * x, y, z + dz) for dz in (-21, 21)]
                    for x, y, z in [
                        (177, 219, -308),
                        (153, 283, -324),
                        (123, 305, -321),
                        (36, 306, -295),
                        (10, 296, -286),
                    ]
                ],
                flip=t > 0,
            )
        lathe("Cam lock", T, 7, (c, 308, -279), Y, [(0, 27), (10, 32), (19, 29), (22, 22)], 32)
        lathe("Harness release",T,11,(c,328,-279),Y,[(0,17),(5,17),(7,15)],22)
        box("Quarter-turn bar",(c,336,-279),29,6,9,10,3,1)


def fascia():
    # The upper and lower dash share the same rolled edge. Leave a separate
    # ledge for the pod and sweep the end caps back towards the door cards.
    xs = [-534,-517,-495,-470,-438,-380,-320,-260,-193,-160,-139,-119,-76,0,
          76,119,139,160,193,260,320,380,438,470,495,517,534]

    def edge(x):
        return 15*(abs(x)/534)**6

    def depth(x):
        return 9*(abs(x)/534)**5

    lower = []
    top = []
    for x in xs:
        a=edge(x)
        d=depth(x)
        lower.append([(x, y-a, z-d) for y,z in
                      [(487,603),(457,494),(459,375),(479,301),(518,267),(529,253),
                       (536,249),(611,249),(619,242),(623,242),(682,242),(690,248),
                       (696,260),(696,435),(619,612)]])
        bump=19*(1-smoothstep((abs(x-282)-106)/96))
        top.append([(x,y-a+bump*smoothstep((z-218)/145),z-d) for y,z in fair([
            (688,286),(688,247),(694,230),(700,227),(712,232),(717,244),
            (719,330),(708,439),(679,546),(630,680),(598,721),(574,746)],2)])
    # Rows go from the trailing underside to the driver's face and over the pad.
    grid("Carbon instrument beam",T,5,lower,True,cap=True)
    grid("Leather crash pad",T,1,top)
    pipe("Pad rolled leather edge",T,4,[(x,696-edge(x),230-depth(x)) for x in xs],5.3,9)
    pipe("Satin dash inlay",T,7,[(x,690-edge(x),232-depth(x)) for x in xs],2.7,7)
    pipe("Fibre optic seam",T,12,[(x,694-edge(x),226-depth(x)) for x in xs],1.85,8)
    thread("French topstitch",T,12,[(x,710-edge(x),231-depth(x)) for x in xs],.62,6)
    for s in SIDES:
        box("Dash end return",(s*515,580,382),41,205,272,4,19,6)
        for k in range(6):
            box("Demister slit",(s*452,710-k*2.7,360+14*k),69,4,8,19,1,0,X,Y,1)
    pipe("Shadow rail",T,4,[(x,615-edge(x),241-depth(x)) for x in xs],5,8)
    pipe("Lower satin lip",T,10,[(x,618-edge(x),237-depth(x)) for x in xs],2,7)
    # Dedicated face plates let the switches and instrument bezels stand
    # proud while protecting the travel of each moving part.
    box("Switch rack",(0,571,252),242,87,14,10,10,3,n=3)
    box("Switch inset",(0,571,245),237,81,6,5,8,2,n=3)
    box("Instrument rail",(-239,542,253),246,145,26,4,24,5,n=4)
    box("Instrument flange",(-239,542,244),235,137,12,5,19,3,n=4)
    for dx in (-1,1):
        for y in (539,603):
            screw(V((dx*110,y,242)),-Z,T,3.8)
        screw(V((-238+dx*106,588,237)),-Z,T,3.3)
        screw(V((-238+dx*106,499,237)),-Z,T,3.3)
    # Recessed storage panel, hem and latch on the passenger kick board.
    plate("Footwell cover",T,14,(-431,475,315),
          [(-87,-35),(-64,47),(62,47),(74,-54),(59,-63),(-66,-63)],24,X,Y,5)
    box("Glove box catch",(-431,494,300),71,16,11,4,7,3)
    box("Release bevel",(-431,497,294),58,4,3,7,1)
    # Sculpted cowl wraps the display rather than a rectangular instrument box.
    grid(
        "Instrument hood",
        T,
        5,
        [
            [(282 + w * x, y + h * v, z) for x, v in arc(2, 2, 0.81, 10)]
            for z, y, w, h in fair([
                (211, 750, 142, 54),
                (216, 750, 151, 61),
                (239, 744, 158, 68),
                (292, 736, 168, 67),
                (390, 708, 171, 45),
                (463, 683, 152, 34),
            ], 2)
        ],
        True,
    )
    box("Instrument recess", (282, 731, 281), 289, 108, 112, 4, 43, 9, n=5)
    ring("Instrument bezel", T, 5, (282, 750, 210), 294, 107, 48, 31, 11, N=10)
    ring("Instrument sealing strip", T, 10, (282, 750, 217), 263, 88, 36, 8, 4, N=10)
    box("Instrument ink", (282, 750, 224), 273, 97, 5, 19, 37, n=5)
    ring("Recess chamfer",T,10,(282,750,195),291,104,46,3,2,N=10)
    ring("Leaded inner bead",T,7,(282,750,197),279,93,42,3,1.3,N=10)
    for x,w in [(477,97),(0,231),(-444,137)]:
        box("Vent surround",(x,655,237),w+11,64,16,4,27,4,n=5)
        for k in range(-2,3):
            if k==0 and x==0:continue
            box("Vent turning vane",(x+(w-20)*k/5,655,236),2.6,35,6,10,1)
        box("Vent interior", (x, 655, 235), w-6, 51, 6, 19, 26, n=4)
        ring("Vent machined rim", T, 7, (x, 655, 228), w, 55, 22, 12, 3, N=7)
        for t in [-1, 0, 1]:
            box("Vent louvre", (x, 655 + t * 12, 232), w - 14 - abs(t) * 4, 3.8, 11, 10, 1.7,1.2)
        if x == 0:
            box("Vent partition", (x, 655, 232), 9, 49, 12, 7)
        for j in [-1, 1] if x == 0 else [0]:
            box("Vent tab", (x + 48 * j, 655, 225), 34, 6, 10, 7, 2, 1.5)
    # Live secondary strip integrated into the centre vent mount, below switches.
    box("Lower console", (-238, 511, 250), 222, 59, 23, 5, 14, 3)
    ring("Telltale rail", T, 10, (-238, 513, 231), 199, 48, 12, 11, 3, N=3)
    for i, key in enumerate(["lights", "wipers", "hazard", "dim", "lamp"]):
        p = V((84 - 42 * i, 573, 242))
        lathe("Switch base",T,10,p,-Z,[(-3,12),(1,12),(2,11),(3,9)],18)
        lathe("Switch nut",T,7,p,-Z,[(2,10),(5,10),(6,9)],6)
        lathe("Rubber bellows",T,4,p,-Z,[(4,7),(6,7),(7,5),(9,6),(10,4)],14)
        lever=key+"_lever"
        lathe("Toggle", lever, 8, p, -Z, [(2,3.8),(21,3),(24,5),(31,5),(33,4)],16)
        lathe("Toggle grip",lever,11 if key=="hazard" else 10,p,-Z,
              [(22,4),(24,5.6),(29,5.6),(30,5)],14,True)
        if key=="hazard":
            for side in (-1,1):
                pipe("Safety hoop",T,11,[p+X*(14*side)+Y*h-Z*d for h,d in
                     [(-18,0),(-15,13),(-8,24),(12,24),(17,13),(17,0)]],2.35,8)
        box("Engraving strip",p-Y*26,39,12,4,19,3)
    for i, label in enumerate(["oil", "water", "brake"]):
        p = V((-168 - i * 70, 573, 246))
        lathe("Gauge housing",T,10,p,-Z,[(-10,31),(10,32),(13,31),(17,28)],40)
        lathe("Gauge dial", T, 19, p, -Z, [(15, 27), (18, 27)], 28)
        lathe("Gauge chrome ring", T, 8, p, -Z, [(16, 31), (21, 30), (23, 29), (23, 27), (19, 26)], 48, True)
        lathe("Gauge glaze bead",T,7,p,-Z,[(18,27),(20,26),(19,25)],40,True)
        for k in range(25):
            a = pi * 0.75 * (2 * k / 24 - 1)
            u = Y * cos(a) - X * sin(a)
            rod(
                "Scale",
                T,
                11 if k >= 21 else 6,
                p + u * (20 if k % 3 == 0 else 23) - Z * 19,
                p + u * 25 - Z * 19,
                0.64,
                4,
            )
        rod("Hub", T, 7, p - Z * 19, p - Z * 23, 3, 9)
        plate("Needle", label + "_needle", 11, p - Z * 21, [(-1, -6), (1, -6), (0.6, 24), (-0.6, 24)], 1)
    for i, label in enumerate(["fan", "temperature", "distribution"]):
        p = V(((1 - i) * 68, 484, 180))
        # Three track adjustments are on the horizontal console in front of the gate.
        lathe("Encoder seat",T,10,p,Y,[(-18,26),(-14,28),(-10,27)],30)
        for k in range(-4,5):
            phi=k*pi/6
            q=p+X*(27*sin(phi))+Z*(27*cos(phi))
            rod("Index marks",T,12,q-Y*11,q-Y*9,1.05,5)
        lathe(
            "Detent ring", label + "_spindle", 7, p, Y, [(-11, 24), (1, 24), (3, 21), (3, 17), (-11, 17)], 24, True
        )
        for j in range(24):
            direction=X*sin(tau*j/24)+Z*cos(tau*j/24)
            rod("Knurl",label+"_spindle",10,p+direction*24-Y*9,p+direction*24,.87,4)
        lathe("Encoder inset", T, 4, p, Y, [(-10, 16), (2, 16)], 20)
        box("Encoder base", (p.x, 467, p.z), 55, 5, 57, 4)
        rod("Encoder mark", label + "_spindle", 12, p + 3 * Y + 17 * Z, p + 3 * Y + 24 * Z, 1.35, 5)


def wheel():
    p = V((282, 610, 91))
    u = Y * cos(0.31) + Z * sin(0.31)
    n = X.cross(u)
    # Sculpt the grip around the hands. Sample the flat sections too so
    # the leather rolls continuously into the larger thumb pads.
    path=arc(293,218,87,14)
    centers=[]
    for i,(x,y) in enumerate(path):
        start=p+x*X+y*u
        end=p+path[(i+1)%len(path)][0]*X+path[(i+1)%len(path)][1]*u
        count=max(1,round((end-start).length/10))
        centers.extend(start.lerp(end,j/count) for j in range(count))
    rows=[]
    for i,q in enumerate(centers):
        across=(centers[(i+1)%len(centers)]-centers[i-1]).normalized().cross(n)
        flat=abs((q-p).dot(u))
        palm=smoothstep((abs(q.x-282)-114)/26)
        swell=palm*smoothstep((55-flat)/32)
        rows.append([q+across*(16.6+3*palm+3.1*swell)*cos(tau*k/18)
                     -n*(18.1+3.6*palm)*sin(tau*k/18)-across*2.8*swell for k in range(18)])
    grid("Anatomical suede grip","Rim",2,rows,True,True)
    inner=[r[7]-n*.5 for r in rows]
    pipe("Wheel inner welt","Rim",4,inner,1.43,6,True)
    thread("Hand cross stitch","Rim",12,[pt-n*1.6 for pt in inner+[inner[0]]],.78,6)
    for i,r in enumerate(rows):
        if i%3==0 and abs((centers[i]-p).dot(u))>74:
            r1=rows[(i+1)%len(rows)]
            rod("Grip stitch","Rim",12,r[6]-n,r1[7]-n*1.7,.64,4)
    lathe("Wheel datum","Rim",3,p+u*109,X,[(-8,18.1),(-7,18.8),(7,18.8),(8,18.1)],30)
    for s in SIDES:
        rod("Datum seam","Rim",4,p+u*109+X*8*s,p+u*109+X*10*s,18.65,26)
    lathe("Steering column",T,4,p,n,[(9,40),(63,41),(70,33),(143,35),(208,49),(246,58)],26)
    lathe("Quick release",T,10,p,n,[(16,47),(21,50),(45,50),(48,42)],26)
    lathe("Lock ring",T,7,p,n,[(24,50),(26,51),(31,51),(33,50)],26)
    for s in SIDES:
        plate(
            "Wheel spoke",
            "Rim",
            7,
            p,
            [(s * x, y) for x, y in [(43, 34), (112, 24), (139, 14), (139, -11), (53, -16)]],
            17,
            X,
            u,
            3,
        )
        plate(
            "Steering insert",
            "Rim",
            10,
            p - n * 9,
            [(s * x, y) for x, y in [(66, 18), (114, 16), (130, 8), (128, -4), (68, -9)]],
            4,
            X,
            u,
            1,
        )
        # Machined pockets register with the two live thumb switches.
        rounded("Thumb bridge","Rim",4,p+X*(s*95)+u*4-n*11,58,29,9,10,3,X,u,3)
        for x in [83,107]:
            lathe("Button shoulder","Rim",7,p+X*(s*x)+u*5,-n,[(12,12),(17,12),(18,11)],16)
        key = "paddle_up" if s < 0 else "paddle_down"
        plate(
            "Paddle",
            key,
            7,
            p + X * s * 104 + n * 48,
            [(-9, -54), (9, -52), (14, 56), (5, 69), (-14, 68)],
            6,
            X,
            u,
            1.5,
        )
        rod("Paddle hinge", T, 4, p + n * 50 + s * 27 * X, p + n * 50 + s * 106 * X, 7, 8)
        for i in range(-2, 4):
            rod(
                "Paddle grip",
                key,
                10,
                p + s * 104 * X + n * 44 + i * 16 * u,
                p + s * 104 * X + n * 45 + i * 16 * u,
                3.4,
                8,
            )
    plate(
        "Bottom spoke",
        "Rim",
        7,
        p,
        [(-38, -31), (38, -31), (20, -109), (-20, -109)],
        16,
        X,
        u,
        3,
        [[(-25, -39), (25, -39), (13, -96), (-13, -96)]],
    )
    rounded("Hub cushion","Rim",4,p-n*9,117,112,44,26,8,X,u,6)
    ring("Hub chamfer","Rim",7,p-n*31,105,99,20,3,2,X,u,5)
    rounded("Hub carbon", "Rim", 5, p - n * 31, 101, 95, 9, 18, 3, X, u, 4)
    # Matched chevrons machined into the horn cap, independent of game branding.
    for sign in SIDES:
        plate("Centre badge","Rim",7,p-n*36.7,
              [(sign*x,y) for x,y in [(0,-14),(20,13),(13,13),(0,-5)]],1.6,X,u,.4)
        plate("Inlaid badge","Rim",12,p-n*36.8,
              [(sign*x,y) for x,y in [(0,1),(8,13),(5,13),(0,6)]],1.4,X,u)
    for s in SIDES:
        for i in (-1, 0, 1):
            o = p + X * (40 - 5 * abs(i)) * s + u * 33 * i - n * 35
            rod("Hub bolt", "Rim", 8, o, o - n * 4, 4, 9, 1)
            rod("Socket", "Rim", 19, o - n * 4, o - n * 4.2, 2, 6)


def linkage():
    # Three machined lanes linked through the neutral channel. The centre
    # lane has an extended detent at both ends for 7 and R.
    gate = [
        (-9, 57),
        (9, 57),
        (9, 9),
        (23, 9),
        (23, 41),
        (41, 41),
        (41, -41),
        (23, -41),
        (23, -9),
        (9, -9),
        (9, -57),
        (-9, -57),
        (-9, -9),
        (-23, -9),
        (-23, -41),
        (-41, -41),
        (-41, 41),
        (-23, 41),
        (-23, 9),
        (-9, 9),
    ]
    box("Gate recess",(0,468,40),137,15,168,19,7,1)
    ring("Shift gate bezel",T,10,(0,479,40),141,172,13,9,4,X,Z,4)
    plate("Shifter guide", T, 7, (0, 482, 40), arc(130, 159, 11, 4), 11, X, Z, 1.4, [gate])
    # Engraved shift pattern on the steel gate, following the actual seven
    # positions and reverse. The outer lanes end before the long central one.
    strokes=[(-2,4,2,4),(2,4,2,0),(2,0,2,-4),(-2,-4,2,-4),(-2,0,-2,-4),
             (-2,4,-2,0),(-2,0,2,0),(0,0,2,-4)]
    for x,z,digits in [(32,51,"12"),(13,34,"34"),(-32,51,"56"),(0,66,"7R")]:
        for side,digit in zip((1,-1),digits):
            pos=V((x,487.8,40+side*z))
            segments={"1":"12","2":"01643","3":"01623","4":"5612","5":"05623",
                      "6":"056234","7":"012","R":"501647"}[digit]
            for k in segments:
                a,b,c,d=strokes[int(k)]
                rod("Engraving",T,19,pos-X*a+Z*b,pos-X*c+Z*d,.64,4)
    p = V((0, 470, 40))
    lathe("Shifter shaft", "shifter", 8, p, Y, [(-8, 6), (26, 6), (33, 10), (87, 10), (92, 14), (97, 14)], 16)
    lathe("Lever collar", "shifter", 10, p, Y, [(75, 10), (78, 11), (82, 11), (85, 10)], 16)
    lathe(
        "Polished alloy knob",
        "shifter",
        8,
        p,
        Y,
        [(119 + 29*sin(i*pi/26), 29*cos(i*pi/26)) for i in range(-12,13)],
        40,
    )
    for s in SIDES:
        for i in range(2):
            z=-27+132*i
            screw(V((s*52,489,z)),Y,T,4.35)
        box("Console trim rail",(s*71,476,39),4,10,165,10,1,1)
    lathe("Knurled selector neck","shifter",7,p,Y,[(58,10),(60,11),(66,11),(68,10)],28)
    lathe("Lower shift sleeve","shifter",10,p,Y,[(19,8),(21,9),(30,9),(32,8)],24)
    for x, w, h, key in [
        (421, 52, 127, "pedal_clutch"),
        (292, 91, 76, "pedal_brake"),
        (183, 46, 124, "pedal_throttle"),
    ]:
        up = (Y + Z * 0.30).normalized()
        c = V((x, 273, 531))
        rod("Pedal arm", key, 10, (x, 410, 609), c + Z * 11, 8, 9)
        rounded("Perforated footplate", key, 7, c, w, h, 13, 9, 2, X, up, 3)
        for row in range(int(h / 16)):
            for col in range(int(w / 15)):
                pos = c + up * (row - (int(h / 16) - 1) / 2) * 15 + X * (col - (int(w / 15) - 1) / 2) * 14
                rod("Pedal insert", key, 9, pos - up.cross(X) * -6, pos - up.cross(X) * -7.7, 4.7, 7)


def interior():
    cell()
    seats()
    fascia()
    wheel()
    linkage()
