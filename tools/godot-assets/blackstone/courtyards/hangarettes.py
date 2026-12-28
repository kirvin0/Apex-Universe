"""Second life of the existing ten side sheds and one open cargo hall.

Keep the old foundations, shutters and steelwork. Model fittings on both
faces, but leave the 3.5 m throat at the back of the courier hall free.
"""
from parts import *
from aerodrome import PRIMER, AZURE


# Bay groups keep their old local A01/A02 numbers. The long enamel carrier
# is sleeved over the HANGAR 2 plate in the original GLB at z=14.855 m.
UNIT = [
    ('ПОДГОТОВКА К ПОЛЁТУ', PRIMER), ('ПЛАНЕРНЫЙ КЛУБ', AZURE),
    ('ВИНТЫ И ЛОПАСТИ', MARINE), ('МОТОРНЫЙ ЦЕХ', OXIDE),
    ('КОМПЛЕКТАЦИЯ', GREEN), ('ДОСМОТР ГРУЗОВ', PRIMER),
    ('АВИАПОЧТА', OXIDE), ('БОРТПИТАНИЕ', GREEN),
    ('АВИОНИКА', AZURE), ('БОРТОВЫЕ СЕТИ', MARINE),
]

def fascia(f,name,coat):
    # The legs actually meet the frame of the old plate. Occlusion survives
    # the distance at which lettering and fasteners stop being readable.
    f.box(0,9.68,.514,22.695,1.66,.214,coat)
    for s in SIDES:
        f.box(0,9.68+s*.847,.399,22.912,.084,.646,NICKEL,tier='join')
        f.box(11.288*s,9.68,.342,.166,1.697,.68,IRON,tier='join')
        for d in (-1.25,1.25):
            f.box((9.12+d)*s,9.68,.651,.214,1.086,.034,PALE,tier='join')
        f.box(s*9.12,9.68,.651,1.05,.084,.034,AMBER,tier='join')
    f.panel(0,9.678,.659,14.287 if len(name)>13 else 11.32,1.38,name,PALE,coat,False)

def awning(f,x,w,depth,h,coat):
    # Cantilever the loaded face from the two main portal columns. The
    # lorry canopy clears both the shutter and the old number plates.
    lip=h-.072*depth
    f.span((x,h,0),(x,lip,depth),w,.182,SLATS,caps=True)
    f.box(x,lip-.085,depth,w+.18,.292,.143,coat,bev=.025)
    for t in (x-w*.44,x+w*.44):
        f.box(t,h+.577,.066,.276,1.569,.197,IRON,tier='join')
        f.span((t,h-.121,.091),(t,lip-.177,depth),.149,.192,IRON,'join',True)
        f.tube((t,h+1.23,.17),(t,lip,depth-.374),.046,NICKEL,6,'join')
        for u in (-.11,1.25):bolt(f,t,h+u,.156)
    # Under the outer beam are two capped recesses, not freestanding lights.
    for s in SIDES:
        f.box(x+s*w*.236,lip-.21,depth-.635,w*.212,.127,.262,IRON,tier='join')
        f.box(x+s*w*.236,lip-.279,depth-.635,w*.201,.035,.18,HOT,tier='join')

def process(f,coat,slots=2,side=.0):
    """High level return air and filters reached from the service side."""
    g=f.at(side,0.,0.)
    g.box(0,4.9,.095,3.98,3.14,.36,coat,tier='join',bev=.06)
    for i in range(slots):
        duct(g,(i-(slots-1)*.5)*3.54/slots,4.947,.261,3.54/slots-.238,2.52,ZINC,11)
    g.box(0,6.566,.296,4.32,.138,.848,IRON,tier='join')
    for s in SIDES:
        g.span((1.811*s,6.01,.359),(1.811*s,6.552,.665),.068,.068,NICKEL,'join')

def aerial(f,x,z,extra):
    y=14.292-abs(x)*.217
    tip=y+extra
    f.box(x,y+.158,z,2.38,.938,2.46,IRON)
    f.box(x,y+.677,z,2.58,.185,2.625,ZINC,tier='join')
    f.tube((x,y+.224,z),(x,tip,z),.217,IRON,10,r2=.067)
    for s in SIDES:
        for i in SIDES:
            f.span((x+s*.997,y+.754,z+i*.997),(x,tip-1.42,z),.062,.062,NICKEL,'join')
    f.box(x,tip-1.22,z,2.689,.095,.102,ZINC)
    for u in (-1.26,-.98,1.26,.98):
        f.tube((x+u,tip-1.95,z),(x+u,tip-.492,z),.032,NICKEL,6,'join')
    f.tube((x,tip-.01,z),(x,tip+.25,z),.119,HOT,8,'join')

