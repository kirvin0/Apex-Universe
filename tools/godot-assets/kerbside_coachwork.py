"""Kerbside Turbo • 06/A. Rally shell and removable equipment.
All hard points in mm, +X left, +Y up, +Z in the direction of travel.
"""

from math import sin, cos, pi, tau
import bpy
from veloce_form import V, X, Y, Z, SIDES, COLORS, PIGMENTS, grid, add, plate, rod, rounded, lathe, pipe, ring

# The rear track is 20 mm wider. Keep mudguards separate from the spinning rims.
P = "Purple"
G = "Acid"
C = "Cladding"
B = "Black"
M = "Steel"
W = "Pearl"
# Longitudinal stations shared by the hood, belt, wings and door glazing.
DECK = [
    (-2110, 748, 977),
    (-2030, 770, 995),
    (-1930, 780, 998),
    (-1720, 789, 995),
    (-1200, 792, 994),
    (-650, 790, 995),
    (0, 790, 994),
    (640, 790, 997),
    (892, 794, 1009),
    (1200, 798, 1005),
    (1480, 795, 990),
    (1690, 790, 963),
    (1860, 783, 928),
    (2055, 757, 862),
    (2102, 737, 841),
]


def edge(z, k=1):
    for a, b in zip(DECK, DECK[1:]):
        if z <= b[0]:
            return a[k] + max(0, (z - a[0]) / (b[0] - a[0])) * (b[k] - a[k])
    return DECK[-1][k]


def bolt(p, n, r=6):
    p = V(p)
    rod("Serrated washer", B, 19, p - n * 2, p + n * 1, r + 2, 8)
    rod("Fastener", M, 8, p + n, p + n * 5, r, 6, 0.7)


def label(text, g, center, right, up, width, height):
    # Tessellate lettering once in Blender. No font or canvas draws at runtime.
    font = bpy.data.curves.new("Rally stencil", "FONT")
    font.body = text
    font.align_x = "CENTER"
    font.align_y = "CENTER"
    font.resolution_u = 3
    font.shear = 0.19
    font.offset = 0.012 if text != "1" else 0.032
    font.fill_mode = "BOTH"
    ob = bpy.data.objects.new("Stencil", font)
    bpy.context.scene.collection.objects.link(ob)
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = ev.to_mesh()
    vs = [v.co.copy() for v in mesh.vertices]

    def extent(axis):
        a, b = min(p[axis] for p in vs), max(p[axis] for p in vs)
        return (a + b) / 2, b - a

    cx, w = extent(0)
    cy, h = extent(1)
    pts = [V(center) + right * (v.x - cx) * width / w + up * (v.y - cy) * height / h for v in vs]
    add(text, g, 6, pts, [tuple(f.vertices) for f in mesh.polygons], False)
    ev.to_mesh_clear()
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.curves.remove(font)


