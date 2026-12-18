"""08/B. Dual-row Volt cabin. Static finishes and animated controls in car space."""
from math import cos, sin, tau, pi
from veloce_form import V, X, Y, Z, SIDES, grid, arc, rounded, rod, pipe, ring, plate, lathe, screw, thread
from kerbside_interior import T, pad
from volt_coachwork import flash

AXES = {
    "Rim": (348, 852, 87),
    "shifter": (0, 666, 5),
    "pedal_brake": (370, 549, 637),
    "pedal_throttle": (245, 549, 637),
}


def cell():
    pad("Footwell",(0,221,-483),1557,56,2554,4,19)
    pad("Rear bulkhead",(0,538,-1655),1553,651,88,4,24)
    pad("Luggage shelf",(0,896,-1740),1511,49,645,2)
    pad("Firewall",(0,583,731),1578,707,80,2)
    pad("Front header",(0,1431,-83),1269,46,203,2,19,7)
    pad("Rear header",(0,1427,-1495),1305,40,230,2,18,6)
    pad("Sky bridge",(0,1476,-734),1297,42,238,2,17,5)
    pad("Mirror stay",(17,1404,117),25,58,18,4)
    rod("Mirror arm",T,4,(17,1428,-32),(17,1412,117),16)
    for s in SIDES:
        pad("Cantrail",(s*606,1441,-784),171,50,1487,2,19,6)
        pipe("Screen liner",T,1,[(s*749,944,688),(s*667,1290,151),(s*627,1414,-22)],34,14)
        pipe("B pillar",T,2,[(s*660,1437,-297),(s*755,949,-298)],44,14)
        pipe("Quarter lining",T,2,[(s*648,1428,-1138),(s*751,952,-1186)],38,12)
        pad("Door",(s*775,577,-476),152,729,2361,1,24,7)
        pad("Door upper",(s*776,912,-252),151,78,1907,2,16,5)
        pad("Boot side",(s*754,700,-1556),171,565,758,2,20,7)
        for z,shift in [(168,0),(-702,-910)]:
            pad("Door bolster",(s*713,932,z),767,69,67,2,23,9,Z,Y)
            pad("Door fabric",(s*694,777,z),735,234,21,17,22,6,Z,Y)
            for y in [696,872]:
                pipe("Light guide",T,12,[(s*680,y,z-338),(s*680,y,z+338),(s*694,y,z+365)],2.3,8)
            pad("Pull pocket",(s*679,764,z+76),193,49,20,19,17,6,Z,Y)
            pad("Brushed pull",(s*667,764,z+76),181,37,18,7,12,6,Z,Y)
            pad("Elbow support",(s*643,586,z-25),522,74,134,2,28,12,Z,Y)
            thread("Seam",T,18,[(s*578,605,z-246),(s*578,605,z+182)],.8,9)
            pad("Speaker",(s*695,445,z+202),211,180,22,4,43,8,Z,Y)
            for j in range(13):
                pad("Louvre",(s*682,383+j*10,z+201),153,3,4,10,1,.6,Z,Y)
            for i in [0,1] if shift else [0]:
                pad("Door key",(s*636,626,z+24+75*i),64,37,9,10,4,2,Z,X)
                pad("Key mark",(s*636,631,z+35+75*i),6,18,1,20,.4,.2,Z,X)
        pad("Velour mat",(s*363,253,340),464,654,10,2,35,3,X,Z)
        ring("Edge piping",T,3,(s*363,256,340),461,647,32,5,4,X,-Z,4)
        pad("Sill kick plate",(s*636,286,-83),75,982,12,7,6,2,X,Z)
        for z in (-415,-206,9,204,348):
            screw((s*636,294,z),Y,r=2.8)
        seat(s,False)
        seat(s,True)
    pad("Rear armrest",(0,737,-1367),284,486,131,2,29,11)
    pad("Centre headrest",(0,1078,-1417),226,151,108,2,40,17)
    pad("Centre seat",(0,440,-1191),331,157,476,2,38,12)