def exhaust(f,x,z,count=2):
    y=14.29-abs(x)*.217
    f.box(x,y+.208,z,2.71,1.448,count*2.39+1,PLATE)
    f.box(x,y+.973,z,2.88,.153,count*2.39+1.19,ZINC,tier='join')
    for i in range(count):
        u=z+(i-.5*(count-1))*2.39
        h=y+4.81+.46*i
        f.tube((x,y+.86,u),(x,h,u),.605,IRON,12)
        for t in (y+1.16,h-1.042,h-.328):
            f.tube((x,t,u),(x,t+.159,u),.686,ZINC,12,'join')
        f.tube((x,h-.055,u),(x,h+.367,u),.598,WIRE,12,'join')
        f.tube((x,h+.337,u),(x,h+.682,u),.957,NICKEL,12,'join',True,.227)
        for s in SIDES:
            f.span((x+s*1.225,y+1.026,u),(x+s*.572,h-1.,u),.052,.052,NICKEL,'join')

def blade(f):
    """Tapered retired trainer propeller, bolted into the centre pier."""
    g=f.at(0.,4.18,0.)
    g.box(0,0,.057,1.46,1.83,.24,IRON,tier='join',bev=.079)
    g.tube((0,0,.132),(0,0,.389),.66,NICKEL,16,'join')
    g.tube((0,0,.347),(0,0,.872),.395,IRON,18,'join')
    g.tube((0,0,.835),(0,0,1.164),.392,AMBER,18,'join',True,.122)
    for i in range(3):
        q=g.at(0,0,.556,tilt=roll(i*TAU/3+.178))
        q.span((0,.24,.0),(.081,1.482,.0),.315,.153,IRON,'join',True)
        q.span((.081,1.482,.0),(.24,2.298,.0),.423,.121,INK,'join',True)
        q.span((.24,2.297,.0),(.342,2.841,.0),.314,.091,INK,'join',True)
        q.span((.342,2.835,.0),(.416,3.067,.0),.271,.083,AMBER,'join',True)
    for i in range(8):
        bolt(g,.528*cos(i*PI*.25),.528*sin(i*PI*.25),.388,.072)

def drafting(f):
    # A restoring table inside needs daylight from the roof. Raise a long
    # glazed dormer between the old light strips on the airside roof.
    for s in SIDES:
        g=f.at(7.46*s,0.,-2.36)
        g.box(.0,12.877,0,5.211,2.01,12.13,PRIMER)
        g.box(.0,13.933,0,5.681,.237,12.643,ZINC)
        win=g.at(2.616*s,0,0,-s*PI/2)
        shopfront(win,0,.044,12.663,11.67,1.021,6,INK)

def cooler(f):
    q=f.at(9.74,12.218,1.049)
    q.box(0,.388,0.,4.29,1.973,14.74,SLATS)
    for z in (-4.976,0.,4.976):
        q.box(0.,1.372,z,4.56,.772,4.797,NICKEL)
        q.tube((0,1.737,z),(0,1.928,z),1.817,WIRE,18,'join')
        for i in range(-4,5):
            x=.394*i
            r=math.sqrt(1.81**2-x*x)
            q.box(x,1.973,z,.058,.068,r*2,ZINC,tier='furnish')
        q.tube((0,1.891,z),(0,2.051,z),.326,PLATE,10,'join')

def glider(f):
    # Light sail profile fixed above the club doors. Span and tail plane
    # are distinct at grazing angles from the yard.
    g=f.at(0.,5.18,.076)
    g.box(0,0,0,.319,1.638,.218,AZURE,tier='join')
    for s in SIDES:
        for a,b,w in [((0,0,.23),(s*1.72,.24,.17),.208),
                    ((s*1.72,.24,.17),(s*3.83,.672,.1),.115),
                    ((s*3.83,.672,.1),(s*4.29,.738,.1),.077)]:
            g.span(a,b,w,.156,PALE if w>.1 else CARMINE,'join',True)
    g.tube((0,0,.0),(0,0,.531),.224,CREAM,12,'join',True,.082)