def side(s):
    # Embossed clamshell and straight door skin, rolled over into the window seals.
    cuts = sorted(
        set(
            [z for z, x, y in DECK]
            + [
                center + x
                for center in (-1230, 1230)
                for x in (-522, -479, -433, -352, -267, -220, 0, 220, 267, 352, 433, 479, 522)
            ]
        )
    )
    rows = []
    for z in cuts:
        d = abs(abs(z) - 1230)
        low = 425 if abs(z) > 1810 else 321
        if d <= 479:
            low = 853 if d <= 267 else 853 - (d - 267) * 1.47
        w = edge(z)
        h = edge(z, 2)
        rows.append(
            [V((s * (w - i), y, z)) for i, y in [(38, h + 14), (14, h + 9), (3, h), (0, h - 19), (0, low)]]
        )
    grid("Flank", P, 3, rows, flip=s > 0)
    for z0, z1 in ((892, 2102), (-2110, -1820)):
        rows = []
        for z in [a for a in cuts if z0 <= a <= z1] + ([-1820] if z1 == -1820 else []):
            h = edge(z, 2)
            w = edge(z)
            rows.append(
                [
                    V((s * x, h + y, z))
                    for x, y in (
                        (0, 37),
                        (234, 35),
                        (367, 29),
                        (416, 23),
                        (440, 29),
                        (482, 45),
                        (555, 48),
                        (626, 34),
                        (w - 38, 14),
                    )
                ]
            )
        grid("Bonnet and tail", P, 3, rows, flip=s > 0)
        pipe("Panel gap", B, 19, [row[3] + Y for row in rows], 1.7, 5)
    # A tapered fluorescent spear on each front wing.
    rows = []
    for z in (892, 1200, 1480, 1690, 1860, 2020):
        t = (z - 892) / 1128
        u, v = 482 + 88 * t, 625 - 52 * t
        rows.append([(s * x, edge(z, 2) + y, z) for x, y in [(u, 49), (555, 50), (v, 36 + 10 * t)]])
    grid("Wing stripe", G, 3, rows, flip=s > 0)
    # Black waist vinyl, two stripes and bright lower sill.
    for y, h, mat in [(585, 316, B), (800, 79, G), (682, 72, G), (435, 17, G), (391, 56, M)]:
        rounded("Door film", mat, 3, (s * (791 + int(mat == G) * 2), y, 0), 1588, h, 3, 1, 0, Z, Y, 1)
    for z in (686, -617):
        pipe(
            "Door shutline", B, 19, [(s * 796, yr, z + (yr - 344) * 0.026) for yr in (340, 470, 897, 994)], 2.3, 6
        )
    for y, h in ((338, 41), (309, 24)):
        rounded("Rocker rail", M if y == 338 else C, 7, (s * 788, y, 0), 1565, h, 46, 9, 3, Z, Y, 2)
    for x, g, w, h in [(797, W, 385, 490), (800, B, 370, 475)]:
        rounded("Race plaque", g, 6, (s * x, 671, 247), w, h, 4, 8, 1, Z, Y, 2)
    label("1", W, (s * 804, 669, 247), -Z * s, Y, 142, 344)
    label("KERBSIDE TURBO", B, (s * 798, 800, -257), -Z * s, Y, 554, 47)
    label("APEX", W, (s * 798, 573, -291), -Z * s, Y, 362, 97)
    rounded("Door release well", B, 4, (s * 795, 922, -464), 166, 46, 12, 16, 5, Z, Y, 3)
    rounded("Pull", C, 10, (s * 814, 927, -464), 149, 22, 23, 8, 3, Z, Y, 2)
    for dz in (-62, 62):
        rod("Handle pin", C, 10, (s * 791, 927, -464 + dz), (s * 818, 927, -464 + dz), 9, 7)
    bolt((s * 794, 919, -570), X * s, 9)
    for end in (-1, 1):
        arch(s, 1230 * end)
    # The green cage is visible through a fixed backlight and split quarter windows.
    front = [(655, 1005, 880), (651, 1036, 837), (569, 1491, 263), (557, 1537, 215)]
    rear = [(560, 1530, -1190), (577, 1483, -1254), (723, 1014, -1926)]
    for tag, pts, mat in [("Windshield", front, "Clear"), ("Rear hatch", rear, "Smoked")]:
        pane = [
            [
                (s * x * t, y + 7 * (1 - t * t), z + (10 if tag == "Windshield" else -10) * (1 - t * t))
                for t in (0, 0.52, 0.86, 1)
            ]
            for x, y, z in pts
        ]
        grid(tag, mat, 4, pane, flip=s < 0)
        for row in (pane[0], pane[-1]):
            pipe("Bonded seal", B, 4, row, 13, 8)
        pipe("Structural surround", B, 4, [V(row[-1]) for row in pane], 28 if tag == "Windshield" else 24, 9)
    # Shares the inside edge with the windshield pillar.
    frontglass = [(655, 1005, 880), (569, 1491, 263), (573, 1491, -493), (712, 1006, -511)]
    rearGlass = [(713, 1006, -591), (579, 1491, -567), (581, 1490, -1138), (713, 1006, -1758)]

    def pane(name, mat, path):
        v = [V((s * x, y, z)) for x, y, z in path]
        add(name, mat, 4, v, [(0, 1, 2, 3)], False)
        pipe("Door seal", B, 4, v, 17, 8, True)
        return v

    a = pane("Door glass", "SideL" if s > 0 else "SideR", frontglass)
    b = pane("Rear glass", "Smoked", rearGlass)
    grid("B pillar", B, 4, [[a[2], b[1]], [a[3], b[0]]])
    grid(
        "Quarter panel",
        P,
        3,
        [
            [b[2], (s * 560, 1530, -1190), (s * 577, 1483, -1254)],
            [b[3], (s * 706, 1014, -1850), (s * 723, 1014, -1926)],
        ],
    )
    grid(
        "Belt moulding",
        P,
        3,
        [
            [(s * x, y, z), (s * (edge(z) - 35), edge(z, 2) + 13, z)]
            for x, y, z in [frontglass[0], frontglass[3], rearGlass[0], rearGlass[3], rear[-1]]
        ],
        flip=s > 0,
    )
    grid(
        "Roof shoulder",
        P,
        3,
        [
            [(s * x, y, z), (s * 558, 1541, z), (s * 505, 1564, z)]
            for x, y, z in [frontglass[1], frontglass[2], rearGlass[1], rearGlass[2], rear[0]]
        ],
        flip=s > 0,
    )
    # Mirror pivot xyz=(973,1104,636). The foot overlaps the window rail.
    tag = "PodL" if s > 0 else "PodR"
    rounded("Mirror shell", tag, 4, (0, 0, 45), 192, 102, 76, 23, 16, N=4)
    ring("Mirror rubber", tag, 4, (0, 0, 2), 191, 97, 20, 11, 12, X, -Y, 4)
    pipe(
        "Cast mirror foot",
        C,
        10,
        [(s * 698, 995, 646), (s * 760, 1026, 645), (s * 854, 1032, 681), (s * 933, 1065, 688)],
        19,
        9,
    )
    rounded("Mirror bracket", B, 4, (s * 714, 1009, 668), 92, 123, 22, 15, 4, X, Z, 2)


