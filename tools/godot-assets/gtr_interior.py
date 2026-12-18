"""10/B. A row of shift lights, paddle wheel and two-pedal footwell."""
from math import sin, cos, pi, tau
from veloce_form import V, X, Y, Z, SIDES, grid, pipe, lathe, rod, rounded, plate, arc, ring, screw, tuples
from pinnacle_surface import fair, through
from pinnacle_interior import box, seats

T = "Tub"


def axes():
    return {
        "Rim":(308,718,110), "handbrake":(0,406,117),
        "paddle_up":(201,746,155), "paddle_down":(415,746,155),
        "pedal_brake":(374,433,631), "pedal_throttle":(216,433,631),
        "fan_spindle":(-14,627,309), "temperature_spindle":(-84,627,309),
        "distribution_spindle":(-154,627,309),
        "lights_lever":(-15,547,267), "wipers_lever":(-84,547,267), "dim_lever":(-153,547,267),
        "hazard_lever":(-49,471,231), "lamp_lever":(-119,471,231)
    }


def cell():
    # Use the same homologated seat shell but the prototype's lower runners.
    seats()
    for part in tuples(T):
        dx = .026 if part.data.vertices[0].co.x>0 else -.026
        for vertex in part.data.vertices:
            vertex.co += V((dx,.02,.039))
        part.data.update()
    box("Continuous cabin floor",(0,153,-6),1328,48,1698,5,14,6)
    box("Rear compartment",(0,478,-793),1284,626,59,5,26,6)
    box("Front footwell seal",(0,401,698),1268,456,78,5,41,12)
    box("Roof headliner",(0,1120,-223),924,26,725,15,12,5)
    rod("Roll hoop",T,10,(-466,1093,-603),(466,1093,-603),25,20)
    rod("Header tube",T,10,(-458,1102,136),(458,1102,136),21,18)
    for s in SIDES:
        # Recessed door pulls and bonded sill cap.
        box("Door pull inset",(s*619,531,-273),13,58,136,4,6,3)
        ring("Door pull surround",T,10,(s*610,531,-273),139,60,13,12,6,Z,Y,N=3)
        rod("Door release",T,7,(s*599,531,-318),(s*602,535,-237),7,14)
        box("Floor mat",(s*344,180,323),472,9,621,2,4,2)
        box("Rear bulkhead seal",(s*321,435,671),603,491,18,14,22,6)
        for h in (211,621):
            box("Footwell flange",(s*337,h,653),511,12,9,10,3)
            for x in range(110,571,91):screw(V((s*x,h,648)),-Z,T,3.8)
        box("Seat riser",(s*308,217,-342),325,94,508,5,12,4)
        box("Door inner panel",(s*649,410,-39),70,503,1524,5,24,8)
        box("Door top rail",(s*635,644,-34),84,57,1488,15,18,7)
        box("Door lower return",(s*598,211,-20),91,86,1388,5,18,6)
        pipe("Roll cage",T,10,through([(s*523,184,534),(s*534,623,534),(s*513,806,470),
            (s*455,1078,151),(s*435,1102,84),(s*435,1102,-571),(s*449,1091,-646),
            (s*526,967,-685),(s*545,183,-682)],3),23,18)
        rod("Intrusion beam",T,10,(s*552,210,-621),(s*555,566,489),24,18)
        rod("Side rail",T,10,(s*576,213,-617),(s*578,213,619),22,18)
        rod("Rear cross",T,10,(s*481,1018,-736),(-s*490,565,-736),19,14)
        grid("Door belt",T,3,[[(s*612,y+z*.015,z) for y in (515,542)] for z in range(-189,636,36)])
        pipe("Sill strip",T,18,[(s*592,643,z) for z in (-624,0,625)],2.3,9)
        box("Window base",(s*581,465,-95),86,35,142,5,11,5)
        for y in [202,566,747]:
            box("Inner reinforcement",(s*546,y,-752),101,27,64,5,5)
        for z in (-460,-36,256,532):
            screw(V((s*612,432,z)),-X*s,T,5.1)
        for z,y in ((481,654),(-491,648)):
            box("Sill gusset",(s*584,y-62,z),47,96,98,10,10,4)
            for offset in (-33,33):
                screw(V((s*559,y-61,z+offset)),X*-s,T,5.1)
    # Centre mirror support meets the header tube.
    rod("Mirror stay",T,10,(0,1122,155),(0,1069,153),8,12)
    box("Rearview housing",(0,1044,148),222,68,33,4,17,7,n=5)
    ring("Rearview gasket",T,4,(0,1044,130),222,68,14,9,6,N=6)