def split(f,hand):
    return f.at(0,0,hand*14.55,0 if hand>0 else PI)

def sheds(yard):
    far=yard.open('wireRow',1190,22.,262.)
    for i,rec in enumerate(SITES['Strip']):
        key='aeroWest' if i<4 else 'courier' if i<=7 else far.zone
        q=Form(key,np.array(rec[:3]),yaw(rec[3]))
        title,coat=UNIT[i]
        for s in SIDES:
            fascia(split(q,s),title,coat)
        front,back=split(q,1),split(q,-1)
        if i==0:
            # Base operations beside the flight desk. Wide, light briefing bay.
            awning(front,0.,30.,2.46,7.489,coat)
            aerial(q,-6.4,-9.17,4.118)
            blind(front,0,.393,2.1,7.527,2.21,6,PRIMER)
            process(back,coat)
        elif i==1:
            drafting(q)
            awning(back,-8.965,10.481,3.8,7.415,coat)
            for u in (front,back):glider(u)
        elif i==2:
            blade(back)
            awning(front,9.,11.37,3.184,7.403,coat)
            process(front,coat,1)
        elif i==3:
            exhaust(q,8.243,3.49)
            process(back,coat,3)
            for x in (-9.,9.):
                flood(front,x,7.54,.02)
                duct(front,x,8.39,.012,6.835,.759,NICKEL,4)
        elif i==4:
            # Cargo pallets. A loading canopy shelters the pallet transfer.
            awning(front,0.,32.69,5.24,7.465,coat)
            for x in (-16.,16.):
                back.box(x,4.189,.361,.384,8.59,.936,ZINC,tier='join')
                duct(back,x,6.556,.778,1.102,2.039,coat,8)
        elif i==5:
            awning(front,-9.,12.32,2.584,7.36,coat)
            aerial(q,13.3,-1.47,6.785)
            blind(back,0,.393,1.432,8.74,2.53,7,INK)
        elif i==6:
            # Mail sacks leave by the courtyard, not by the forest edge.
            awning(front,9.033,16.75,4.628,7.447,coat)
            blind(front,0,.393,1.32,7.743,1.917,4,PRIMER)
            back.box(0,4.42,.03,2.46,6.9,.27,OXIDE,tier='join')
            for z in range(3):
                flood(back,(z-1)*9.,7.53,.1,1.48)
        elif i==7:
            cooler(q)
            process(back,coat,3)
            awning(back,-9.,10.077,2.658,7.487,coat)
            duct(front,-.37,5.745,.02,6.18,2.13,coat,11)
        elif i==8:
            aerial(q,-8.63,9.72,7.35)
            aerial(q,6.37,-11.46,4.538)
            blind(front,0.,.393,1.56,6.78,1.66,5,coat)
            process(back,coat,1)
        else:
            exhaust(q,-7.2,-4.43,1)
            awning(front,6.467,14.064,2.663,7.477,coat)
            for x in (-15.35,15.35):
                duct(back,x,4.648,.012,3.42,3.48,coat,14)

def seam(f,p,offset,c,width=.147):
    p=np.asarray(p)
    n=np.gradient(p,axis=0)
    n=n[:,[1,0]]*[1,-1]/np.linalg.norm(n,axis=1)[:,None]
    f.ribbon(p+n*offset,width,c)

def guide(f,p,c=WHITE,step=9.,span=2.57):
    # Broken guidance, measured along the path rather than per control point.
    p=np.asarray(p)
    ds=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
    for s in np.arange(1.7,ds[-1]-span,step):
        f.ribbon(np.column_stack([np.interp([s,s+span],ds,col) for col in p.T]),.166,c)

