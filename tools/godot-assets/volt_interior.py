"""08/B. Dual-row Volt cabin. Static finishes and animated controls in car space."""
from math import cos, sin, tau, pi
from veloce_form import COLORS, V, X, Y, Z, SIDES, grid, arc, rounded, rod, pipe, ring, plate, lathe, screw, thread
from kerbside_interior import T, pad
from volt_coachwork import flash, loft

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
        # Wrap the inboard edge of the painted sill. Follow the actual 08/A stations
        # through both doors so neither the belt line nor the welt floats above it.
        ledge=[]
        for z in range(-1800,681,40):
            h=loft(z)[1]
            ledge.append([(s*x,h+y,z) for x,y in
                          [(692,-17),(638,-17),(623,-8),(621,23),(626,34),(646,39),
                           (738,56),(772,56),(775,-17)]])
        grid("Window rail",T,1,ledge,True,cap=True,flip=s>0)
        pipe("Rail welt",T,18,[(s*620,loft(z)[1]+16,z) for z in range(-1790,660,45)],1.2,6)
        for z,shift in [(168,0),(-702,-910)]:
            door(s,z,shift!=0)
        pad("Velour mat",(s*363,253,340),464,654,10,2,35,3,X,Z)
        ring("Edge piping",T,3,(s*363,256,340),461,647,32,5,4,X,-Z,4)
        pad("Sill kick plate",(s*636,286,-83),75,982,12,7,6,2,X,Z)
        for z in (-415,-206,9,204,348):
            screw((s*636,294,z),Y,r=2.8)
        seat(s,False)
        seat(s,True)
    for s in SIDES:
        pad("Rear floor",(s*350,249,-679),491,548,11,2,24,3,X,Z)
        ring("Rear carpet edge",T,10,(s*350,253,-679),488,539,22,3,4,X,-Z,2)
    pad("Rear armrest",(0,737,-1367),284,486,131,2,29,11)
    pad("Centre headrest",(0,1078,-1417),226,151,108,2,40,17)
    pad("Centre seat",(0,440,-1191),331,157,476,2,38,12)