def fascia():
    box("Carbon instrument beam",(0,711,445),1178,129,161,5,22,9,n=5)
    grid("Leather crash pad",T,15,[[(s*x,y,z) for y,z in
         [(610,683),(706,560),(776,461),(780,399),(774,376),(767,361),(755,359)]]
         for s,x in [(-1,591),(-1,314),(1,0),(1,314),(1,591)]])
    box("Instrument recess",(308,792,269),226,126,104,4,21,9,n=6)
    box("Instrument ink",(308,799,224),214,111,12,19,12,3,n=4)
    ring("Instrument bezel",T,5,(308,799,220),213,113,11,9,10,N=5)
    for s in SIDES:
        for i in SIDES:screw(V((308+s*101,799+i*47,213)),-Z,T,3.8)
    box("Dash cradle",(308,759,344),172,52,124,5,8,2)
    rod("Steering column",T,10,(308,651,373),(308,718,122),19,32)
    lathe("Quick release",T,7,(308,718,110),Z,[(11,33),(19,35),(24,38),(33,38),(38,31)],32)
    ring("Temperature display seal",T,4,(-286,702,360),215,76,6,6,5,N=4)
    for x,w in [(-504,151),(522,123),(-76,168)]:
        center=V((x,709,360 if x==-76 else 348))
        box("Louvre pocket",center,w+6,91,36,19,14,4)
        ring("Aluminium vent",T,7,center-Z*19,w,84,12,9,4,N=4)
        ring("Outlet lip",T,5,center-Z*23,w-8,78,10,7,5,N=4)
        for y in (-18,0,18):
            box("Fixed vane",center+Y*y-Z*21,w-19,4,13,10,1,1)
        box("Vent adjuster",center-Z*29,37,6,7,7,2,1)
    for s in SIDES:
        for x in (183,394):
            screw(V((s*x,668,364)),-Z,T,3.3)


def controls():
    # Forward part of the tunnel slopes back, leaving both footwells clear.
    grid("Carbon console bridge",T,5,[[(x-84,y,z) for x,z in
        [(-111,d+10),(-101,d),(101,d),(111,d+10),(102,492),(-102,492)]]
        for y,d in [(348,201),(431,235),(553,294),(661,344)]],True,cap=True)
    for x in [21,-189]:
        pipe("Control trim",T,10,[(x,365,201),(x,477,254),(x,572,299),(x,663,342)],5,8)
        for y in (381,515,642):
            screw(V((x,y,199+.48*(y-365))),-Z,T,3.3)
    for i, key in enumerate(("fan","temperature","distribution")):
        g=key+"_spindle"
        p=V(axes()[g])
        lathe("Encoder seat",T,4,p,-Z,[(-60,25),(-34,29),(-25,29),(-20,25)],30)
        lathe("Encoder ring",g,7,p,-Z,[(-28,21),(-16,23),(-5,23),(1,20),(1,16),(-28,16)],32,True)
        lathe("Coloured ring",g,3 if i!=2 else 16,p,-Z,[(-5,23),(-1,23),(1,20),(1,16),(-2,16)],32,True)
        lathe("Inset",T,4,p,-Z,[(-24,15),(1,15)],32)
        for k in range(18):
            q=p+23.4*(X*cos(tau*k/18)+Y*sin(tau*k/18))
            rod("Knurl",g,10,q+Z*6,q+Z*16,1.05,5)
        rod("Dial index",g,20,p+Y*16-Z*1.6,p+Y*21-Z*1.6,1.52,7)
    for i,key in enumerate(["lights","wipers","dim","hazard","lamp"]):
        p=V(axes()[key+"_lever"])
        lathe("Switch base",T,10,p,-Z,[(-60,13),(-4,15),(1,15),(3,12)],20)
        lathe("Switch nut",T,7,p,-Z,[(2,11),(5,11),(6,9)],6)
        rod("Latch",key+"_lever",8,p,p-Z*16,4,12)
        lathe("Toggle",key+"_lever",11 if i==3 else 16 if i==2 else 3,p,-Z,
              [(11,6),(17,8),(21,8),(23,6)],16)
    for i,x in enumerate([-49,-119]):
        p=V((x,398,206))
        lathe("Module",T,10,p,-Z,[(-27,18),(-1,21),(2,19),(5,14)],24)
        rod("Fuse cover",T,4,p-Z*3,p-Z*6,14,16)
        rod("Lock",T,8,p-Z*7-X*6,p-Z*7+X*6,1.7,7)
    box("Tunnel",(0,269,-53),175,189,1290,5,14,6)
    box("Tunnel upper",(0,336,-201),151,78,755,15,13,6)
    for s in SIDES:
        rod("Edge welt",T,18,(s*70,369,-556),(s*70,369,168),1.3,6)
        for z in [-523,-256,113]:
            screw(V((s*61,375,z)),Y,T,3)
    box("Pad",(0,379,-398),138,63,330,2,29,8)
    box("Brake lever mount",(0,382,32),66,60,264,5,19,5)
    rod("Parking latch","handbrake",7,(0,406,117),(0,432,-111),14,18)
    rod("Lever sleeve","handbrake",2,(0,416,10),(0,432,-111),20,20,2)