def seat(s,rear):
    x=348*s
    z=-379-(868 if rear else 0)
    if not rear:
        for i in SIDES:
            pad("Seat rail",(x+165*i,287,z+30),37,67,517,10,9,4)
            pad("Slide",(x+165*i,335,z+30),44,31,497,7,5,2)
    pad("Seat shell",(x,391,z),452,114,510,4,38,14)
    # Profiled cushion and bolsters. Each section carries the same fabric boundary.
    pad("Cushion",(x,463,z+32),332,124,449,17,43,25)
    for i in SIDES:
        path=[(x+i*104,524,z-165),(x+i*104,526,z+202),(x+i*104,518,z+246),(x+i*104,488,z+258)]
        thread("Cushion seam",T,1,path,.78,9)
        pad("Seat wing",(x+i*180,477,z+25),93,164,481,2,42,26)
        pipe("Cushion welt",T,10,[(x+i*162,557,z-194),(x+i*162,557,z+222),(x+i*162,537,z+255)],2,7)
    pad("Seat stripe",(x+s*67,525,z+28),39,422,5,3,2,1,X,Z)
    up=V((0,.982,-.189))
    outward=X.cross(up)
    mid=V((x,763,z-210))
    pad("Backrest",mid,405,564,124,2,59,22,X,up)
    pad("Back insert",mid+outward*56,294,521,56,17,36,13,X,up)
    for i in SIDES:
        row=[]
        seam=[]
        for h,w,d in [(-279,35,58),(-244,53,74),(-131,60,98),(25,55,92),(132,56,79),(225,42,60),(264,32,48),(272,25,42)]:
            p=mid+i*X*167+up*h+outward*41
            row.append([p+X*(w*cos(j*tau/16))+outward*(d*sin(j*tau/16)) for j in range(16)])
            seam.append(p+outward*d+X*3)
        grid("Seat bolster",T,2,row,True,cap=True,flip=True)
        pipe("Bolster piping",T,10,seam,1.7,7)
        thread("Bolster stitching",T,18,[p-X*4 for p in seam],.65,8)
        rod("Headrest post",T,7,(x+i*59,983,z-254),(x+i*59,1100,z-276),7,12)
    for h in [-103,121]:
        pipe("Lumbar seam",T,1,[mid+X*i*136+outward*84+up*h for i in SIDES],1.6,7)
    pad("Head pad",(x,1122,z-279),240,185,146,2,54,24,X,up)
    pad("Head insert",(x,1120,z-229),222,173,66,17,47,18,X,up)
    belt=[(x+s*169,y,z+d) for y,d in [(385,-87),(550,-40),(663,-43),(750,-61),(819,-82),(951,-131),
                                            (1000,-174),(1037,-236),(1034,-286),(910,-319),(485,-321)]]
    grid("Woven shoulder web",T,3,[[(a-23,y,d),(a+23,y,d)] for a,y,d in belt])
    pad("Belt adjuster",(x+s*169,761,z-63),62,24,14,7,5,2,X,up)
    pad("Belt lock",(x-s*224,490,z-119),37,99,48,4,7,3)
    pad("Latch",(x-s*224,541,z-119),28,8,35,11,3,1)


def dashboard():
    # The lower cowl meets the screen seal. A floating, three-zone instrument bridge
    # sits above it, keeping the passenger screen clear of the steering column.
    pad("Cowl",(0,804,521),1477,282,455,1,73,28)
    pad("Instrument bridge",(0,992,399),1434,178,226,2,38,19)
    pad("Lower crash pad",(0,817,411),1430,149,271,2,44,22)
    pad("Brushed crossbeam",(0,914,305),1427,68,85,7,21,11)
    pad("Stone trim",(0,898,281),1411,47,51,10,14,7)
    for y,z in ((901,253),(1051,285)):
        pipe("Horizon",T,12,[(-712,y,z+22),(-682,y,z),(682,y,z),(712,y,z+22)],2.8,8)
    pad("Glove box",(-427,785,280),462,120,43,1,16,6)
    pad("Release",(-427,812,256),98,12,10,4,4,2)
    for x,w,h in [(348,308,122),(-43,313,129),(-435,288,129)]:
        pad("Glass deck",(x,1023,284),w+19,h+17,35,4,14,5)
        ring("Anodised rim",T,10,(x,1023,267),w+11,h+11,10,7,4,X,-Y,5)
        pad("Black mask",(x,1023,267),w+3,h+2,6,19,5,1)
    for s in SIDES:
        x=644*s
        pad("Duct recess",(x,1017,289),102,69,34,19,9,3)
        ring("Duct",(T),7,(x,1017,270),100,65,8,7,4,X,-Y,4)
        for i in [-1,0,1]:
            pad("Vent louvre",(x,1017+i*14,264),88,5,17,10,2,1)
        pad("Thumb tab",(x,1017,254),41,5,9,8,2,1)
        thread("Cowl seam",T,18,[(s*218,1081,365),(s*642,1081,365)],.74,7)
        for k in range(13):
            pad("Defroster",(s*(540+k*9),1038-k,499),5,90,6,4,1,1,X,Z)
    # Three rotary settings on a lower ledge with backlit push keys at the edges.
    pad("Control inset",(0,838,274),426,71,55,4,20,7)
    for i,name in enumerate(("fan","temperature","distribution")):
        p=V((71*(1-i),839,246))
        rod("Dial mount",T,4,p,p+Z*11,30,30,3)
        lathe("Halo",T,12,p,-Z,[(0,27),(2,29),(4,29),(5,26)],32,True)
        g=name+"_spindle"
        AXES[g]=tuple(p)
        lathe("Encoder",g,7,p,-Z,[(1,24),(4,26),(13,26),(16,24),(17,21)],32)
        rod("Dial face",g,4,p-Z*16,p-Z*19,22,32)
        pad("Index",p+Y*23-Z*18,3,6,2,20,1,.4,X,Y,g)
    for i,name in enumerate(("lights","wipers","hazard","dim","lamp")):
        p=V(([175,130,0,-130,-175][i],945 if i==2 else 839,245))
        g=name+"_lever"
        AXES[g]=tuple(p)
        pad("Soft key",p,39,35,16,5,7,3,X,Y,g)
        if i==2:
            pipe("Warning",g,11,[p+V((x,y,-9)) for x,y in [(-8,-6),(0,8),(8,-6)]],1.6,6,True)
        else:
            pad("Key light",p-Z*9,13,2,2,20,.75,.3,X,Y,g)