def door(s,z,rear):
    inside=-X*s
    axis=Z*s
    pad("Door bolster",(s*695,901,z),816,81,138,1,22,10,Z,Y)
    pad("Door fabric",(s*690,766,z),785,237,42,15,34,11,Z,Y)
    # A recessed latch, two returns and a bright lever with a finger space.
    p=V((s*666,764,z+76))
    pad("Latch well",p,198,68,16,19,17,5,Z,Y)
    ring("Latch reveal",T,10,p+inside*6,198,68,17,7,5,axis,Y,2)
    pipe("Return lever",T,7,[p+inside*d+Z*t+Y*h for t,h,d in
                            [(-74,-9,10),(-61,4,36),(-48,10,39),(72,10,37)]],7,10)
    pad("Latch hinge",p-Z*72+inside*12,18,42,16,4,6,2,Z,Y)
    path=[(s*665,833,z-352),(s*665,837,z+238),(s*665,845,z+299),(s*679,858,z+366)]
    pipe("Shadow reveal",T,10,[(a+s*3,b,c) for a,b,c in path],6,7)
    pipe("Light guide",T,12,path,1.9,7)
    # Inclined leather pull ties the armrest to the inner panel.
    rail=[(s*x,y,z+j) for x,y,j in [(612,607,34),(605,626,27),(611,648,14),
                                     (632,719,-37),(655,773,-47),(670,794,-44)]]
    pipe("Armrest pull",T,1,rail,17,14)
    pipe("Pull welt",T,18,[(x-s*14,y+8,j) for x,y,j in rail],1.2,6)
    pad("Elbow support",(s*634,585,z-25),546,79,142,1,32,14,Z,Y)
    thread("Seam",T,18,[(s*563,603,z-246),(s*563,603,z+185)],.85,9)
    pad("Speaker",(s*690,445,z+202),211,180,28,10,43,6,Z,Y)
    rounded("Laser grille",T,13,(s*674,445,z+202),202,171,7,39,0,Z,Y,4)
    if rear or s<0:
        rounded("Door key",T,4,(s*636,628,z+24),63,38,10,6,2,Z,X,1)
        rounded("Key mark",T,20,(s*636,634,z+36),5,17,1,1,0,Z,X,1)
    else:
        pad("Window switch recess",(619,625,84),96,78,9,19,13,4,X,Z)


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
        pipe("Cushion seam",T,10,path,.85,5)
        pad("Seat wing",(x+i*180,477,z+25),93,164,481,2,42,26)
        pipe("Cushion welt",T,18,[(x+i*162,557,z-194),(x+i*162,557,z+222),(x+i*162,537,z+255)],2,7)
    pad("Seat stripe",(x+s*67,525,z+28),33,422,4,3,2,1,X,Z)
    up=V((0,.982,-.189))
    outward=X.cross(up)
    mid=V((x,763,z-210))
    pad("Backrest",mid,405,564,124,2,59,22,X,up)
    # The bolster and the insert share a continuous welt. Roll the lumbar
    # pads into the seams and cut the stripe from the same surface.
    ribs=[(-255,71),(-244,84),(-181,97),(-125,94),(-107,88),(-102,84),(-97,88),
          (-76,92),(18,94),(87,91),(111,86),(120,83),(126,87),(157,90),
          (212,87),(243,83),(252,79),(259,69)]
    for left,right,finish in [(-147,50,17),(50,84,3),(84,147,17)]:
        rows=[]
        for h,d in ribs:
            cols=[left]+[a for a in [-141,-124,-96,-50,0,96,124,141] if left<a<right]+[right]
            rows.append([mid+X*(s*a)+up*h+outward*(d+8*(a/126)**2-max(0,abs(a)-130)*.76)
                         for a in cols])
        grid("Back insert",T,finish,rows,flip=s<0)
    for edge in (50,84):
        pipe("Inset binding",T,1,[mid+X*(s*edge)+up*h+outward*(d+8*(edge/126)**2)
                                  for h,d in ribs],1.05,6)
    for i in SIDES:
        row=[]
        seam=[]
        for h,w,d in [(-279,35,58),(-244,53,74),(-131,60,98),(25,55,92),(132,56,79),(225,42,60),(264,32,48),(272,25,42)]:
            p=mid+i*X*167+up*h+outward*41
            row.append([p+X*(w*cos(j*tau/16))+outward*(d*sin(j*tau/16)) for j in range(16)])
            seam.append(p+outward*d+X*3)
        grid("Seat bolster",T,1,row,True,cap=True,flip=True)
        pipe("Bolster piping",T,10,seam,1.7,7)
        if not rear:
            thread("Bolster stitching",T,18,[p-X*4 for p in seam],.78,8)
        rod("Headrest post",T,7,(x+i*59,983,z-254),(x+i*59,1100,z-276),7,12)
    for i in SIDES:
        pipe("Seat gusset",T,1,[mid+X*(i*133)+up*h+outward*(d+3) for h,d in ribs],5,7)
    pad("Head pad",(x,1122,z-279),240,185,146,1,54,24,X,up)
    head=V((x,1120,z-229))
    rounded("Head insert",T,2,head,222,173,66,47,18,X,up,4)
    ring("Headrest piping",T,18,head+outward*27,211,162,43,2,2,X,up,4)
    flash(T,head+outward*33,X,up,30,18)
    # Follow the outer bolster, with the belt riding above the curved shoulder.
    belt=[(x+s*169,y,z+d) for y,d in [(385,-87),(550,-40),(663,-43),(750,-56),(819,-71),(951,-120),
                                            (1000,-165),(1037,-236),(1034,-286),(910,-319),(485,-321)]]
    grid("Woven shoulder web",T,9,[[(a-23,y,d),(a+23,y,d)] for a,y,d in belt])
    buckle=V((x+s*169,761,z-54))
    ring("Belt adjuster",T,7,buckle,59,39,7,6,5,X,up,3)
    pad("Cam bar",buckle+outward*4,51,9,7,10,3,1,X,up)
    pad("Web liner",buckle-outward*2,44,31,9,9,4,0,X,up)
    pad("Belt lock",(x-s*224,490,z-119),37,99,48,4,7,3)
    pad("Latch",(x-s*224,541,z-119),28,8,35,11,3,1)