def wheel():
    p=V(axes()["Rim"])
    # Continuous racetrack rim, D cuts at top and bottom, thicker palm swells.
    corners=[(0,168),(72,168),(121,155),(150,111),(161,47),
             (161,-37),(151,-91),(126,-114),(72,-117),(0,-117)]
    path=through(corners,6)
    points=path+[(-x,y) for x,y in reversed(path[1:-1])]
    rows=[]
    for i,(x,y) in enumerate(points):
        tangent=V((*points[(i+1)%len(points)],0))-V((*points[i-1],0))
        n=Z.cross(tangent.normalized())
        r=17+4.4*max(0,(abs(x)-132)/32)
        q=p+X*x+Y*y-Z*max(y,0)*.042
        rows.append([q+r*n*cos(k*tau/16)+Z*(r+2)*sin(k*tau/16) for k in range(16)])
    grid("Anatomical suede grip","Rim",2,rows,True,True)
    for i,r in enumerate(rows):
        if i%2==0:rod("Grip stitch","Rim",12,r[9],rows[i+1][9],.77,5)
    plate("Steering bridge","Rim",5,p,[(-152,-12),(-118,-29),(-57,-35),(-42,-53),
          (42,-53),(57,-35),(118,-29),(152,-12),(151,20),(70,31),(-70,31),(-151,20)],26,X,Y,3)
    plate("Hub","Rim",4,p-Z*17,[(-60,16),(-47,39),(47,39),(60,16),(50,-42),(30,-54),(-30,-54),(-50,-42)],23,X,Y,5)
    plate("Horn pad","Rim",5,p-Z*31,[(-50,16),(-38,32),(38,32),(50,16),(41,-34),(21,-46),(-21,-46),(-41,-34)],4,X,Y,2)
    plate("Spoke","Rim",7,p-Y*73,[(-25,-39),(25,-39),(35,38),(-35,38)],18,X,Y,2,
          [[(x,y) for x,y in arc(34,39,6,3)]])
    for s in SIDES:
        for x,y in [(38,22),(43,-9),(23,-36)]:
            screw(p+X*s*x+Y*y-Z*34,-Z,"Rim",3.9)
        for k,y in enumerate([8,-27]):
            q=p+X*s*85+Y*y
            lathe("Rotary mount","Rim",4,q,-Z,[(-3,19),(15,19),(19,16)],24)
            lathe("Switch trim","Rim",11 if not k else (3 if s>0 else 16),q,-Z,
                  [(18,17),(25,17),(28,15),(28,12),(21,12)],28,True)
            rod("Switch centre","Rim",10,q-Z*20,q-Z*27,12,16)
        # Aluminium paddle with a bright edge and a separate lever pivot.
        key="paddle_up" if s<0 else "paddle_down"
        b=V(axes()[key])
        rod("Paddle axle","Rim",7,b-X*12,b+X*12,7,10)
        rod("Paddle bracket","Rim",10,p+X*s*78,p+X*s*107+Z*45+Y*28,8,12)
        plate("Paddle",key,7,b,[(s*x,y) for x,y in [(-14,-91),(10,-82),(22,18),(14,64),(-8,72),(-17,58)]],8,X,Y,2)
        plate("Paddle grip",key,3,b-Z*4,[(s*x,y) for x,y in [(-9,6),(15,12),(11,58),(-5,65),(-12,54)]],4,X,Y,1.5)
        rod("Direction",key,4,b-Z*7+Y*43-X*7,b-Z*7+Y*43+X*7,1.4,6)
        if s<0:rod("Positive",key,4,b-Z*7+Y*36,b-Z*7+Y*50,1.4,6)


def footwell():
    for x in (136,503):
        box("Pedal bracket",(x,461,648),31,102,65,10,8,3)
        screw(V((x,479,615)),-Z,T,5)
    rod("Pedal hanger",T,10,(125,433,631),(517,433,631),15,16)
    for key,width,n in [("pedal_brake",91,4),("pedal_throttle",60,2)]:
        a=V(axes()[key])
        up=(Y+Z*.31).normalized()
        c=V((a.x,308,541))
        rod("Pedal arm",key,10,a,c+Z*12,11,12)
        rounded("Perforated footplate",key,7,c,width,145,15,10,2,X,up,4)
        for row in range(6):
            for col in range(n):
                q=c+up*(row-2.5)*21+X*(col-(n-1)/2)*19
                rod("Pedal insert",key,19,q-Z*7,q-Z*9,6.4,10)


def interior():
    cell()
    fascia()
    controls()
    wheel()
    footwell()
