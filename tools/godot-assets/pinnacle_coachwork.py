"""05/A. Loft the pod, sill and intake lips from shared hardpoints in car mm.
The two arches include the sidewall at full droop. The ducts and grilles
terminate inside the tub and are not painted-on transparent polygons.
"""

from functools import lru_cache
from pinnacle_surface import fair, through, envelope, smoothstep
from math import sin, cos, pi, tau, sqrt
from veloce_form import V, X, Y, Z, SIDES, PIGMENTS, COLORS, grid, pipe, lathe, rod, rounded, plate, arc, ring, add

# z, half width, centre deck, inner spine, waist, pod apex, outside shoulder
STATIONS = [
    (-2320, 922, 588, 535, 620, 633, 611),
    (-2170, 949, 626, 559, 646, 681, 645),
    (-1930, 967, 652, 595, 687, 755, 679),
    (-1680, 976, 683, 617, 695, 835, 714),
    (-1420, 980, 710, 637, 672, 880, 774),
    (-1270, 980, 730, 643, 650, 873, 770),
    (-1060, 969, 718, 633, 608, 818, 718),
    (-865, 939, 689, 606, 574, 722, 622),
    (-715, 894, 644, 588, 551, 638, 593),
    (-390, 829, 580, 565, 536, 579, 544),
    (0, 810, 571, 554, 526, 556, 514),
    (375, 818, 578, 551, 529, 564, 516),
    (640, 857, 586, 539, 545, 602, 522),
    (805, 925, 566, 521, 542, 680, 520),
    (994, 962, 538, 498, 551, 792, 621),
    (1200, 979, 499, 465, 567, 871, 756),
    (1350, 980, 473, 444, 563, 885, 784),
    (1500, 979, 451, 421, 537, 855, 736),
    (1670, 972, 426, 396, 496, 782, 647),
    (1880, 962, 392, 364, 439, 654, 553),
    (2090, 943, 352, 338, 386, 497, 449),
    (2270, 904, 322, 310, 366, 398, 381),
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
    d = abs(abs(z) - 1310)
    return 370 + sqrt(max(0, 407**2 - d**2)) if d <= 407 else 113


# Rails are common to the side pods, centre cover, headlamp returns and
# louvres. Each row moves strictly outwards, including across the waist.
KEEL = 9


@lru_cache(maxsize=2048)
def deck(z):
    w,c,h,t,p,e = curve(z)
    e = envelope(e, arch(z)+16, 29)
    p = envelope(p,e+20,26)
    a = 547-163*smoothstep((abs(z)-812)/477)
    span = w-a
    rise = p-h
    down = p-e
    valley = .16+(.38-.16)*smoothstep((abs(z)-720)/550)
    inner = fair([(0,c),(.35*a,c),(.74*a,c+(h-c)*.33),(a,h)],3)
    # A growing tangent towards the crown and a rolled outer edge, without
    # a ridge across the wheel centre. Do not mix absolute and local widths.
    profile = [(0,h),(.048,h+.029*rise),(.155,h+valley*rise),
               (.31,h+.744*rise),(.492,p-.056*rise),(.61,p),
               (.719,p-.012*down),(.836,p-.152*down),
               (.924,p-.43*down),(.975,p-.73*down),(1,e)]
    outside = fair([(a+span*u,y) for u,y in profile], 3)
    section = inner[:-1]+outside
    assert all(v[0]>u[0] for u,v in zip(section,section[1:])), ("inverted V12 section",z)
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
    d=max(0,z-1990)/280.
    return z-82.8*d*d*(x/904)**2


def loft(s,z):
    return [V((s*x,y,sweep(x,z))) for x,y in deck(z)]


def fair_panel(label,rows,zs,s):
    """Use derivatives at each section, independent of the spacing at arch tangencies."""
    ob = grid(label, "Jade", 3, rows, flip=s>0)
    normals = []
    for row,z in zip(rows,zs):
        left = loft(s,max(-2320,z-.5))
        right = loft(s,min(2270,z+.5))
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
    keys = [-2320,-1717,-1000,-903,800,903,1717,2270]
    for sign in SIDES:
        keys.extend(sign*round(1310+407*cos(i*pi/42),4) for i in range(1,42))
    for z in range(-2300,2270,42):
        if 903<=abs(z)<=1717 or min(abs(z-q) for q in keys)<14:continue
        keys.append(z)
    zs=sorted(keys)
    rows=[loft(s,z) for z in zs]
    for sub in (slice(0,zs.index(-1000)+1),slice(zs.index(800),None)):
        fair_panel("Spine scuttle",[r[:KEEL+1] for r in rows[sub]],zs[sub],s)
    fair_panel("Coachwork pontoon",[r[KEEL:] for r in rows],zs,s)
    # Blend the cowl underneath the curved edges of the laminated front glass.
    grid(
        "Scuttle lip",
        "Carbon",
        5,
        [
            [(s * x, y, z) for x, y, z in row]
            for row in [
                [(0, 589, 799), (210, 584, 780), (372, 575, 751), (507, 550, 705)],
                [(0, 586, 838), (210, 582, 836), (372, 564, 828), (506, 536, 802)],
                [(0, 550, 866), (210, 539, 876), (372, 514, 869), (506, 507, 853)],
            ]
        ],
    )
    # Narrow rail sealing the capsule to its floor on the inside.
    grid("Carbon sill skin", "Carbon", 5, [[p[KEEL], (p[KEEL].x, 130, z)] for z, p in zip(zs, rows)], flip=s > 0)
    for sign in SIDES:
        f = sign == 1
        cut = [(z, r[-1]) for z, r in zip(zs, rows) if 903 <= z * sign <= 1717]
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
        liner = [[(r[1][0] - s * 6, arch(z) + 2, z), (s * 667, arch(z) + 2, z)] for (z, _), r in zip(cut, lip)]
        grid("Wheel tub", "Back", 19, liner, flip=s < 0)
        plate(
            "Inner wheel house",
            "Back",
            19,
            (s * 666, 0, 1310 * sign),
            [(-407, 101), (-407, 370)]
            + [(406 * cos(i * pi / 24), 370 + 406 * sin(i * pi / 24)) for i in range(24, -1, -1)]
            + [(407, 101)],
            5,
            Z,
            Y,
        )
        outside = [(z, p) for z, p in zip(zs, rows) if sign * z >= 1717]
        panel = []
        for z, r in outside:
            edge = r[-1]
            y = edge.y
            iz = max(0, (abs(z) - 1717) / (553 if f else 603))
            end = 110 - iz * 33
            panel.append(
                [
                    edge,
                    (edge.x+s*1.1, y - 10, edge.z),
                    (edge.x, y - 29, edge.z),
                    (edge.x - s * (22+25*sin(iz*pi)), y * 0.64, edge.z),
                    (edge.x - s * 16, end + 52, edge.z),
                    (edge.x - s * 3, end, edge.z),
                ]
            )
        grid("Wing cheek","Carbon",5,panel,flip=s>0)
        # Recessed carbon pressure duct beside the wheel, swept into the skirt.
        flank=[]
        for z,r in outside:
            edge=r[-1]
            t=(sign*z-1717)/(553 if f else 603)
            bell=sin(t*pi)
            t0=1-.46*t
            rail=[(1,0),(7,-9),(13,-26),(16,-52),(12,-82),(5,-112),(-3,-145)]
            flank.append([V((edge.x+s*(o*bell+1),edge.y+dy*t0,edge.z)) for o,dy in rail])
        grid("Shoulder flare","Carbon",5,flank,flip=s>0)
        pipe("Quarter detail","Bumper",10,[v[3] for v in flank],1.6,6)
        # Rolled edge and curved lower return on the carbon end cheeks.
        grid(
            "Fender edge",
            "Bumper",
            10,
            [
                [V(r[0]) + X * s * 1.4 - Y * 4, V(r[1]) + X * s * 2.7 + Y * 14, V(r[1]) + X * s * 1.3 + Y * 11]
                for r in panel
            ],
            flip=s > 0,
        )
        for z, r in [outside[0] if f else outside[-1]]:
            grid(
                "Wheel stop",
                "Back",
                19,
                [[r[-1], (r[-1].x, 94, z)], [(s * 664, r[-1].y - 8, z), (s * 664, 94, z)]],
            )
        for z in (903, 1717):
            x = curve(z * sign)[0]
            rounded("Arch hem", "Carbon", 5, (s * (x - 13), 235, sign * z), 24, 284, 12, 4, N=2)
        vents(s, sign)

    # Blend the black side molding into the painted clamshell at the four returns.
    for sign in SIDES:
        edge = []
        for z in [1717, 1820, 1980, 2090, 2180, 2270] if sign > 0 else [-2320, -2110, -1960, -1820, -1717]:
            x = curve(z)[0]
            y = deck(z)[-1][1]
            t = sweep(x,z)
            edge.append([(s * (x + 1), y - 6, t), (s * (x + 2), y - 20, t), (s * (x + 1), y - 31, t)])
        grid("Shoulder return", "Carbon", 5, edge, flip=s == 1)
        for k in (903, 1717):
            x = curve(k * sign)[0]
            grid(
                "Vertical tyre reveal",
                "Back",
                19,
                [[(s * i, 112, k * sign), (s * i, 372, k * sign)] for i in [668, x - 8]],
            )
    # Recessed door and channel. Finite rebates under the sill and the side inlet.
    door = [(z, r[-1]) for z, r in zip(zs, rows) if abs(z) <= 903]
    panel = []
    for z, p in door:
        scallop = max(0, 1 - abs(z + 695) / 292)
        panel.append(
            [
                p,
                (p.x - 2 * s, p.y - 8, z),
                (p.x - s * (18 + 74 * scallop), p.y - 34, z),
                (p.x - s * (49 + 99 * scallop), 257, z),
                (p.x - s * 57, 208, z),
                (p.x - s * 99, 152, z),
                (p.x - s * 32, 106, z),
                (p.x - s * 2, 93, z),
            ]
        )
    grid("Door and return", "Carbon", 5, panel, flip=s > 0)
    for sgn in SIDES:
        # Undercut carbon skirts, bright edge and a triangular exit at each arch.
        pts = [
            (s * x, y, sgn * z)
            for x, y, z in [(763, 161, 311), (804, 111, 316), (930, 96, 894), (922, 150, 895), (855, 173, 797)]
        ]
        add("Sill kick-up", "Carbon", 5, pts, [(0, 1, 2, 3, 4)], False)
        pipe(
            "Side return",
            "Bumper",
            10,
            [(s * x, y, sgn * z) for x, y, z in [(770, 162, 210), (836, 178, 689), (927, 148, 897)]],
            7,
            7,
        )
    for z, p in (door[0], door[-1]):
        # A horizontal closure pierced the valley at the wing root. Follow
        # the same section as the fender and keep the closure inside its skin.
        xs=[560]+[x for x,_ in deck(z) if x>560]
        top=[min(p.y-12,height(x,z)-5) for x in xs]
        assert all(y>95 for y in top)
        grid("Sill endcap", "Back", 19,
             [[(s*x,95,z) for x in xs],[(s*x,y,z) for x,y in zip(xs,top)]])
    grid(
        "Floating sideblade",
        "Carbon",
        5,
        [
            [[s * x, t, z] for x, t in ((575, 132), (w + 6, 91), (w + 8, 78), (560, 64))]
            for z, w in [(-903, 939), (-711, 909), (-474, 873), (347, 861), (755, 906), (903, 936)]
        ],
        flip=s > 0,
    )
    grid(
        "Blade diamond cut",
        "Bright",
        7,
        [
            [(s * (w + 9), 87, z), (s * (w + 8), 80, z)]
            for z, w in [(-903, 939), (-711, 909), (-474, 873), (347, 861), (755, 906), (903, 936)]
        ],
    )
    grid(
        "Turquoise undercut",
        "Jade",
        3,
        [
            [V((s * (curve(z)[0] - x), y, z)) for x, y in [(42, 247), (43, 223), (49, 204)]]
            for z in [-475, -405, -243, 0, 180, 302, 478, 675, 765]
        ],
        flip=s > 0,
    )
    grid(
        "Ram air inlet",
        "Louvres",
        19,
        [
            [(s * x0, y, z), (s * x1, y, z1)]
            for x0, x1, y, z, z1 in [
                (807, 749, 205, -792, -471),
                (860, 770, 298, -813, -526),
                (874, 786, 472, -838, -661),
                (909, 792, 525, -857, -684),
            ]
        ],
    )
    pipe(
        "Ram fairing",
        "Carbon",
        5,
        [(s * x, y, z) for x, y, z in [(803, 206, -790), (871, 385, -836), (907, 520, -858), (911, 550, -868)]],
        14,
    )
    markings(s)
    pipe("Clamshell shutline", "Vanes", 4, [r[KEEL] + Y * 0.5 for z, r in zip(zs, rows) if z > 803], 1.7, 6)


def vents(s, sign):
    # Reproject the slot at every corner, rather than float a flat decal over the crown.
    for i in range(4):
        x, z, w, h = (789, 1370 - i * 78, 159, 45) if sign > 0 else (694 + i * 55, -1540, 31, 216)
        outline = arc(w, h, 12, 6)
        loops = []
        for d, y in [(1.07, 2.1), (1, 5), (0.88, 4)]:
            loops.append([surf(s, x + u * d, z + v * d, y) for u, v in outline])
        grid("Duct rim", "Vanes", 4, loops, True)
        grid(
            "Slot recess",
            "Back",
            19,
            [
                [surf(s, x + w * u, z + h * v, 4.35) for u in (-0.46, -0.23, 0, 0.23, 0.46)]
                for v in (-0.433, -0.22, 0, 0.22, 0.433)
            ],
        )
        if sign > 0:
            pipe(
                "Louvre trailing edge",
                "Bumper",
                10,
                [surf(s, x + u, z - 14, 6) for u in (-63, -32, 0, 32, 63)],
                1.8,
                5,
            )


def markings(s):
    # Clip the race panel to each door station. Even the 1 follows the flare.
    def point(z, y, offset):
        x, _, _, _, _, e = curve(z)
        return V((s * (x - 49 + (y - 257) * 31 / (e - 34 - 257) + offset), y, z))

    for g, d, off in [("Pearl", 1, 2), ("Vanes", 0.964, 4)]:
        rows = []
        for i in range(10):
            t = i / 9
            rows.append(
                [
                    point(500 + (z - 500) * d, 360 + (y - 360) * d, off)
                    for z, y in ((320 + 296 * t, 260 + 3 * t), (365 + 319 * t, 476))
                ]
            )
        grid("Number shield", g, 6, rows, flip=s < 0)

    def decal(name, z, y, w, h, points, faces, o=3):
        add(name, "Pearl", 6, [point(z - s * (x + 0.138 * t) * w, y + t * h, o) for x, t in points], faces, False)

    decal(
        "Race number",
        473,
        274,
        108,
        186,
        [(-0.5, 0.76), (-0.08, 1), (0.34, 1), (0.34, 0), (-0.15, 0), (-0.15, 0.66), (-0.5, 0.52)],
        [(0, 1, 5, 6), (1, 2, 3, 4, 5)],
        6,
    )
    # Retain the plate and a team-colour flash without a game wordmark.
    for j in range(3):
        z=-25-j*81
        add("Side slash", "Jade", 3, [point(z+x,y,4.0) for x,y in
            [(25,307),(-19,307),(4,384),(48,384)]],[(0,1,2,3) if s>0 else (3,2,1,0)],False)


def nose_tail(s):
    # Inlet mouths share their upper edge with the clamshell.
    nose=loft(s,2270)
    brow=nose[:KEEL+1]
    grid("Nose fillet","Jade",3,[[p+Y*y+Z*z for p in brow] for y,z in
         [(0,0),(-3,1),(-13,0),(-18,-3),(-20,-10)]],flip=s>0)
    grid("Light pocket","Vanes",4,[nose[KEEL:],[p-Y*58-Z*9 for p in nose[KEEL:]]])
    grid(
        "Nose intake floor",
        "Carbon",
        5,
        [
            [
                V((s * x, y, z))
                for x, z in [
                    (0, 2340),
                    (490, 2360),
                    (857, 2292),
                    (966, 2206),
                    (966, 1769),
                    (939, 1712),
                    (651, 1705),
                    (0, 1705),
                ]
            ]
            for y in (54, 72)
        ],
        True,
        cap=True,
        smooth=False,
    )
    grid(
        "Central mesh",
        "Louvres",
        19,
        [[(0, 74, 2182), (490 * s, 74, 2169)], [(0, 312, 2182), (396 * s, 312, 2169)]],
    )
    grid(
        "Cowl undercut",
        "Back",
        19,
        [
            [(0, y, z), (s * x, y, z)]
            for x, y, z in [(395, 305, 2266), (422, 303, 2168), (450, 166, 1962), (691, 80, 1888)]
        ],
    )
    grid(
        "Side radiator",
        "Louvres",
        19,
        [[(430 * s, 74, 2033), (913 * s, 74, 2060)], [(400 * s, 364, 2033), (913 * s, 384, 2060)]],
    )
    for end, base, iz, tx in [(388, 504, 2265, 30), (894, 878, 2193, -12)]:
        path = [(end, 310, iz), (base, 73, iz + 3), (base + tx, 73, 2019), (end + tx, 361, 2019)]
        pts = [(s * (x + d), y, z) for d in (-8, 8) for x, y, z in path]
        add(
            "Inlet fence",
            "Carbon",
            5,
            pts,
            [(0, 1, 2, 3), (7, 6, 5, 4)] + [(j, (j + 1) % 4, 4 + (j + 1) % 4, j + 4) for j in range(4)],
            False,
        )
    grid(
        "Lower cheeks",
        "Carbon",
        5,
        [
            [(s * x, y, z) for x, y, z in r]
            for r in (
                [(827, 341, 2218), (855, 322, 2214), (869, 109, 2220), (853, 74, 2225)],
                [(904, 384, 2187), (912, 309, 2184), (928, 129, 2190), (915, 69, 2196)],
                [(934, 396, 2122), (944, 298, 2100), (944, 139, 2100), (941, 68, 2104)],
            )
        ],
    )
    for sg in SIDES:
        line = []
        for z in [1720, 1830, 1970, 2080, 2160] if sg > 0 else [-2315, -2160, -1950, -1810, -1718]:
            x = curve(z)[0]
            line.append((s * x, 110 + (0.17 if sg < 0 else 0.30) * (abs(z) - 1717), z))
        pipe("Wheelhouse chine", "Bumper", 10, line, 6, 6)
        grid(
            "Curved brake exit",
            "Carbon",
            5,
            [
                [(s * (abs(x) - 5), y + 5, z), (s * (abs(x) + 4), y, z), (s * (abs(x) + 7), 92, z)]
                for x, y, z in line
            ],
            flip=s > 0,
        )
    for y in (83, 133):
        plate(
            "Dive plane",
            "Carbon",
            5,
            (0, y, 0),
            [(s * x, z) for x, z in [(875, 2219), (973, 2114), (975, 1816), (932, 1922)]],
            6,
            X,
            Z,
        )
    edge = [
        (436, 297, 2269),
        (543, 314, 2259),
        (764, 344, 2228),
        (806, 346, 2223),
        (822, 340, 2222),
        (827, 327, 2223),
        (850, 81, 2229),
    ]
    pipe("Lamp reveal", "Back", 19, [(s * x, y, z) for x, y, z in fair(edge,4)], 18, 8)
    pipe("White lightning", "Leds", 6, [(s * x, y, z + 12) for x, y, z in fair(edge,4)], 11, 10)
    rod("Bonnet captive pin", "Bright", 7, (s * 345, 308, 2233), (s * 345, 326, 2233), 9, 10, 1)
    # Twin rear tunnels and the exhaust spine are independent of the wing pivot.
    rear = [V((x * s, y, -2320)) for x, y in deck(-2320)]
    grid("Transom brow", "Jade", 3, [[p+Y*y+Z*z for p in rear] for y,z in [(0,0),(-4,-2),(-17,-3),(-22,-3)]], flip=s < 0)
    grid("Light mask", "Carbon", 5, [[p - Y * 21 - Z * 3 for p in rear], [V((p.x, 439, -2311)) for p in rear]])
    grid(
        "Cooling exit",
        "Louvres",
        19,
        [[(s * 96, 131, -2174), (s * 922, 131, -2174)], [(s * 96, 521, -2174), (s * 922, 568, -2174)]],
    )
    grid(
        "Diffuser roof",
        "Carbon",
        5,
        [
            [
                (s * x, y, z)
                for x, y in [(205, h), (224, h + 10), (688, h + 10), (741, h - 5), (823, 93), (918, 92)]
            ]
            for z, h in [(-2350, 289), (-2270, 260), (-2050, 188), (-1820, 108), (-1720, 90)]
        ],
    )
    for x, h in [(211, 284), (460, 296), (719, 284), (897, 408)]:
        plate(
            "Diffuser strake",
            "Carbon",
            5,
            (x * s, 0, 0),
            [(-2350, 61), (-2350, h), (-2173, h * 0.82), (-1721, 96), (-1721, 70)],
            12,
            Z,
            Y,
            2,
        )
    grid(
        "Tail shoulder",
        "Carbon",
        5,
        [
            [
                V((s * x, y, z))
                for x, y in [
                    (812, 82),
                    (859, 301),
                    (869, 457),
                    (889, 538),
                    (920, 592),
                    (926, 401),
                    (924, 240),
                    (922, 114),
                    (909, 79),
                    (815, 62),
                ]
            ]
            for z in (-2321, -2111)
        ],
    )
    trail = [(76, 438), (123, 504), (164, 514), (659, 552), (780, 562), (834, 569)]
    pipe("Tail lens", "Ruby", 11, [(s * x, y, -2322) for x, y in fair(trail,3)], 20, 8)
    pipe("Tail emitter", "Stop", 11, [(s * x, y, -2338) for x, y in fair(trail,3)], 10, 10)
    # Spine rising out of the slatted engine cover.
    for a, b, g in [(0, 27, "Jade"), (27, 113, "Vanes"), (113, 325, "Back")]:
        grid(
            "V12 cover",
            "Vanes" if g == "Vanes" else g,
            4,
            [[(s*x,height(x,z)+6,z) for x in (a,(a+b)*.5,b)] for z in range(-2320,-1059,35)],
            flip=s > 0,
        )
    for i in range(11):
        z = -2160 + i * 78
        grid(
            "Extraction louvre",
            "Carbon",
            5,
            [[surf(s, x, z + t, d) for x in (124, 184, 251, 317)] for t, d in [(-30, 19), (-29, 29), (-25, 32), (32, 12)]],
            flip=s > 0,
        )
    # Wing swan neck.
    plate(
        "Wing riser",
        "Carbon",
        5,
        (s * 472, 0, 0),
        [(-2142, 587), (-2021, 603), (-2067, 999), (-2148, 1011)],
        35,
        Z,
        Y,
        4,
    )
    rounded("Wing foot", "Bumper", 10, (s * 472, 642, -2077), 77, 35, 194, 12, 4, N=2)
    for z in (-2148, -2015):
        rod("Foot lock", "Bright", 8, (s * 472, 654, z), (s * 472, 666, z), 8, 8)
    outline = [(-149, -39), (-98, -43), (121, -24), (157, -3), (156, 41), (-121, 46), (-151, 34)]
    plate("Endplate", "WingLip", 3, (s * 942, 0, 0), outline, 17, Z, Y, 3)
    grid(
        "Wing half",
        "Wing",
        5,
        [
            [
                V((s * x, y + y0 + 0.115 * z, z))
                for z, y in [
                    (-131, 38),
                    (-86, 23),
                    (-25, 7),
                    (72, -3),
                    (119, -1),
                    (147, 6),
                    (142, -8),
                    (94, -22),
                    (-22, -18),
                    (-127, 28),
                ]
            ]
            for x, y0 in [(0, 0), (448, 0), (748, 6), (937, 21)]
        ],
        True,
        flip=s < 0,
    )
    rounded("Wing pivot", "Wing", 4, (s * 472, -20, 0), 52, 42, 110, 10, N=2)


def wheels(s):
    g, b = ("RimL", "BrakeL") if s > 0 else ("RimR", "BrakeR")
    a = s * X
    # 245/282 mm tyres. The tread is generated in wheel space, with no
    # dependency on the lettering baked into the original base mesh.
    lathe("Radial carcass","TyreL" if s>0 else "TyreR",4,(0,0,0),a,
          [(-99,280),(-119,307),(-122.5,327),(-117,349),(-110,361),
           (-96,368),(-78,370),(78,370),(96,368),(110,361),(117,349),
           (122.5,327),(121,306),(111,282)],80,True)
    for name, f, pr in [
        ("Barrel", 19, [(-113, 284), (-107, 302), (97, 300), (103, 271), (-112, 267)]),
        ("Forged rim", 7, [(38, 269), (103, 269), (112, 276), (113, 295), (100, 300), (93, 289)]),
        ("Burnished edge", 8, [(107, 296), (114, 294), (115, 287), (111, 284)]),
        ("Carbon ceramic rotor", 7, [(-6, 209), (15, 211), (20, 205), (20, 89), (31, 78), (31, 44), (-7, 46)]),
    ]:
        lathe(name, g, f, (0, 0, 0), a, pr, 72 if name in ("Forged rim","Burnished edge") else 48, True)
    lathe("Drive flange", g, 10, (0, 0, 0), a, [(22, 81), (54, 82), (76, 67), (80, 56)], 28)
    lathe("Anodized centre lock", g, 3, (0, 0, 0), a, [(74, 53), (87, 55), (93, 43), (119, 41), (123, 34)], 18)
    lathe("Socket", g, 3, (0, 0, 0), a, [(85, 51), (96, 49), (102, 44)], 10)
    rod("Lock cap", g, 3, a * 121, a * 124, 34, 24, 1)
    lathe("Lock witness",g,8,(0,0,0),a,[(121,32),(124,30),(124,27)],24,True)
    for j in range(12):
        angle = tau * j / 12
        r = Y * cos(angle) + Z * sin(angle)
        d = a.cross(r)
        grid(
            "Scalloped spoke",
            g,
            8,
            [
                [
                    r * h + a * x + d * u + r * v + a * t
                    for u, v, t in [
                        (-w, 0, -13),
                        (-w, 0, 5),
                        (-w + 4, 0, 9),
                        (w - 4, 0, 9),
                        (w, 0, 5),
                        (w, 0, -13),
                    ]
                ]
                for h, x, w in [(48,76,23),(84,91,15),(151,109,11),(219,113,10),(259,108,14),(276,99,19)]
            ],
            True,
            cap=True,
        )
        for k in range(5):
            t = angle + 0.104 * k
            center = (Y * cos(t) + Z * sin(t)) * (113 + 20*k) + a * 20.8
            add(
                "Rotor drilling",
                g,
                19,
                [center + r * (4.4 * cos(tau * m / 6)) + d * (4.4 * sin(tau * m / 6)) for m in range(6)],
                [tuple(range(6))],
                False,
            )
        rod("Bobbin", g, 8, r * 84 + a * 21, r * 84 + a * 29, 5, 6)
    plate(
        "Six piston monobloc",
        b,
        10,
        (s * 8, 0, 0),
        [(-129, 66), (-135, -68), (-176, -105), (-204, -73), (-221, -21), (-221, 29), (-195, 90), (-175, 106)],
        91,
        Z,
        Y,
        6,
    )
    for y in (-51, 0, 51):
        rod("Brake retaining bolt", b, 7, (s * 47, y, -182), (s * 61, y, -182), 12, 8, 1)


def canopy(s):
    # Rows meet along a single spline for the windscreen, side pane and roof.
    # (centre-z, centre-height, edge-z, edge-height, edge-x, belt-z, belt-x, belt-height).
    guides = [
        (800, 588, 705, 551, 506, 704, 528, 528),
        (741, 617, 639, 594, 507, 635, 541, 534),
        (619, 716, 527, 682, 504, 521, 555, 539),
        (449, 846, 374, 806, 487, 389, 569, 542),
        (289, 950, 216, 898, 459, 258, 577, 544),
        (143, 1016, 91, 946, 427, 121, 583, 546),
        (33, 1045, -13, 965, 411, -8, 585, 547),
        (-129, 1061, -152, 975, 408, -141, 587, 550),
        (-385, 1067, -391, 974, 409, -369, 585, 551),
        (-555, 1057, -539, 958, 413, -525, 581, 553),
        (-710, 1018, -672, 921, 420, -659, 575, 560),
        (-843, 949, -796, 863, 438, -779, 565, 574),
        (-971, 850, -933, 772, 463, -933, 548, 605),
        (-1080, 740, -1070, 663, 488, -1074, 521, 620),
    ]
    top = []
    side = []
    sill = []
    for z, y, ze, ye, w, zb, wb, yb in through(guides, 3):
        line = [
            V((s * w * t, y + (ye - y) * t**3.25, z + (ze - z) * t * t))
            for t in (i/20 for i in range(21))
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
    grid("Panoramic windscreen", "Clear", 4, top[:19], flip=s < 0)
    grid("Roof cap", "Carbon", 5, top[18:], flip=s < 0)
    for i, j, name in [(0, 2, "Carbon"), (1, 11, "SideL" if s == 1 else "SideR"), (10, 14, "Carbon")]:
        grid("Bodyside pane" if i == 1 else "Canopy return", name, 5, side[i*3:1+(j-1)*3], flip=s < 0)
    grid("Lower frame", "Carbon", 5, sill)
    pipe("A pillar", "Carbon", 5, [row[0] for row in side], 21, 14)
    pipe("Forward window trim", "Vanes", 4, side[3], 11, 10)
    pipe("Rear pillar", "Carbon", 5, side[30], 23, 12)
    pipe("Roof bow", "Carbon", 5, top[18], 14, 12)
    pipe("Cowl seal", "Vanes", 4, top[0], 14, 8)
    pipe("Quarterlight seal", "Vanes", 4, [r[-1] + Y * 12 for r in side], 12, 8)
    grid("Rear close-out", "Carbon", 5, [top[-1], [(p.x, 560, -1094) for p in top[-1]]])
    # Mirror pods sit in pivot-local space to retain both asymmetric face angles.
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
    # Pivots sit at x=852, y=785, z=402.
    pipe(
        "Forged mirror arm",
        "Carbon",
        5,
        fair([(s * 688, 531, 456), (s * 707, 591, 451), (s * 756, 661, 441), (s * 821, 749, 433), (s * 840, 779, 421)],3),
        13,
        12,
    )
    rounded("Mirror foot", "Vanes", 4, (s * 697, height(697,455), 455), 73, 31, 108, 13, 5, N=4)


def body():
    COLORS.update({3: "00c6c1", 5: "282932", 12: "08afa9", 18: "009592"})
    PIGMENTS.update(
        {
            "Jade": "12b8ac",
            "Carbon": "1c1d23",
            "Clear": "344044",
            "SideL": "37444c",
            "SideR": "37444c",
            "WingLip": "07b2af",
            "PodL": "22242b",
            "PodR": "22242b",
            "TyreL":"202128", "TyreR":"202128",
            "BrakeL": "a9a7a3",
            "BrakeR": "a9a7a3",
            "Ruby": "9f1021",
        }
    )
    for s in SIDES:
        patches(s)
        nose_tail(s)
        wheels(s)
        canopy(s)
    rounded("Structural pan", "Back", 19, (0, 107, 0), 1329, 49, 3940, 19, N=3)
    rounded("Tub to tail", "Back", 19, (0, 315, -1690), 1314, 412, 1042, 56, N=3)
    rounded("Front crash box", "Back", 19, (0, 225, 1297), 1332, 231, 1413, 46, N=3)
    rounded("Collector", "Back", 19, (0, 318, -2231), 219, 473, 190, 39, 7)
    for y in (211, 315):
        ring("Inconel tip", "Bright", 7, (0, y, -2356), 132, 84, 21, 79, 9, N=3)
        rounded("Exhaust throat", "Back", 19, (0, y, -2331), 119, 74, 9, 16, N=3)
    rounded("Transom black", "Back", 19, (0, 434, -2194), 1759, 196, 26, 37, 3)
    rounded("Reversing light", "Reverse", 6, (0, 419, -2328), 84, 18, 8, 7, N=2)
    for s in SIDES:
        rounded("Signal", "Amber", 11, (s * 794, 306, 2223), 48, 8, 10, 3, N=2)
    grid(
        "Roof feed",
        "Carbon",
        5,
        [
            [(x, y + h, z) for x, h in arc(w, d, min(25, d * 0.44), 4)]
            for z, y, w, d in through([
                (-1178, 748, 208, 84),
                (-970, 862, 216, 108),
                (-738, 989, 224, 98),
                (-562, 1048, 222, 84),
                (-386, 1065, 221, 68),
                (-306, 1064, 203, 62),
            ],3)
        ],
        True,
        cap=True,
    )
    rounded("Roof inlet", "Back", 19, (0, 1072, -304), 180, 39, 5, 16, N=3)
    ring("Intake lip", "Vanes", 4, (0, 1072, -306), 198, 51, 21, 7, 5, N=3)
