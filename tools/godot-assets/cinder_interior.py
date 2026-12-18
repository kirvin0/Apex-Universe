"""07/B. Black vinyl and orange competition interior for the Cinder V8."""
from math import cos, sin, tau, pi
from veloce_form import V, X, Y, Z, SIDES, grid, arc, rounded, rod, pipe, ring, plate, lathe, screw, tuples, thread
from kerbside_interior import T, pad, dish

AXES = {
    "Rim": (344, 789, 123),
    "shifter": (0, 495, 56),
    "shift_boot": (0, 495, 56),
    "pedal_clutch": (461, 481, 675),
    "pedal_brake": (345, 481, 675),
    "pedal_throttle": (225, 481, 675),
}


def cell():
    pad("Footwell", (0,192,-267), 1472,46,2215,4,19)
    pad("Rear bulkhead", (0,531,-1104),1447,681,76,4,21)
    pad("Luggage shelf", (0,837,-1477),1412,52,826,2)
    pad("Firewall", (0,531,776),1435,671,64,2)
    pad("Roof liner", (0,1294,-535),1166,30,1171,2,14,5)
    pad("Mirror stay", (18,1253,-9),25,61,23,4)
    pad("Auto dim mirror", (18,1210,4),186,58,25,4,10,5)
    for s in SIDES:
        f=V((s*680,847,749))
        t=V((s*554,1264,19))
        r=V((s*564,1264,-732))
        pipe("Side hoop", T,10,[(s*652,214,686),f,t,r,(s*657,807,-737),(s*657,214,-737)],23,14)
        rod("Backstay",T,10,r,(s*614,841,-1711),19,12)
        rod("Luggage cross",T,10,r,(-s*626,834,-1567),18,12)
        rod("Shoulder mount",T,4,(s*608,962,-735),(0,962,-735),17)
        pad("Maximum travel stop", (s*645,224,-749),111,26,119,10)
        pad("Door", (s*703,519,-237),104,655,1984,1,16,6)
        pad("Door upper", (s*692,815,-242),119,79,2008,2,13,6)
        pad("Vinyl insert",(s*641,610,-96),1200,279,32,14,33,8,Z,Y)
        ring("Welt",T,3,(s*628,610,-96),1187,269,29,6,5,Z,Y*s,5)
        pad("Pull pocket",(s*624,630,178),215,98,17,19,15,4,Z,Y)
        ring("Recess surround",T,8,(s*618,630,178),206,94,12,23,11,Z,Y*s,3)
        pad("Release lever",(s*604,632,163),131,34,13,7,5,2,Z,Y)
        for z in (91,265):
            screw((s*594,630,z),-s*X,r=3.0)
        pad("Door pull",(s*609,459,-37),600,71,103,1,19,8,Z,Y)
        thread("Saddle stitch",T,18,[(s*559,484,-300),(s*559,484,230)],.83,6)
        pad("Velour mat",(s*355,218,347),485,697,10,2,27,3,X,Z)
        ring("Edge piping",T,4,(s*355,222,347),479,693,23,5,6,X,-Z,3)
        pad("Sill kick plate", (s*580,252,-78),59,935,10,7,8,2,X,Z)
        for z in (-513,-260,0,211,361):
            screw((s*580,258,z),Y,r=3.0)
        ring("Lock ferrule",T,10,(s*669,854,-528),39,23,9,3,4,X,-Z,3)
        rod("Lock plunger",T,4,(s*669,851,-528),(s*669,877,-528),6,10)
    for z in (12,-737):
        rod("Cross tube",T,10,(-556,1263,z),(556,1263,z),20,12)
    from pinnacle_interior import seats
    before=set(tuples(T))
    seats()
    for part in tuples(T):
        if part in before:continue
        for vertex in part.data.vertices:
            v=vertex.co
            v.x=v.x*1.03+(.0535 if v.x>0 else -.0535)
            v.y=v.y*.97-.010
            v.z=.214+(v.z-.175)*1.36
    for s in SIDES:
        for i in SIDES:
            pad("Harness tail",(s*344+i*58,968,-674),44,4,147,3,1,.4)
        pad("Latch",(s*493,324,-109),44,67,23,4)
        pad("Red tab",(s*493,358,-109),30,8,17,11)