def dashboard():
    # The lower cowl meets the screen seal. A floating, three-zone instrument bridge
    # sits above it, keeping the passenger screen clear of the steering column.
    pad("Cowl",(0,804,521),1477,282,455,1,73,28)
    pad("Instrument bridge",(0,992,399),1434,178,226,2,38,19)
    pad("Lower crash pad",(0,817,411),1430,149,271,2,44,22)
    pad("Bridge waist",(0,917,305),1427,78,85,1,23,11)
    pad("Floating blade",(0,907,281),1411,45,51,5,14,7)
    pad("Satin reveal",(0,891,256),1392,6,8,7,2,1)
    pipe("Horizon",T,12,[(-706,896,275),(-682,896,253),(682,896,253),(706,896,275)],2.0,8)
    pad("Piano black instrument surround",(-34,1023,282),1138,150,26,19,24,9)
    for h in (950,1097):
        pipe("Glass lip",T,10,[(-576,h,270),(501,h,270)],1.9,8)
    for s in SIDES:
        # The reveal below the displays returns at each end of the dashboard.
        thread("Dash stitch",T,18,[(s*82,930,262),(s*614,930,262)],.74,7)
    pad("Glove box",(-485,785,280),360,120,43,1,16,6)
    pad("Release",(-485,812,256),114,23,10,19,8,2)
    pad("Lift lip",(-485,817,250),97,7,6,10,3,1)
    pad("Column apron",(348,786,291),361,110,52,1,21,6)
    for x,w,h in [(348,308,122),(-43,313,129),(-435,288,129)]:
        pad("Glass deck",(x,1023,284),w+19,h+17,35,19,14,5)
        ring("Anodised rim",T,10,(x,1023,267),w+11,h+11,10,5,2.2,X,-Y,5)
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
            rounded("Defroster",T,4,(s*(540+k*9),1081,487),5,65,5,2,0,X,Z,1)
    # Three rotary settings on a lower ledge with backlit push keys at the edges.
    # Offset the bank towards the passenger so the rim cannot mask the
    # headlamp key. The matching pivot datum lives in volt_trim.gd.
    bank=-68
    pad("Control inset",(bank,838,274),426,83,56,4,25,9)
    ring("Console bevel",T,10,(bank,838,252),418,76,21,7,3,X,-Y,3)
    for i,name in enumerate(("fan","temperature","distribution")):
        p=V((bank+71*(1-i),839,246))
        rod("Dial mount",T,19,p-Z*4,p+Z*11,31,32)
        lathe("Halo",T,12,p,-Z,[(3,27),(4,29),(5,29),(5,27)],36,True)
        g=name+"_spindle"
        AXES[g]=tuple(p)
        lathe("Encoder",g,7,p,-Z,[(2,24),(5,26),(14,26),(16,24),(17,21)],36)
        for k in range(32):
            a=tau*k/32
            v=Y*cos(a)+X*sin(a)
            rod("Knurl",g,10,p+v*26-Z*6,p+v*26-Z*14,.91,4)
        lathe("Glass centre",T,19,p,-Z,[(16,22),(18,22),(19,20)],36)
        rounded("Index",g,20,p+Y*24-Z*17,2.6,6,2,1,0,X,Y,1)
    for i,name in enumerate(("lights","wipers","hazard","dim","lamp")):
        p=V((bank+[175,130,0,-130,-175][i],935 if i==2 else 839,245))
        g=name+"_lever"
        AXES[g]=tuple(p)
        pad("Key recess",p+Z*7,44,41,21,19,10,3)
        ring("Key bezel",T,10,p-Z*2,43,40,9,3,2,X,-Y,2)
        rounded("Soft key",g,4,p,37,34,18,7,3,X,Y,5)
        if i==2:
            pipe("Warning",g,11,[p+V((x,y,-10)) for x,y in [(-9,-7),(0,8),(9,-7)]],1.6,7,True)