def split_road(west,east):
    # West exit. Two converging arcs from the old training row lead back
    # onto the lorry apron. Leave the grassy islands around the pines alone.
    f=Form('aeroWest',np.array([0.,22.,0.]),yaw(0.))
    guide(f,west[3:9],LINE,6.58,2.14)
    guide(f,west[10:16],LINE,5.43,2.01)
    guide(f,west[17:-1],LINE,7.59,2.152)
    for path in (west[4:8],west[11:16],west[19:26]):
        for s in SIDES:seam(f,path,s*2.881,WHITE,.116)
    f.track([(612.67,896.68),(618.13,895.06),(624.13,896.23),(633.72,896.195),
             (638.2,899.67),(636.52,906.85),(625.32,928.2)])
    f.track([(692.52,955.16),(695.9,960.28),(702.63,958.69),(713.55,948.46),(721.72,934.07)])
    f.arrow(623.137,884.22,.568,.826)
    f.arrow(604.22,911.95,-2.588,.8)
    f.arrow(714.69,943.64,-2.377,.871)
    # East. The mail row is too narrow for two-sided lane markings.
    # A single centre guide around this dogleg better represents its width.
    e=Form('courier',np.array([0.,22.,0.]),yaw(0.))
    guide(e,east[1:6],WHITE)
    guide(e,east[23:-2],WHITE)
    e.ribbon([(1449.746,484.591),*east[10:16],(1459.16,512.87)],.154,LINE)
    e.ribbon(east[16:22],.154,LINE)
    for i in [3,4,26,27]:
        for s in SIDES:seam(e,east[i:i+2],s*3.436,WHITE)
    e.track(east[21:26])
    e.track(east[2:6])

def sling(g,x,y,z):
    # A travelling beam in the clean room picks up packed cargo. A short
    # empty sling is parked to the side of the through line.
    b=g.at(x,y,z)
    b.box(0,.27,0,2.166,.656,3.517,IRON,tier='join',bev=.137)
    b.tube((0,0,-1.192),(0,0,1.158),.441,NICKEL,14,'join')
    b.tube((0,0,-1.38),(0,0,-.941),.538,AMBER,14,'join')
    for s in SIDES:
        for i in SIDES:
            b.tube((s*.378,-.11,i*.782),(s*.093,-3.314,i*.116),.041,WIRE,6,'join')
    b.tube((0,-3.26,-.231),(0,-3.26,.231),.471,AMBER,12,'join')
    b.band([(0,-3.576,0),(0,-3.934,0),(-.227,-4.16,0),(-.223,-4.39,0),
            (.084,-4.491,0),(.308,-4.384,0),(.337,-4.211,0)],.088,NICKEL,8,'join')

def courier(yard):
    v=SITES['JetBay'][5]
    q=Form('courier',np.array(v[:3]),yaw(v[3]))
    q.roof(0,0,58.,54.98,14.32)
    gate_board(q)
    postal(q)
    # 59 x 55 m, original 9.6 m double doors. Keep a clear strip under
    # the beam even for two vehicles and the original lorry turning apron.
    for s in SIDES:
        z=s*27.5
        g=q.at(0,0,z,0 if s==1 else PI)
        g.box(0,8.738,.197,13.868,1.912,.452,PRIMER,bev=.066)
        wording='АВИАПОЧТА   /   10 км/ч' if s>0 else 'НА ПЕРРОН'
        g.panel(0,8.738,.437,12.79,1.624,wording,PALE,PRIMER,False)
        for hand in SIDES:
            g.box(5.346*hand,4.527,.071,.38,8.637,.241,PRIMER,tier='join')
            flood(g,5.346*hand,7.29,.19)
            damper=g.at(hand*9.423,0,-.67,PI)
            duct(damper,0,7.51,-.189,6.93,2.641,PRIMER,13)
        for i in range(-4,5):
            g.ribbon([(i*.966,-.42),(i*.966+.25,-1.13)],.197,WHITE)
        for u in (-1,1):
            g.ribbon([(u*3.86,-1.98),(u*3.86,-26.994)],.16,WHITE)
        if s==1:
            g.ribbon([(0.,11.17),(0.,-27.41)],.149,LINE)
        else:
            g.ribbon([(0.,-4.1),(0.,-27.41)],.149,LINE)
            g.ribbon([(0.,3.255),(0.,-1.11)],.149,LINE)
        for j in range(3):
            ux=s*(6.683+8.38*j)
            g.ribbon([(ux-3,-7.222),(ux-3,-21.433),(ux+3,-21.433),(ux+3,-7.222)],.15,LINE)
            for h in SIDES:
                g.ribbon([(ux+h*2.12,-6.373),(ux+h*1.41,-6.373)],.21,WHITE)
        # Separate the waiting strip from the hold-clear zone.
        clippings(g,-s*14.14,-14.,16.612,4.113,8)
        g.ribbon([(-s*5.87,-21.19),(-s*5.87,-1.66),(-s*23.19,-1.66)],.123,WHITE)
    for z in (-18.3,-5.7,8.41,19.58):
        with layer('join'):truss(q,z,-28.61,28.61,12.46,6.26,PRIMER,16,1.22)
        for x in (-19.,-8.,8.,19.):strip_light(q,x,11.38,z,3.488,COOL,1.079)
    for s in SIDES:
        x=s*25.55
        q.box(x,10.381,0.,.644,.672,54.32,IRON)
        q.box(x,10.677,0.,.998,.137,54.322,AMBER,tier='join')
        for z in (-26.8,-19.638,-11.778,-3.923,3.922,11.78,19.64,26.8):
            q.box(26.63*s,9.758,z,3.89,.635,.496,PRIMER,tier='join')
            q.span((28.56*s,7.67,z),(25.55*s,9.686,z),.252,.21,IRON,'join')
    for z in (2.37,5.52):
        q.box(0,11.179,z,51.871,.863,.38,AMBER)
        for h in SIDES:q.box(0,11.172+h*.449,z,51.88,.124,.692,AMBER,tier='join')
    sling(q,-14.58,10.47,3.917)
    q.track([(-1.6,31.72),(-1.216,22.64),(-3.594,16.86),(-8.487,13.97),(-14.047,11.7),(-14.812,6.655)])
    q.track([(1.39,-22.72),(3.48,-9.938),(3.426,3.292),(.026,22.49)])
    for i in range(3):
        q.lamp((-1)**i*5.411,10.91,15.38*(i-1),2.52,12.34,COOL)