def arch(s, z):
    # All four arches share the same open throat and stone guard return.
    # Trace left/right with a common polygonal flange, visible bolt heads and liner.
    outer = [(-556, 350), (-519, 634), (-327, 966), (-260, 980), (265, 980), (336, 954), (510, 648), (558, 350)]
    inner = [(-435, 309), (-409, 550), (-244, 817), (-204, 837), (205, 837), (251, 816), (410, 551), (441, 315)]
    path = []
    for (x, y), (a, b) in zip(outer, inner):
        q = V((s * (edge(z + x) - 7), y, z + x))
        t = V((s * 887, b, z + a))
        path.append([q, q.lerp(t, 0.12) + X * s * 18, q.lerp(t, 0.76) + X * s * 25, t, (s * 842, b - 1, z + a)])
    grid("Overfender", C, 4, path, flip=s > 0)
    pipe("Compression lip", B, 4, [r[3] for r in path], 7, 7)
    grid("Black liner", B, 19, [[(s * 843, y, z + x), (s * 607, y, z + x)] for x, y in inner], flip=s < 0)
    plate("Wheel well", B, 19, (s * 608, 0, z), inner, 8, Z, Y)
    for i, (r, t) in enumerate(zip(path, path[1:])):
        for j in [0.14, 0.49, 0.87] if i in (1, 3, 5) else [0.37, 0.83] if i in (0, 6) else []:
            point = r[1].lerp(t[1], j).lerp(r[2].lerp(t[2], j), 0.52)
            bolt(point, X * s, 6)
    plate(
        "Stone apron", B, 4, (s * 754, 0, z - 461), [(-117, 143), (119, 143), (119, 419), (-108, 431)], 12, X, Y, 4
    )
    for i in (-84, 0, 84):
        bolt((s * 754 + i, 349, z - 467), -Z, 7)
    # Spring visible above the chunky shoulder of the tyre, anchored in the turret.
    rod("Strut seat", C, 7, (s * 696, 857, z), (s * 696, 919, z), 37, 14)
    rod("Isolator", B, 19, (s * 696, 895, z), (s * 696, 909, z), 59, 13)
    # Share a local helix mesh between four separately compressed corners.
    if z > 0 and s > 0:
        pipe(
            "Rally coil",
            "Coil",
            3,
            [(54 * cos(k * pi / 6), -k * 2.5, 54 * sin(k * pi / 6)) for k in range(49)],
            7,
            7,
        )