def controls():
    g="Rim"
    p=V(AXES[g])
    u=Y*cos(.29)+Z*sin(.29)
    n=X.cross(u)
    pad("Column jacket",(348,817,276),141,112,164,1,29,9)
    rod("Spline",T,4,p+n*32,p+n*206,39,20)
    for s in SIDES:
        a=X*s
        plate("Alloy thumb wing",g,7,p,[(s*x,y) for x,y in
              [(46,32),(118,25),(151,16),(151,-25),(49,-33)]],29,X,u,3)
        pad("Thumb pad",p+a*101-n*15,66,40,13,19,10,3,X,u,g)
        ring("Key edging",g,10,p+a*101-n*20,64,37,8,2,2,X,-u,2)
        rod("Column stalk",T,10,p+a*61+n*98,p+a*169+n*99,9,12)
        rod("Tip",T,4,p+a*132+n*99,p+a*183+n*99,14,16,4)
        for t in (153,156,159,162,165):
            rod("Stalk grip",T,10,p+a*t+n*99,p+a*(t+1)+n*99,14.4,14)
        rod("Stalk band",T,7,p+a*171+n*99,p+a*173+n*99,14.1,14)
    plate("Lower spoke",g,7,p,[(-49,-39),(-31,-150),(31,-150),(49,-39)],22,X,u,3,
          [[(-30,-57),(-19,-127),(19,-127),(30,-57)]])
    rounded("Steering hub",g,1,p,150,129,84,48,19,X,u,5)
    rounded("Horn",g,1,p-n*39,137,118,22,44,10,X,u,5)
    ring("Horn piping",g,7,p-n*47,124,105,38,4,2.4,X,-u,6)
    flash(g,p-n*50.5,-X,u,33,8)
    for s in SIDES:
        rod("Horn locator",g,10,p+X*(s*46)-n*50,p+X*(s*46)-n*51,1.3,8)
    # Continuous hand-shaped cross sections, widened at 9 and 3. Lay the
    # centre mark across the full grip profile instead of a floating decal.
    def contour(t):
        y=159*cos(t)
        return p+X*159*sin(t)+u*(max(-147,y) if y>-137 else -147+max(0,y+157)**2/40)
    def section_at(t,extra=0):
        c=contour(t)
        radial=(contour(t+.002)-contour(t-.002)).cross(-n).normalized()
        thumb=max(0,1-((cos(t)-.17)/.29)**2)**2
        return [c+radial*((18+extra+3*thumb)*cos(a*tau/16)-3*thumb)
                +n*(19+extra+4*thumb)*sin(a*tau/16) for a in range(16)]
    for start,end,f in [(0,18,1),(18,42,16),(42,70,1),(70,94,16),(94,112,1)]:
        grid("Leather",g,f,[section_at(i*tau/112) for i in range(start,end+1)],True)
    grid("Datum",g,12,[section_at(i*.02,.5) for i in range(-2,3)],True)
    thread("Rim stitching",g,18,[section_at(i*tau/100,.18)[10] for i in range(101)],.79,7)
    for i in [1,-1]:
        for t in (18*tau/112,42*tau/112):
            row=section_at(i*t,.15)
            pipe("Panel seam",g,4,row,.85,5,True)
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
        plate("Pedal face", g, 7, q, arc(46 if a else 102, 156 if a else 106, 9, 3), 7, X, up, 0, holes)
        pad("Pedal rubber", q + Z * 8, 43 if a else 99, 154 if a else 104, 12, 4, 8, 2, X, up, g)
    pad("Footrest plinth",(529,348,585),79,209,86,4,18,6,X,up)
    pad("Heel pad",(363,260,395),391,193,10,9,17,3,X,Z)
    for j in range(9):
        rounded("Heel rib",T,4,(363,265,321+j*18),360,7,3,3,0,X,Z,1)
    pad("Dead pedal",(529,361,544),69,182,7,7,11,2,X,up)
    for i in range(-4,5):
        rounded("Footrest rubber",T,4,V((529,362,539))+up*17*i,46,8,5,3,0,X,up,1)
    pad("Centre island",(0,443,-42),234,375,983,1,42,15)
    pad("Bridge",(0,612,46),244,102,594,1,41,16)
    pad("Touch surface",(0,654,38),212,519,22,5,24,7,X,Z)
    ring("Raised bridge rim",T,10,(0,660,38),219,526,28,5,3,X,-Z,4)
    rounded("Armrest",T,1,(0,667,-368),246,129,441,43,20,X,Y,5)
    for s in SIDES:
        thread("Elbow stitch",T,18,[(s*90,731,-524),(s*90,731,-198)],.91,7)
        pipe("Side reveal",T,7,[(s*113,645,-180),(s*113,654,-147),(s*113,654,242),
                                (s*106,645,279)],3.3,7)
    pad("Charging tray",(0,666,184),165,163,6,9,16,2,X,Z)
    ring("Tray lip",T,4,(0,666,184),171,170,17,5,5,X,-Z,3)
    for i in range(-5,6):
        rounded("Anti slip",T,4,(i*12,669,184),3,131,2,1,0,X,Z,1)
    p=V(AXES["shifter"])
    g="shifter"
    lathe("Isolator",T,19,p,Y,[(-8,52),(0,57),(5,56),(7,51)],48)
    lathe("Light ring",T,12,p,Y,[(7,48),(9,51),(13,51),(14,48)],48,True)
    lathe("Rotary selector",g,10,p,Y,[(11,46),(14,49),(37,49),(42,45)],48)
    lathe("Polished rim",g,8,p,Y,[(36,48),(38,49),(42,46),(44,43),(42,39)],48,True)
    for i in range(64):
        v=X*cos(tau*i/64)+Z*sin(tau*i/64)
        rod("Knurl",g,4,p+v*49+Y*15,p+v*49+Y*35,1,5)
    rod("Selector glass",g,19,p+Y*40,p+Y*44,43,48)
    lathe("Selector reveal",g,10,p,Y,[(43,41),(44.5,41),(44.5,40),(43,40)],48,True)
    flash(g,p+Y*45,-X,Z,18,8)
    for i in range(-2,3):
        q=p+Y*45+Z*31*cos(i*.28)+X*31*sin(i*.28)
        rounded("Detent",g,12,q,6,2,1,1,0,X*cos(i*.28)-Z*sin(i*.28),X*sin(i*.28)+Z*cos(i*.28),1)


def interior():
    COLORS.update({1:"1d2025", 2:"24272d", 3:"078884", 9:"14151b", 13:"272b30",
                   15:"27292e", 16:"18191d", 17:"36393e", 18:"098783"})
    cell()
    dashboard()
    controls()
