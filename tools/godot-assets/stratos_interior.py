"""09/B. Single binnacle, three detented knobs, competition cabin and dog-box lever."""
from math import sin, cos, pi, tau
from veloce_form import V, X, Y, Z, SIDES, grid, pipe, lathe, rod, rounded, plate, arc, ring, screw, tuples
from pinnacle_surface import fair, through
from pinnacle_interior import box, seats

T = "Tub"


def cell():
    # Mount the common FIA shells higher on the Stratos crossmembers.
    seats()
    for part in tuples(T):
        dx = .018 if part.data.vertices[0].co.x>0 else -.018
        for vertex in part.data.vertices:
            vertex.co += V((dx,.034,.084))
        part.data.update()
    box("Continuous cabin floor",(0,164,-6),1278,48,1628,5,14,6)
    box("Rear compartment",(0,431,-793),1250,520,59,5,26,6)
    box("Front footwell seal",(0,413,698),1224,472,78,5,41,12)
    box("Roof headliner",(0,1126,-240),885,24,771,15,12,5)
    rod("Roll hoop",T,10,(-458,1104,-667),(458,1104,-667),25,20)
    rod("Header tube",T,10,(-458,1104,136),(458,1104,136),21,18)
    for s in SIDES:
        # Recessed door pulls and bonded sill cap.
        box("Door pull inset",(s*600,531,-273),13,58,136,4,6,3)
        ring("Door pull surround",T,10,(s*592,531,-273),139,60,13,12,6,Z,Y,N=3)
        rod("Door release",T,7,(s*580,531,-318),(s*588,535,-237),7,14)
        box("Floor mat",(s*339,191,323),472,9,621,2,4,2)
        box("Rear bulkhead seal",(s*321,435,671),603,491,18,14,22,6)
        for h in (211,621):
            box("Footwell flange",(s*337,h,653),511,12,9,10,3)
            for x in range(110,571,91):screw(V((s*x,h,648)),-Z,T,3.8)
        box("Seat riser",(s*300,231,-342),325,94,508,5,12,4)
        box("Door inner panel",(s*636,416,-39),62,492,1511,5,24,8)
        box("Door top rail",(s*618,646,-34),66,72,1488,15,18,7)
        box("Door lower return",(s*598,211,-20),91,86,1388,5,18,6)
        pipe("Roll cage",T,10,through([(s*523,184,534),(s*534,623,534),(s*513,806,470),
            (s*455,1078,151),(s*435,1104,84),(s*435,1104,-571),(s*449,1091,-646),
            (s*526,967,-685),(s*545,183,-682)],3),23,18)
        rod("Intrusion beam",T,10,(s*552,210,-621),(s*550,602,458),24,18)
        rod("Side rail",T,10,(s*559,227,-617),(s*562,227,619),22,18)
        rod("Rear cross",T,10,(s*481,1018,-736),(-s*490,481,-736),19,14)
        rod("Sill strip",T,8,(s*593,653,-656),(s*593,635,523),7,12)
        for z,y in ((481,654),(-491,648)):
            box("Sill gusset",(s*584,y-62,z),47,96,98,10,10,4)
            for offset in (-33,33):
                screw(V((s*559,y-61,z+offset)),X*-s,T,5.1)
    # Centre mirror support meets the header tube.
    rod("Mirror stay",T,10,(0,1122,143),(0,1069,146),8,12)
    box("Rearview housing",(0,1044,148),222,68,33,4,17,7,n=5)
    ring("Rearview gasket",T,4,(0,1044,130),222,68,14,9,6,N=6)


def fascia():
    box("Carbon instrument beam",(0,716,436),1114,128,155,5,21,9,n=5)
    grid("Leather crash pad",T,15,[[(s*x,y,z) for y,z in
         [(651,660),(710,565),(785,470),(790,389),(786,366),(779,358),(766,355)]]
         for s,x in [(-1,551),(-1,320),(1,0),(1,320),(1,551)]])
    box("Instrument recess",(300,802,255),209,116,91,4,15,8,n=6)
    box("Instrument ink",(300,802,205),201,106,11,19,12,3,n=4)
    ring("Instrument bezel",T,10,(300,802,202),207,113,14,10,6,N=6)
    for s in SIDES:
        for i in SIDES:screw(V((300+s*97,802+i*47,197)),-Z,T,3.15)
    for i, key in enumerate(("fan","temperature","distribution")):
        p=V((62*(1-i),732,327))
        lathe("Encoder seat",T,4,p,-Z,[(-41,24),(-31,27),(-25,25),(-23,23)],32)
        g=key+"_spindle"
        lathe("Encoder ring",g,7,p,-Z,[(-27,18),(-23,21),(-5,21),(1,18),(1,14),(-25,14)],36,True)
        lathe("Inlay",T,10,p,-Z,[(-23,14),(.4,14)],32)
        for k in range(20):
            q=p+20.9*(X*cos(tau*k/20)+Y*sin(tau*k/20))
            rod("Knurl",g,8,q+Z*6,q+Z*21,.83,5)
        rod("Encoder mark",g,12,p+Y*15-Z*1.6,p+Y*19-Z*1.6,1.42,7)
    box("Recessed switches",(-156,618,417),222,68,62,4,10,6)
    for i, key in enumerate(["lights", "wipers", "hazard", "dim", "lamp"]):
        p = V((-78 - 39 * i, 619, 386))
        lathe("Switch base",T,10,p,-Z,[(-3,12),(1,12),(2,11),(3,9)],18)
        lathe("Switch nut",T,7,p,-Z,[(2,10),(5,10),(6,9)],6)
        lathe("Lever collar",T,4,p,-Z,[(4,7),(7,6),(9,4)],14)
        lathe("Toggle", key + "_lever", 8, p, -Z, [(3,4),(24,3),(29,5),(33,4)],14)
        for y in (-21, 21):
            rod("Toggle stop", T, 7, p + Y * y + Z * 6, p + Y * y - Z * 1, 3, 7)

    ring("Temperature display seal",T,4,(-268,717,358),206,70,6,6,4,N=4)
    # Dog-leg below the TFT so the column never crosses the display.
    box("Dash cradle",(300,764,325),165,42,99,10,8,2)
    for s in SIDES:
        rod("Cluster brace",T,10,(300+s*81,834,288),(300+s*81,746,366),7,12)
    rod("Steering column",T,4,(300,651,394),(300,733,124),20,32)
    lathe("Quick release",T,10,(300,733,115),Z,[(15,32),(25,33),(28,34),(34,34),(37,30)],30)