def blind(g,x,z,y,w,h,panes,coat):
    # Old corrugated skins stand at z=-.05. Low iron reveals, dark recesses
    # and half-height blinds remain visible behind the tinted panes.
    g.box(x,y+.5*h,.018,w+.344,h+.185,.133,INK,tier='join')
    g.box(x,y+h*.68,.099,w-.12,h*.594,.055,IRON,tier='join')
    for s in SIDES:
        g.box(x+s*w*.5,y+h*.5,z*.5,.135,h+.046,z+.13,coat,tier='join')
        g.box(x,y+h*.5+s*h*.503,z*.5,w+.163,.117,z+.136,coat,tier='join')
    for i in range(7):
        g.at(x,y+h*(.97-.074*i),.204,tilt=pitch(.42)).box(0,0,0,w,.035,.097,ZINC,tier='furnish')
    shopfront(g,x,.393,y,w,h,panes,coat)

def gate_board(q):
    # From the west gate the driver sees the side of the mail shed,
    # not sky. Warn of the right turn BEFORE reaching the 9.6 m opening.
    g=q.at(0.,0.,-27.03)
    g.box(0,8.35,.067,14.68,2.104,.36,IRON)
    g.panel(0,8.35,.268,14.29,1.9,'НАПРАВО    →    10 км/ч',INK,AMBER,False)
    for x in (-7.36,7.36):
        g.box(x,8.32,.154,.295,2.246,.44,AMBER,tier='join')
        for s in SIDES:bolt(g,x,8.363+s*.864,.374)
    # Amber break line and a right-angle instruction clear of the reverse line.
    q.ribbon([(1.522,-17.421),(1.522,-20.4),(1.689,-20.87),(2.107,-21.209),(3.357,-21.209)],.264,WHITE,.046)
    q.ribbon([(2.741,-21.934),(3.555,-21.209),(2.741,-20.484)],.281,WHITE,.047)
    q.ribbon([(-3.472,-24.284),(3.473,-24.284)],.23,LINE,.049)
    # Opposite the opening, attached to the existing girts above car roofs.
    v=SITES['Strip'][6]
    g=Form('courier',np.array(v[:3]),yaw(v[3])).at(-18.18,0.,-7.75,PI*.5)
    # Leave the existing girt and its inspection lamp above this rack.
    g=g.at(0.,-.384,0.)
    g.box(0,3.519,.024,12.524,1.96,.367,INK,bev=.069)
    for i in range(-2,3):
        x=i*2.39
        g.span((x-.291,2.789,.289),(x+.54,3.519,.289),.104,.291,AMBER,'join',True)
        g.span((x-.291,4.249,.289),(x+.54,3.519,.289),.104,.291,AMBER,'join',True)
    # Shallow weatherproof marker on the turn back onto the return road.
    g=g.at(14.71,.384,0.)
    g.box(0,3.22,.037,5.219,1.16,.31,PRIMER,tier='join')
    g.panel(0,3.22,.214,5.086,1.027,'ПЕРРОН  →',PALE,PRIMER,False)