def spot(x, y, z, r, roof=False):
    p = V((x, y, z))
    lathe(
        "Cibie shell",
        C,
        4,
        p,
        Z,
        [(-81, r * 0.42), (-72, r * 0.69), (-34, r), (-4, r), (0, r - 2), (1, r - 12)],
        24,
    )
    lathe("Bezel", M, 8, p, Z, [(-6, r - 3), (4, r - 3), (6, r - 6), (5, r - 10)], 24, True)
    lathe("Reflector", "Leds", 6, p, Z, [(1, r - 10), (6, r * 0.57), (7, r * 0.12)], 24)
    rod("Lamp filament", W, 6, p + Z * 6, p + Z * 9, r * 0.17, 12)
    for k in (-0.68, -0.46, -0.23, 0, 0.23, 0.46, 0.68):
        h = r * (0.77 - k * k) ** 0.5
        a = p + X * (r * k) + Z * 7
        rod("Lens flute", M, 8, a - Y * h, a + Y * h, 1.65, 5)
    for k in (-0.39, 0.39):
        rod(
            "Lens prism", M, 8, p + Y * r * k - X * r * 0.77 + Z * 7, p + Y * r * k + X * r * 0.77 + Z * 7, 1.25, 5
        )
    rod("Spot bracket", B, 4, p - Z * 47 - Y * 48, p - Z * 47 - Y * (r + 16), 18, 8)
    if roof:
        for i in (-1, 1):
            rod("Barrel lug", M, 7, p + i * X * 0.94 * r - Z * 18, p + i * X * 1.04 * r - Z * 18, 9, 8)