def dashboard():
    pad("Knee bar",(0,703,572),1372,197,311,1,27,13)
    pad("Upper roll",(0,899,462),1325,163,123,2,25,11)
    grid("Raked cowl",T,2,[[(x,y,z) for z,y in
         [(492,978),(521,978),(567,969),(631,943),(729,883),(786,855),(809,832),(809,777),(492,778)]]
         for x in (-661,661)],True,cap=True)
    for s in SIDES:
        pad("Padded end",(s*670,828,527),69,220,236,4,12,4)
    pad("Fascia rail",(0,844,433),1320,41,95,4,9,4)
    pad("Brushed panel",(0,914,407),1350,124,39,5,9,3)
    pad("Glove box",(-388,732,413),454,169,26,1,16,6)
    pad("Latch recess",(-388,781,399),112,26,6,19,6,1)
    pad("Release blade",(-388,785,395),91,10,7,10,4,1)
    thread("Double seam",T,18,[(-594,808,398),(-180,808,398)],.58,5.9)
    for x in (-456,-399):
        plate("Passenger flash",T,6,(x,913,386),[(16,-54),(41,-54),(-5,54),(-30,54)],2)
    for x in (-602,-87,87,602):
        w=132 if abs(x)>250 else 158
        pad("Vent recess",(x,915,385),w,84,12,19,9,3)
        ring("Vent surround",T,7,(x,915,388),w+4,88,11,11,5,X,-Y,3)
        for j in (-25,0,25):
            pad("Louvre",(x,915+j,377),w-14,6,14,10,2,.8)
        pad("Tab",(x,915,368),49,8,9,7,2,.8)
    for s in SIDES:
        pad("Side demist",(s*574,982,465),85,92,4,4,10,1,X,Z)
        for j in range(7):
            pad("Slat",(s*574,986,431+12*j),76,7,5,10,2,.3)
        screw((s*618,787,419),-Z,r=4)
    # The TFT floats above the rim with hard keys in the end cheeks.
    pad("Binnacle",(344,1015,354),352,156,92,1,16,8)
    ring("Cluster reveal",T,4,(344,1015,311),297,130,10,10,8,X,-Y,4)
    for s in SIDES:
        for j in (-1,0,1):
            pad("Hard key",(344+s*158,1015+j*33,306),17,17,8,4,4,1.3)
    pad("Instrument bridge",(0,755,417),264,203,75,1,12,4)
    pad("Instruments",(0,802,381),253,87,9,5,8,3)
    pad("Switches",(0,707,381),253,82,9,5,8,3)
    for s in SIDES:
        for j in (675,834):
            screw((s*118,j,376),-Z)
    for i, label in enumerate(["oil", "water", "brake"]):
        p = V((78 - i * 78, 802, 379))
        AXES[label + "_needle"]=tuple(p-Z*21)
        lathe("Gauge housing", T, 10, p, -Z, [(-10, 30), (10, 30), (17, 28)], 24)
        lathe("Gauge dial", T, 19, p, -Z, [(15, 27), (18, 27)], 28)
        lathe("Gauge chrome ring", T, 8, p, -Z, [(16, 31), (21, 30), (23, 29), (23, 27), (19, 26)], 32, True)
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
    for i, name in enumerate(("lights", "wipers", "dim", "lamp", "hazard")):
        g = name + "_lever"
        x = 96 - i * 48
        p = V((x, 707, 364))
        AXES[g] = tuple(p)
        dish("Washer", p + Z * 15, -Z, 14, 8, 7)
        if i == 4:
            dish("Hazard", p + Z * 9, -Z, 14, 22, 11, g)
            pipe("Warning", g, 6, [p + V((dx, dy, -14)) for dx, dy in [(-7, -5), (7, -5), (0, 7)]], 0.95, 6, True)
        else:
            rod("Toggle", g, 7, p + Z * 10, p - Z * 24, 4.7, 12)
            dish("Cap", p - Z * 18, -Z, 6, 9, 8, g)
            dish("LED bezel", (x, 733, 376), -Z, 10, 5, 4)
    pad("Settings strip",(0,600,413),239,84,59,4,8,3)
    for i, name in enumerate(("fan", "temperature", "distribution")):
        p = V((73 - i * 73, 600, 382))
        g = name + "_spindle"
        AXES[g] = tuple(p)
        dish("Knob spine", p + Z * 3, -Z, 28, 5, 7)
        lathe("Encoder", g, 4, p, -Z, [(1, 25), (5, 26), (16, 26), (19, 23)], 32)
        dish("Center", p - Z * 17, -Z, 21, 4, 19)
        pad("Detent", (p + Y * 23 - Z * 15), 3, 5, 11, 3, 1, 0.3, g=g)
        for k in range(12):
            n = X * cos(k * pi / 6) + Y * sin(k * pi / 6)
            rod("Knurl", g, 10, p + n * 26 - Z * 6, p + n * 26 - Z * 16, 1.3, 5)