def postal(g):
    # The outer 49 cm of each wall are already solid. Put the parcel bank
    # and electrical gear inside that allowance and leave the floor open.
    for side in SIDES:
        back=g.at(28.97*side,0,0,side*PI*.5)
        for i in range(-3,4):
            q=back.at(7.857*i,0,0.)
            q.box(.0,.586,.133,7.506,1.39,.347,CEMENT,tier='join')
            q.box(.0,1.35,.223,7.325,.145,.284,AMBER,tier='join')
            if side<0 and i in (-2,-1,0,2):
                q.box(0,2.491,.028,5.871,2.145,.096,IRON,tier='join')
                for k in range(4):
                    y=1.77+k*.534
                    q.box(0,y-.244,.241,5.812,.066,.345,NICKEL,tier='join')
                    for j in range(6):
                        if (j*5+i+k)%7==1:continue
                        x=(j-2.5)*.939
                        tone=(BOARD,FIR,SAWN,PRIMER)[(j+k+k*i)%4]
                        q.box(x,y-.05,.214,.842,.409,.361,tone,tier='furnish')
                        q.box(x-.126,y-.03,.401,.219,.154,.014,CREAM,tier='furnish')
                for s in SIDES:q.box(2.92*s,2.5,.165,.108,2.199,.391,NICKEL,tier='join')
            elif i in (-2,2):
                q.box(0,2.653,.147,3.12,2.41,.379,IRON,tier='join')
                for j in (-1,0,1):
                    q.box(j,2.653,.37,.92,2.287,.092,PLATE,tier='join')
                    q.box(j+.319,2.46,.436,.075,.38,.04,ZINC,tier='furnish')
                    q.box(j,3.42,.421,.523,.122,.016,CREAM,tier='furnish')
                for s in SIDES:q.tube((s*.48,3.76,.188),(s*.48,8.121,.188),.096,NICKEL,8,'join')
            elif i%2==0:
                duct(q,0.,3.21,.045,4.91,2.151,NICKEL,9)
        # Monorail power above the shutter return, interrupted by fire doors.
        back.box(0,8.19,.213,53.42,.257,.221,AMBER,tier='join')
        for i in range(-3,4):
            back.box(i*7.857,8.141,.249,.163,.531,.375,IRON,tier='join')
    # A cantilevered crane service platform. It clears the truck bays and
    # runs along the existing columns, with a fixed ladder on the end wall.
    q=g.at(28.682,0.,.0,PI*.5)
    q.box(0,5.447,1.127,23.862,.211,2.689,SLATS)
    q.box(0,5.448,2.471,23.955,.326,.219,AMBER,tier='join')
    rail(q,(-11.82,5.558,2.444),(11.81,5.558,2.444),ZINC,.071)
    rail(q,(11.82,5.558,.0),(11.82,5.558,2.444),ZINC,.071)
    rail(q,(-11.82,5.558,.814),(-11.82,5.558,2.444),ZINC,.071)
    for i in [-1,0,1]:
        for s in SIDES:
            x=i*7.857+s*3.916
            q.span((x,3.43,-.006),(x,5.38,2.311),.192,.174,IRON,'join')
    ladder(q,-12.293,.15,-.137,5.82,AMBER)
    q.box(0,7.03,.921,6.03,3.,2.312,PRIMER,bev=.13)
    # Access to the booth is from the platform, on the ladder side.
    q.box(-3.086,6.699,.889,.143,2.284,1.55,IRON,tier='join')
    q.box(-3.167,6.663,.889,.053,2.176,1.374,ZINC,tier='join')
    q.box(-3.218,7.153,.889,.06,.75,1.121,INK,tier='join')
    q.box(-3.296,6.574,1.35,.174,.07,.29,AMBER,tier='bolt')
    q.box(3.022,7.386,.916,.048,1.52,1.949,INK,tier='join')
    shopfront(q.at(3.056,0.,.917,-PI/2),0,.017,6.65,1.863,1.481,2,ZINC)
    q.box(0,7.423,2.117,5.698,1.744,.135,WIRE,tier='join')
    shopfront(q,0,2.293,6.684,5.617,1.429,5,ZINC)
    q.box(0,8.596,1.149,6.35,.208,2.756,IRON)
    for s in SIDES:
        q.box(7.21*s,9.588,.236,3.376,.134,1.964,IRON,tier='join')
        strip_light(q,7.21*s,9.254,1.12,2.7,HOT,.309)