def lamps_and_guards():
    rounded("Lower crossmember", C, 4, (0, 526, 2040), 1501, 149, 116, 29, 12, N=3)
    rounded("Intake", B, 4, (0, 669, 2015), 1364, 327, 74, 35, 7)
    rounded("Mesh", "Louvres", 19, (0, 670, 2056), 1154, 230, 8, 21, 0, N=2)
    ring("Grille frame", C, 10, (0, 670, 2047), 1146, 243, 19, 17, 13, N=3)
    # Centre light bar and three large lamps.
    rod("Cross stay", C, 10, (-414, 589, 2072), (414, 589, 2072), 19, 10)
    for x in (-242, 0, 242):
        spot(x, 697, 2143, 104)
    for x in (-304, -101, 101, 304):
        spot(x, 1696, 174, 94, True)
    rod("Roof crossbar", C, 10, (-520, 1598, 127), (520, 1598, 127), 18, 12)
    for s in SIDES:
        y = 780
        rounded("Headlamp back", B, 4, (s * 557, y, 2069), 423, 135, 90, 25, 11)
        ring("Retaining frame", C, 4, (s * 557, y, 2111), 420, 132, 21, 15, 12, N=3)
        rounded("Headlight reflector", M, 7, (s * 557, y, 2114), 379, 96, 10, 13, 3, N=3)
        rounded("Beam", "Leds", 6, (s * 557, y, 2121), 347, 64, 8, 11, 3, N=3)
        rounded("Centre filament", W, 6, (s * 557, y, 2126), 337, 8, 3, 3, N=2)
        rounded("Blinker", "Amber", 11, (s * 726, 705, 2116), 54, 11, 6, 5, N=2)
        # Armour at the bumper ends wraps behind the upper fender tip.
        rounded("Crash pad", C, 4, (s * 658, 542, 2011), 279, 264, 213, 22, 10, N=3)
        rounded("Tow slot", B, 19, (s * 626, 576, 2119), 88, 127, 11, 12, 4, N=2)
        ring("Tow slot return", C, 4, (s * 626, 576, 2117), 101, 144, 13, 15, 10, N=2)
        for h in range(3):
            rounded("Air blade", C, 10, (s * 626, 550 + h * 21, 2127), 71, 6, 6, 2, N=1)
        for x, y in [(554, 651), (748, 653), (751, 449), (555, 468), (325, 560)]:
            bolt((x * s, y, 2119 if x != 325 else 2098), Z)
        # Front steel shackle with a real open eye.
        p = V((s * 421, 481, 2121))
        for i in (-1, 1):
            rounded("Eye lug", B, 19, p + i * X * 32 - Z * 26, 24, 57, 79, 10, 3, N=2)
        rod("Eye pin", M, 8, p - X * 64, p + X * 64, 13, 10)
        pipe(
            "Recovery eye",
            G,
            3,
            [p + X * 51, p + X * 57 - Y * 53]
            + [p + V((57 * cos(i * pi / 10), -53 - 57 * sin(i * pi / 10), 3)) for i in range(1, 11)]
            + [p - X * 51],
            12,
            9,
        )
        for z in (2055, -2055):
            rounded("Corner shield", C, 4, (s * 772, 554, z), 183, 239, 63, 18, 6, Z, Y, 2)
            for x in (-55, 55):
                bolt((s * 804, 619, z + x), s * X, 5)
    for front in (1, -1):
        for s in SIDES:
            rounded("Reinforced return", C, 10, (s * 655, 430, front * 1921), 286, 94, 352, 23, 9, N=2)
            rounded("Inner return", B, 4, (s * 508, 447, front * 2015), 237, 71, 122, 21, 6, N=2)
        # Centre sump and rear differential guards with punched vents and rivets.
        z = front * 2084 if front == 1 else -2093
        a = V((0, 0.82, 0.572 * front)).normalized()
        plate(
            "Sump plate",
            M,
            7,
            (0, 387 if front == 1 else 406, z),
            [(-358, -96), (358, -96), (328, 96), (-328, 96)],
            14,
            X,
            a,
            4,
            [[(x - 51, -22), (x + 50, -22), (x + 55, 28), (x - 56, 28)] for x in (-205, 0, 205)],
        )
        rounded("Sump shadow", B, 4, (0, 396 if front == 1 else 415, z - 24 * front), 664, 176, 15, 16, 2, X, a, 2)
        for x in (-298, 298):
            bolt((x, 439 if front == 1 else 458, z + 46 * front), X.cross(a) * front, 6)
    # Hatch panel, two horizontal LED blades at each corner.
    rounded("Hatch skin", P, 3, (0, 778, -2063), 1502, 404, 103, 23, 10)
    rounded("Tail reveal", B, 4, (0, 801, -2117), 1458, 239, 22, 17, 6)
    label("APEX", W, (0, 802, -2131), -X, Y, 342, 83)
    rounded("Rear valance", C, 4, (0, 547, -2041), 1555, 186, 198, 30, 12)
    for s in SIDES:
        for y in (746, 856):
            rounded("Lamp seal", C, 4, (s * 530, y, -2130), 378, 98, 19, 12, 3, N=3)
            rounded("Lens", "Ruby", 11, (s * 530, y, -2138), 356, 79, 17, 12, 3, N=3)
            rounded("Light guide", "Stop", 11, (s * 530, y, -2148), 332, 34, 8, 9, 3, N=3)
            rounded("Hot strip", "Hot", 11, (s * 530, y, -2153), 319, 10, 3, 4, N=2)
        rounded("Reverse lamp", "Reverse", 6, (s * 555, 655, -2137), 126, 14, 7, 5, N=2)
        for x in (406, 694):
            for y in (497, 586):
                bolt((s * x, y, -2141), -Z, 7)
        lathe(
            "Exhaust rolled tip",
            M,
            7,
            (s * 484, 374, -2075),
            -Z,
            [(-136, 42), (69, 42), (76, 39), (75, 34), (33, 33)],
            21,
            True,
        )
        rod("Tailpipe", B, 19, (s * 484, 374, -2109), (s * 484, 374, -2125), 33, 18)