def controls():
    g="Rim"
    p=V(AXES[g])
    u=Y*cos(.29)+Z*sin(.29)
    n=X.cross(u)
    pad("Column jacket",(348,817,276),141,112,164,1,29,9)
    rod("Spline",T,4,p+n*32,p+n*206,39,20)
    for s in SIDES:
        a=X*s
        pad("Alloy thumb wing",p+a*104,116,57,28,7,13,5,X,u,g)
        pad("Thumb pad",p+a*101-n*14,64,35,12,4,9,3,X,u,g)
        pad("Grip",p+a*157,39,62,35,1,15,7,X,u,g)
        rod("Column stalk",T,10,p+a*61+n*98,p+a*169+n*99,9,12)
        rod("Tip",T,4,p+a*132+n*99,p+a*183+n*99,14,16,4)
    plate("Lower spoke",g,7,p,[(-38,-40),(-29,-150),(29,-150),(38,-40)],18,X,u,3)
    pad("Steering hub",p,142,129,84,1,46,16,X,u,g)
    pad("Horn",p-n*39,130,118,20,2,41,9,X,u,g)
    ring("Horn piping",g,10,p-n*47,119,107,39,4,2,X,u,6)
    flash(g,p-n*51,-X,u,32,8)
    def contour(t):
        return p+X*159*sin(t)+u*max(-146,159*cos(t))
    path=[contour(i*tau/108) for i in range(108)]
    pipe("Leather",g,2,path,17.5,15,True)
    thread("Rim stitching",g,10,[p+(contour(i*tau/100)-p)*.915-n*11 for i in range(101)],.76,8)
    for key in ["brake","throttle"]:
        g = "pedal_" + key
        o = V(AXES[g])
        a = key == "throttle"
        q = o - Y * 132 - Z * 89
        pad("Pedal hanger", o + Y * 43 + Z * 11, 47, 146, 42, 10)
        rod("Pedal arm", g, 10, o, q + Z * 15, 9, 10)
        up = (Y + Z * 0.26).normalized()
        holes = [
            [(x + 6 * cos(i * tau / 9), y + 6 * sin(i * tau / 9)) for i in range(9)]
            for x in ([-10, 10] if a else [-38,-19,0,19,38])
            for y in ([-56, -35, -14, 7, 28, 49] if a else [-28, -6, 16, 38])
        ]
        plate("Pedal face", g, 8, q, arc(46 if a else 102, 156 if a else 106, 9, 3), 7, X, up, 1.3, holes)
        pad("Pedal rubber", q + Z * 8, 43 if a else 99, 154 if a else 104, 12, 4, 8, 2, X, up, g)
    pad("Centre island",(0,443,-42),234,375,983,1,42,15)
    pad("Bridge",(0,612,46),244,102,594,7,41,16)
    pad("Touch surface",(0,654,38),212,519,22,2,24,7,X,Z)
    pad("Armrest",(0,667,-368),246,129,441,2,43,20)
    for s in SIDES:
        thread("Elbow stitch",T,10,[(s*90,731,-524),(s*90,731,-198)],.91,7)
    p=V(AXES["shifter"])
    g="shifter"
    lathe("Isolator",T,19,p,Y,[(-8,52),(0,57),(5,56),(7,51)],48)
    lathe("Light ring",T,12,p,Y,[(7,48),(9,51),(13,51),(14,48)],48,True)
    lathe("Rotary selector",g,10,p,Y,[(11,46),(14,49),(37,49),(42,45)],48)
    lathe("Polished rim",g,8,p,Y,[(36,48),(38,49),(42,46),(44,43),(42,39)],48,True)
    for i in range(64):
        v=X*cos(tau*i/64)+Z*sin(tau*i/64)
        rod("Knurl",g,4,p+v*49+Y*15,p+v*49+Y*35,1,5)
    rod("Selector glass",g,5,p+Y*40,p+Y*44,43,48)
    flash(g,p+Y*45,X,Z,15,8)
    for i in range(-2,3):
        q=p+Y*45+Z*31*cos(i*.28)+X*31*sin(i*.28)
        pad("Detent",q,6,2,1,12,1,.3,X*cos(i*.28)-Z*sin(i*.28),X*sin(i*.28)+Z*cos(i*.28),g)


def interior():
    cell()
    dashboard()
    controls()