def controls():
    g = "Rim"
    p = V(AXES[g])
    u = Y * cos(0.30) + Z * sin(0.30)
    n = X.cross(u)
    pad("Steering column", (344, 856, 329), 138, 133, 253, 1, 25, 5)
    rod("Spline", T, 4, p + n * 32, p + n * 204, 39, 20)
    for i in range(3):
        t = [0, pi, -pi / 2][i]
        a = X * cos(t) + u * sin(t)
        b = u * cos(t) - X * sin(t)
        holes = [
            [(pos + cos(k * tau / 14) * r, sin(k * tau / 14) * r) for k in range(14)]
            for pos, r in [(62, 10.5), (90, 8.5), (116, 7)]
        ]
        plate(
            "Drilled spoke",
            g,
            7,
            p,
            [(19, -26), (115, -16), (157, -19), (157, 19), (115, 16), (19, 26)],
            9,
            a,
            b,
            1.3,
            holes,
        )
        pad("Thumb grip", p + a * 146, 33, 48, 35, 2, 14, 7, a, b, g)
    # Short alloy tabs carry the thumb switches below the holes in the horizontal spokes.
    for s in SIDES:
        pad("Thumb tab",p+s*97*X-u*24+n*2,55,26,9,10,6,1.4,X,u,g)
        pad("Switch cradle",p+s*97*X-u*30-n*5,56,28,12,4,9,2,X,u,g)
    lathe("Horn mount", g, 7, p, -n, [(-68, 31), (-21, 32), (-8, 45), (12, 45), (16, 42)], 32)
    lathe("Horn", g, 4, p, -n, [(15, 34), (21, 33), (28, 29), (30, 17)], 32)
    for i in range(6):
        screw(p + 38 * (X * cos(i * pi / 3) + u * sin(i * pi / 3)) - n * 16, -n, g, 2.4)
    for span, f in [((0.05, tau - 0.05), 2), ((-0.05, 0.05), 3)]:
        k = 88 if f == 2 else 4
        pipe(
            "Alcantara" if f == 2 else "Centre band",
            g,
            f,
            [
                p + 158 * (X * sin(t) + u * cos(t))
                for t in (span[0] + (span[1] - span[0]) * i / k for i in range(k + 1))
            ],
            18.5 if f == 2 else 19,
            12,
        )
    thread("Rim stitching",g,18,[p + 143*(X*sin(i*tau/85)+u*cos(i*tau/85))-n*11 for i in range(86)],.72,7)
    for key in ["clutch", "brake", "throttle"]:
        g = "pedal_" + key
        o = V(AXES[g])
        a = key == "throttle"
        q = o - Y * 132 - Z * 89
        pad("Pedal hanger", o + Y * 43 + Z * 11, 47, 146, 42, 10)
        rod("Pedal arm", g, 10, o, q + Z * 15, 9, 10)
        up = (Y + Z * 0.26).normalized()
        holes = [
            [(x + 6 * cos(i * tau / 9), y + 6 * sin(i * tau / 9)) for i in range(9)]
            for x in ([-10, 10] if a else [-20, 0, 20])
            for y in ([-56, -35, -14, 7, 28, 49] if a else [-28, -6, 16, 38])
        ]
        plate("Pedal face", g, 8, q, arc(46 if a else 70, 156 if a else 106, 9, 3), 7, X, up, 1.3, holes)
        pad("Pedal rubber", q + Z * 8, 43 if a else 67, 154 if a else 104, 12, 4, 8, 2, X, up, g)
    pad("Tunnel",(0,349,-36),206,258,892,1,21,6)
    pad("Tunnel top",(0,476,-46),212,881,24,2,14,5,X,Z)
    p=V(AXES["shifter"])
    ring("Brushed escutcheon",T,8,p-Y*7,180,197,12,8,19,X,-Z,4)
    for s in SIDES:
        for z in (-87,0,87):
            screw(p+X*s*80+Y+Z*z,Y,r=4)
    # Base sewn to the collar, top follows the animated stick through every gate.
    folds=[]
    for h,w,d,k in [(-7,151,168,1),(3,143,161,3),(8,138,150,6),(15,111,118,5),(21,108,116,7),
                      (31,78,98,5),(40,62,69,4),(48,57,67,5),(58,35,39,1),(67,32,32,0)]:
        folds.append([p+V((x,h+k*sin(i*.88),z)) for i,(x,z) in enumerate(arc(w,d,min(15,w*.45),6))])
    grid("Gaiter","shift_boot",1,folds,True,flip=True)
    for i in (0,7,14,21):
        pipe("Seam","shift_boot",10,[row[i] for row in folds],1,6)
    lathe("Chrome lever","shifter",8,p,Y,[(0,10),(59,12),(62,16),(70,17),(72,13),(122,13),(126,17)],26)
    lathe("Knurled shoulder","shifter",10,p,Y,[(111,13),(112,14),(118,14),(119,13)],26)
    lathe("Shift knob","shifter",8,p+Y*143,Y,[(sin(t*pi/20)*30,cos(t*pi/20)*31) for t in range(-9,10)],32)
    pad("Elbow bolster",(0,497,-289),198,66,306,2,26,14)
    for s in SIDES:
        thread("Pad seam",T,18,[(s*81,529,-393),(s*81,529,-177)],.74,5)


def interior():
    cell()
    dashboard()
    controls()