def shell():
    rounded("Firewall", B, 19, (0, 693, 912), 1416, 627, 83, 31, 5)
    rounded("Undertray", B, 19, (0, 339, 0), 1223, 107, 3979, 45, 11)
    rounded("Sill box", B, 19, (0, 363, 0), 1510, 107, 1587, 33, 8)
    rounded("Nose inner", B, 19, (0, 647, 1449), 1229, 507, 1193, 44, 12)
    rounded("Rear inner", B, 19, (0, 681, -1499), 1229, 532, 1085, 44, 12)
    rounded("Roof skin", P, 3, (0, 1541, -477), 1135, 1520, 65, 58, 27, X, Z, 5)
    # Hood scoop is open at the front. Its lip sits on the same loft as the bonnet.
    grid(
        "Scoop",
        P,
        3,
        [
            [
                (x * w, y + h * t, z)
                for x, t in [(-1, 0), (-0.87, 0.81), (-0.76, 1), (0.76, 1), (0.87, 0.81), (1, 0)]
            ]
            for z, w, h, y in [
                (955, 174, 10, 1045),
                (1200, 211, 57, 1034),
                (1455, 243, 103, 1018),
                (1504, 238, 105, 1011),
            ]
        ],
        flip=True,
    )
    rounded("Intake mesh", "Louvres", 19, (0, 1063, 1501), 394, 90, 10, 24, 2, N=3)
    ring("Intake reveal", B, 4, (0, 1065, 1506), 410, 93, 26, 10, 8, N=3)
    for s in SIDES:
        side(s)
        for z in (125, -439, -1026):
            rounded("Luggage shoe", B, 4, (s * 443, 1583, z), 71, 36, 140, 11, 3, N=2)
            for dz in (-51, 51):
                bolt((s * 443, 1602, z + dz), Y)
        rod("Roof rail", C, 4, (s * 443, 1601, 183), (s * 443, 1601, -1116), 16, 10)
        plate(
            "Wing riser",
            C,
            4,
            (s * 565, 0, 0),
            [(-1736, 1157), (-1599, 1261), (-1919, 1572), (-2032, 1572)],
            46,
            Z,
            Y,
            6,
        )
        rod("Rear stay", C, 4, (s * 534, 1516, -1089), (s * 573, 1566, -1970), 22, 9)
        plate(
            "Endplate",
            C,
            4,
            (s * 774, 0, 0),
            [(-2134, 1503), (-1850, 1529), (-1799, 1611), (-2124, 1622)],
            19,
            Z,
            Y,
            5,
        )
        for z in (-2066, -1917):
            bolt((s * 785, 1573, z), s * X, 7)
    grid(
        "Rally spoiler",
        "Wing",
        4,
        [
            [
                (x, y, z + 1970)
                for z, y in [
                    (-2114, 9),
                    (-1977, 9),
                    (-1810, 17),
                    (-1800, 2),
                    (-1862, -16),
                    (-1987, -22),
                    (-2116, -6),
                ]
            ]
            for x in (-774, 774)
        ],
        True,
        cap=True,
    )
    rod("Aerial base", B, 4, (0, 1565, -1083), (0, 1607, -1083), 17, 10)
    rod("Aerial", B, 4, (0, 1599, -1083), (0, 1710, -1164), 3, 6)
    lamps_and_guards()