def wheel():
    p=V((300,733,115))
    # Circular rim, twelve-o'clock insert, three pierced alloy spokes.
    def band(start,end,n,radius,finish):
        rows=[]
        for j in range(n+1):
            t=start+(end-start)*j/n
            u=X*sin(t)+Y*cos(t)
            rows.append([p+u*(163+radius*cos(k*tau/16))+Z*(radius+2)*sin(k*tau/16) for k in range(16)])
        grid("Anatomical suede grip","Rim",finish,rows,True)
    band(.056,tau-.056,112,16,2)
    band(-.056,.056,6,16.5,3)
    for k in range(96):
        a,b=[tau*t/96 for t in (k,k+.68)]
        rod("Grip stitch","Rim",12,p+147*(X*sin(a)+Y*cos(a))-Z*4,
            p+147*(X*sin(b)+Y*cos(b))-Z*4,.74,5)
    for u in [(X+.102*Y).normalized(),(-X+.102*Y).normalized(),-Y]:
        v=Z.cross(u)
        plate("Spoke","Rim",7,p,[(24,-28),(74,-20),(156,-14),(156,14),(74,20),(24,28)],
              11,u,v,1.7,[[(92+x,y) for x,y in arc(74,13,6,4)]])
        rounded("Leather root","Rim",2,p+u*149,31,34,25,9,5,u,v)
    lathe("Horn surround","Rim",8,p,-Z,[(-17,42),(-9,55),(6,55),(10,51),(10,37)],64)
    lathe("Horn pad","Rim",14,p,-Z,[(6,37),(15,37),(19,34),(21,26),(22,18)],48)
    for i in range(6):
        q=p+X*(45*cos(i*tau/6))+Y*(45*sin(i*tau/6))-Z*10
        screw(q,-Z,"Rim",4.4)


def selector():
    box("Carbon console bridge",(0,270,-20),174,170,1340,5,22,8)
    box("Gate recess",(0,361,46),139,22,219,19,9,6)
    ring("Shifter guide",T,5,(0,397,46),163,255,15,85,22,X,Z,5)
    ring("Gate bezel",T,7,(0,442,46),152,249,15,9,17,X,Z,6)
    for s in SIDES:
        for z in (-61,153):screw(V((s*66,447,z)),Y,T,5)
        for z in (-6,96):
            box("Selector bearing",(s*41,393,z),18,46,24,10,6,2)
            rod("Return shaft",T,7,(-56,407,z),(56,407,z),8,14)
        plate("Shift rocker","shifter",7,(s*17,416,46),
              [(-14,4),(0,-31),(29,-22),(39,-4),(14,0),(6,24),(-10,22)],8,Z,Y,2)
        rod("Shoulder bolt","shifter",8,(s*22,416,46),(s*32,416,46),10,10)
        rod("Clevis",T,7,(s*23,388,74),(s*23,388,142),6,10)
    p=V((0,416,46))
    rod("Selector trunnion",T,10,p-X*65,p+X*65,11,24)
    lathe("Shifter shaft","shifter",7,p,Y,[(-8,12),(21,12),(27,9),(30,8),(152,8),(158,13),(165,13)],24)
    lathe("Adjustment nut","shifter",8,p,Y,[(49,10),(58,11),(60,9)],8)
    lathe("Polished alloy knob","shifter",8,p,Y,
          [(189+31*sin(i*pi/26),31*cos(i*pi/26)) for i in range(-12,13)],40)
    for s in SIDES:
        box("Console trim rail",(s*82,351,-253),6,9,306,10,3)
        pipe("Console piping",T,18,[(s*75,355,z) for z in range(-558,-106,40)],1.4,6)
    for x in (136,503):
        box("Pedal bracket",(x,461,648),31,102,65,10,8,3)
        screw(V((x,479,615)),-Z,T,5)
    rod("Pedal hanger",T,10,(125,433,631),(517,433,631),15,16)
    for x, w, h, key in [
        (441, 63, 117, "pedal_clutch"),
        (300, 75, 96, "pedal_brake"),
        (173, 50, 132, "pedal_throttle"),
    ]:
        up = (Y + Z * 0.30).normalized()
        c = V((x, 308, 548))
        rod("Pedal arm", key, 10, (x, 433, 631), c + Z * 11, 8, 9)
        rounded("Perforated footplate", key, 7, c, w, h, 13, 9, 2, X, up, 3)
        for row in range(int(h / 16)):
            for col in range(int(w / 15)):
                pos = c + up * (row - (int(h / 16) - 1) / 2) * 15 + X * (col - (int(w / 15) - 1) / 2) * 14
                rod("Pedal insert", key, 9, pos - up.cross(X) * -6, pos - up.cross(X) * -7.7, 4.7, 7)



def interior():
    cell()
    fascia()
    wheel()
    selector()