def wheels(s):
    a = X * s
    g = "RimL" if s > 0 else "RimR"
    rubber = "TyreL" if s > 0 else "TyreR"
    # The lower perch is fixed to the upright, not the spinning tyre.
    clamp = "BrakeL" if s > 0 else "BrakeR"
    dx = (696 - 765) * s
    rod("Damper", clamp, 7, (dx, 393, 0), (dx, 499, 0), 24, 14)
    rod("Lower seat", clamp, 10, (dx, 388, 0), (dx, 405, 0), 61, 16)
    pipe(
        "Strut tube",
        clamp,
        10,
        [(-151 * s, 3, 0), (-151 * s, 312, 0), (-141 * s, 363, 0), (-112 * s, 399, 0), (dx, 399, 0)],
        18,
        10,
    )
    rod("Knuckle", clamp, 10, (-151 * s, 0, 0), (-21 * s, 0, 0), 30, 12)
    for name, f, pr in [
        ("Barrel", 10, [(-96, 213), (96, 213), (98, 204), (-95, 198)]),
        ("Forged step", 7, [(95, 209), (88, 224), (108, 223), (106, 209), (94, 200), (40, 202)]),
        ("Rim polish", 8, [(103, 223), (109, 224), (110, 218), (108, 215)]),
        ("Brake rotor", 7, [(-14, 165), (16, 165), (21, 161), (21, 84), (30, 70), (30, 39), (-14, 39)]),
    ]:
        lathe(name, g, f, (0, 0, 0), a, pr, 44, True)
    lathe(
        "Offroad carcass",
        rubber,
        19,
        (0, 0, 0),
        a,
        [
            (-89, 212),
            (-105, 218),
            (-116, 249),
            (-118, 302),
            (-116, 331),
            (-93, 356),
            (-77, 363),
            (65, 363),
            (89, 358),
            (112, 338),
            (118, 305),
            (118, 266),
            (116, 242),
            (108, 220),
            (92, 217),
        ],
        44,
        True,
    )
    for r in (234, 241, 313, 327):
        lathe("Raised bead", rubber, 19, (0, 0, 0), a, [(116, r - 3), (120, r), (116, r + 3)], 44, False, False)
    # Stagger the tread blocks. The unloaded outer radius is 380 mm.
    for j in range(34):
        for lane in (-2, -1, 0, 1, 2):
            angle = tau * (j + 0.29 * (lane % 2)) / 34
            r = Y * cos(angle) + Z * sin(angle)
            u = a.cross(r)
            side = abs(lane) == 2
            start = 304 if side else 358
            height = 372 if side else 379
            grid(
                "Shoulder lug" if side else "Chevron",
                rubber,
                4,
                [
                    [
                        r * h + u * (y + (0.43 if lane >= 0 else -0.43) * x) + a * (lane * 43 + x * t)
                        for x, y in [(-21, -22), (11, -22), (20, -13), (20, 21), (-11, 21), (-21, 13)]
                    ]
                    for h, t in [(start, 1.92 if side else 1), (height, 1.24 if side else 0.91)]
                ],
                True,
                cap=True,
                flip=True,
                smooth=False,
            )
    rod("Hat", g, 10, a * 22, a * 70, 82, 20, 4)
    rod("Hub", g, 3, a * 51, a * 98, 50, 16, 6)
    rod("Centre", g, 10, a * 97, a * 103, 32, 12)
    rod("Lock", g, 3, a * 104, a * 109, 22, 10)
    for i in range(5):
        t = tau * i / 5
        r = Y * cos(t) + Z * sin(t)
        v = a.cross(r)
        grid(
            "Forged spoke",
            g,
            8,
            [
                [
                    r * h + a * (x + k) + v * j
                    for j, k in [(-w, -15), (-w, 2), (-w + 4, 7), (w - 4, 7), (w, 2), (w, -15)]
                ]
                for h, x, w in [(42, 64, 32), (74, 75, 38), (121, 89, 29), (181, 90, 32), (211, 81, 41)]
            ],
            True,
            cap=True,
            flip=True,
        )
        for j in range(6):
            o = r * (94 + 11 * j) + v * (28 + 3 * j) + a * 22
            add(
                "Rotor groove",
                g,
                19,
                [o + r * 3 * cos(tau * m / 6) + v * 3 * sin(tau * m / 6) for m in range(6)],
                [tuple(range(6))],
                False,
            )
        b = t + pi / 5
        u = Y * cos(b) + Z * sin(b)
        rod("Lug base", g, 19, u * 63 + a * 66, u * 63 + a * 79, 13, 9)
        rod("Lug", g, 7, u * 63 + a * 76, u * 63 + a * 86, 9, 6)
    b = "BrakeL" if s > 0 else "BrakeR"
    rounded("Rally clamp", b, 10, (s * 12, 18, -141), 85, 149, 67, 20, 7, Z, Y, 3)
    for y in (-10, 51):
        rod("Pad pin", b, 8, (s * 39, y, -140), (s * 49, y, -140), 12, 8)


def body():
    COLORS.update({3: "84e62a", 5: "282931", 12: "76df31", 18: "63d129"})
    PIGMENTS.update(
        {
            "Wing": "34343d",
            "Coil": "76e818",
            P: "7b2ac3",
            B: "101219",
            C: "34343d",
            G: "76e818",
            M: "b1ada9",
            W: "fcfbf4",
            "SideL": "33434f",
            "SideR": "33434f",
            "Clear": "3e505e",
            "Smoked": "242b3e",
            "Hot": "ff6e58",
            "PodL": "28282e",
            "PodR": "28282e",
            "TyreL": "1c1c21",
            "TyreR": "1c1c21",
            "Ruby": "961425",
            "BrakeL": "929590",
            "BrakeR": "929590",
            "Louvres": "090b0e",
        }
    )
    shell()
    for s in SIDES:
        wheels(s)
