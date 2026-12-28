"""Precast works. Receipt of dry stock above stack road. West half of the
erecting hall is kept in production. The delivery gate returns to road level
under the gallery, so there is no rail-road level crossing."""
from old_shop import gantry
from parts import *

# One 6 m line of moulds. Exactly this spacing and these spandrels can be
# seen on the rising façade on the south-west construction site.
PANEL='b2afa401'
JAMB='94928601'
SIDING='27676d05'
YELLOW='e8b44a07'
COVER='c9c4af05'
CODE='ЖБ–17'
def element(f,seal=True,exposed=True):
    # A 5.86 x 0.62 m prestressed edge beam. Sleeves for the two lifting
    # pins and a cast-in steel end plate. The flat cant supports the slab.
    f.box(0,0,0,5.86,.639,.557,PANEL,tier='join',bev=.046)
    f.box(0,-.224,-.311,5.853,.146,.266,JAMB,tier='join')
    f.box(0,.288,0,5.868,.074,.596,CONCRETE,tier='furnish')
    for s in SIDES:
        f.box(s*2.914,0,0,.048,.414,.354,IRON,tier='furnish')
        if exposed:
            f.tube((s*1.78,.309,0),(s*1.78,.368,0),.059,IRON,8,'furnish')
            f.tube((s*1.78,.341,0),(s*1.78,.382,0),.029,WIRE,6,'bolt')
        for k in SIDES:bolt(f,2.52*s,.16*k,.278,.032)
    if seal:
        f.sign(-1.651,-.038,.293,1.281,.317,CODE,INK,'d9bd7a07',False)
        f.box(-2.39,-.017,.284,.121,.46,.03,OXIDE,tier='furnish')
        for k in range(3):f.box(-.876+.11*k,-.078,.291,.063,.17,.041,IRON,tier='bolt')

def stock(f,stacks=2,turned=False):
    f.collision(0,.49*stacks-.18,0,5.967,.982*stacks,1.614)
    for i in range(stacks):
        q=f.at(0,i*.818,0)
        for t in SIDES:
            q.box(t*1.954,.05,0,.238,.218,1.983,BOARD,tier='join')
            u=q.at(0,.492,t*.421,PI if t<0 else 0)
            element(u,i==stacks-1,i==stacks-1)
    if turned:
        for x in [-1.878,1.878]:
            f.box(x,.409*stacks,0,.095,.815*stacks,1.659,OXIDE,tier='furnish')
            f.box(x,.816*stacks,0,.102,.061,1.697,AMBER,tier='furnish')

def ends(f,north):
    # Bright, wide roll-up door framed by two cast concrete piers. Keep the
    # through clearance, the original face/number plates and the side lane.
    for s in SIDES:
        f.box(s*10.142,3.124,0,10.722,7.223,.635,JAMB)
        f.box(s*10.142,.248,0,10.825,1.329,.778,'5c605801',tier='join')
        f.box(s*10.142,8.925,0,10.71,4.478,.58,SIDING)
        f.box(s*10.142,14.064,0,10.758,1.262,.637,SIDING)
        shopfront(f,s*10.142,0,11.169,10.615,2.312,7,INK)
        f.box(s*10.142,10.744,.427,10.359,.167,.465,YELLOW,tier='join')
        for x in [5.06,9.986,15.10]:
            f.box(x*s,7.075,0,.425,15.11,1.025,PANEL)
            f.box(x*s,.947,.075,.594,2.321,1.082,JAMB,tier='join',bev=.055)
            f.box(x*s,6.617,.095,.547,.238,1.057,CONCRETE,tier='join')
            f.box(x*s,13.607,.104,.579,.278,1.152,CONCRETE,tier='join')
        for i in [1.207,2.715,4.223,5.731]:
            f.box(10.16*s,i,.313,10.691,.041,.067,IRON,tier='furnish')
        if (s==1)==north:
            personnel(f,s*7.289,-.09,.392,MARINE)
            f.sign(s*7.376,2.922,.432,2.195,.546,"ОТК",INK,PALE,False)
            duct(f,s*12.881,4.595,.357,3.877,1.933,IRON)
            radiator(f,s*12.169,1.832,.438,2.865,1.329)
            pipe(f,[(s*14.19,.139,.806),(s*14.19,1.396,.806),(s*13.384,1.39,.806)],.082,ZINC)
        else:
            for x in [7.56,12.499]:
                door(f,x*s,-.08,.432,3.994,4.844,dark(PLATE,1.03))
                f.box(x*s,5.688,.39,4.344,.097,.726,NICKEL,tier='join')
        flood(f,s*7.543,5.552,.453,1.479,COOL)
        f.box(s*4.974,3.414,.249,.628,6.883,.956,MARINE)
        f.box(s*4.931,1.404,.231,.75,2.813,1.127,STRIPE,tier='join',bev=.047)
        f.box(s*4.977,4.649,.721,.144,.827,.112,GLOW,tier='join')
        f.box(s*4.887,1.389,-.444,.457,2.852,.476,STRIPE,tier='join')
        # Interior carries the overhead distribution header.
        f.box(s*10.081,6.289,-.426,10.519,.286,.337,IRON,tier='join')
        f.box(s*10.081,5.399,-.344,9.977,.705,.092,dark(YELLOW,1.043),tier='join')
        f.at(0,0,0,PI).sign(s*7.652,3.827,.406,3.666,.742,'СЕКЦИЯ   17' if s>0 else 'ПОСТ   06',CREAM,INK)
        pl=f.at(s*12.92,0,-.547,PI)
        if (s==1)==north:duct(pl,0,3.209,.027,3.,2.024,MARINE)
        else:personnel(pl,0,-.097,0)
        for j in range(6):
            f.box(s*10.121,7.244+j*.504,.355,10.461,.058,.068,dark(PLATE,.93),tier='furnish')
    f.box(0,10.591,0,9.647,8.211,.671,SIDING)
    f.box(0,9.63,.414,9.912,5.613,.243,'32808509',tier='join')
    door(f,0,-.145,.256,9.418,6.644,AMBER,True,False)
    f.sign(0,8.493,.573,8.661,1.527,'ФОРМОВКА   /   17',PALE,MARINE)
    f.sign(0,7.262,.635,7.977,.693,'ВЫЕЗД   ↑     /    ПЕРРОН   →' if not north else 'ОТГРУЗКА   ↑',INK,YELLOW)
    f.at(a=PI).sign(0,7.713,.424,7.729,.983,'ПЕРЕВАЛ   ↑' if north else 'ВЕСЫ   →     /    ПЕРРОН   ←',INK,YELLOW)
    f.box(0,14.608,0,31.12,.283,1.02,IRON)
    # Pitched spandrels cap the roof over the gable, with boxed-out
    # clerestory stop ends that can be seen from upper construction terraces.
    for s in SIDES:
        for t in SIDES:
            vs=[(0,14.623,.169*t),(s*15.54,14.623,.169*t),(s*15.54,14.761,.169*t),(0,16.627,.169*t)]
            f.face(vs[::(s*t)],COVER,[(x,y) for x,y,z in vs][::(s*t)])
        f.span((s*15.655,14.789,.512),(0,16.684,.512),.363,.257,YELLOW)
    f.box(0,15.823,.04,9.421,2.741,.586,COVER)
    duct(f,0,15.822,.331,6.326,1.583,MARINE)

def wall_bay(f):
    # Interior and exterior faces share the precast rib and punched panel.
    f.box(0,2.406,0,5.987,5.755,.573,'a6a59a01')
    f.box(0,.344,0,6.,1.393,.719,JAMB,tier='join')
    f.box(0,9.495,0,5.998,3.284,.491,SIDING)
    f.box(0,13.946,0,5.982,1.411,.492,PLATE)
    for start,h in [(5.296,2.61),(11.13,2.203)]:
        shopfront(f,0,.019,start,5.978,h,4,INK)
        for s in SIDES:f.box(0,start-.195,.29*s,6.,.266,.27,PALE,tier='join')
    f.box(0,8.274,.278,6.,.199,.254,YELLOW,tier='join')
    f.box(0,9.182,-.341,6.,.383,.39,IRON,tier='join')
    for i in range(4):f.box(0,1.046+i*1.092,.271,6.,.032,.094,IRON,tier='furnish')
    for i in range(5):f.box(-2.104+1.052*i,13.932,.259,.087,1.334,.11,NICKEL,tier='furnish')

def casting_bed(q):
    # Reusable formwork for 6 m edge panels, tie bolts, hydraulic stops.
    q.collision(0,.857,0,7.891,1.74,2.417)
    for t in SIDES:
        q.box(t*2.887,.423,0,1.364,.983,2.247,CEMENT,tier='join',bev=.068)
        q.box(t*3.415,1.012,.12,.554,.611,2.425,MARINE,tier='join')
        q.tube((t*3.957,1.383,.0),(t*2.948,1.383,0),.178,ZINC,10,'furnish')
        q.box(t*3.285,1.841,0,.298,.352,2.184,YELLOW,tier='join')
    q.box(0,1.004,0,7.51,.241,2.38,INK,tier='join')
    for t in [-.821,0.,.821]:
        q.box(0,1.346,t,6.036,.581,.14,PLATE,tier='join')
        q.box(0,1.617,t,6.243,.115,.163,YELLOW,tier='furnish')
        for i in range(-4,5):q.box(i*.685,1.338,t+.076,.084,.521,.098,NICKEL,tier='furnish')
    element(q.at(0,1.532,.419))
    for j in range(6):q.tube((-2.94,1.55,-.82+.14*j),(2.94,1.55,-.82+.14*j),.023,OXIDE,6,'bolt')

def shop(yard):
    f=yard.reuse('casting','BlueHall',4)
    yard.cut('wall',-537.389,375.955,.216,.216)
    for a,b in [(-27.12,-14.624),(-3.376,27.12)]:
        f.collision(15.1,7.132,(a+b)*.5,1.18,15.292,b-a)
    f.roof(0,0,30.296,54.1,14.777)
    f.pad(0,0,30.791,54.692,2)
    f.paving(0,0,30.74,54.705,'9e9c9010',.032,1.72)
    wall_bay(f.repeat('precast',[f.at(s*15.1,0,z,-s*PI/2) for s in SIDES for z in range(-24,25,6) if s<0 or z not in (-12,-6)]))
    for s in SIDES:
        ends(f.at(0,0,s*26.897,0 if s==1 else PI),s<0)
        q=f.at(15.1*s,0,0,-s*PI/2)
        for z in range(-27,28,6):
            if s==1 and z==-9:continue
            u=-s*z
            q.box(u,7.061,0,.597,15.351,.84,PANEL)
            q.box(u,.863,.328,.786,2.117,.414,JAMB,tier='join',bev=.066)
            q.box(u,5.096,.452,.862,.231,.22,CREAM,tier='join')
            q.box(u,5.804,-.611,.495,12.41,.551,JAMB,tier='join')
            q.box(u,9.832,-1.167,.658,.671,1.572,IRON,tier='join')
            q.span((u,8.52,-.824),(u,9.72,-1.686),.214,.357,IRON,'join')
            if z in [-21,21]:drain(q,u+.566,.35,-.061,14.721,.57)
        f.box(s*13.623,10.367,0,.52,.62,53.35,MARINE)
        f.box(s*13.623,10.746,0,.257,.142,53.35,ZINC,tier='join')
        f.box(s*13.623,10.261,0,.612,.092,53.35,YELLOW,tier='join')
        for d in np.arange(-25.,26.,5.11):f.paving(s*4.226,d,.125,3.187,LINE,.047)
        f.paving(s*8.554,8.531,.162,31.416,WHITE,.046)
        for z in (-15.,3.,21.):f.lamp(s*6.168,12.66,z,5.554,21.04,COOL)
    ridge(f,0,0,30.67,54.186,14.762,1.947,COVER,.549,1.248,slot=4.584)
    f.box(0,17.886,0,9.985,.321,54.484,TIN)
    # Long roof monitor with real transparent bands. Open light wells in the
    # upper corners plus views clear through both rows of high transoms.
    for s in SIDES:
        q=f.at(s*4.611,0,0,-s*PI/2)
        q.box(0,16.215,.0,54.384,.538,.327,SIDING)
        for z in range(-24,25,6):shopfront(q,z,.082,16.499,5.919,1.219,3)
        for z in range(-27,28,6):q.box(z,16.142,0,.189,3.126,.236,NICKEL,tier='join')
        f.box(s*4.943,17.824,0,.198,.371,54.687,AMBER,tier='join')
        f.box(0,16.166,s*27.101,9.487,3.267,.349,SIDING)
        for i in range(6):
            w=(6-i)*1.798
            for sign in SIDES:
                f.box(sign*(4.564+w*.5),14.659+.219*(i+.5),s*27.101,w,.247,.349,SIDING)
        for sign in SIDES:
            f.span((sign*4.596,16.116,s*27.337),(sign*15.867,14.683,s*27.337),.232,.189,NICKEL)
        for z in (-18,0,18):
            f.tube((s*10.36,15.31,z),(s*10.36,16.45,z),.976,NICKEL,12,'join')
            f.tube((s*10.36,16.35,z),(s*10.36,16.92,z),1.221,TIN,12,r2=.406)
            f.tube((s*10.36,16.148,z),(s*10.36,16.326,z),1.083,IRON,12,'furnish')
    b=f.repeat('roof_trusses',[f.at(0,0,z) for z in range(-21,22,6)])
    truss(b,0,-15.08,15.08,13.269,1.871,dark(PLATE,.93),14,1.304)
    for s in SIDES:strip_light(b,s*6.168,12.847,0,4.611,COOL,.437)
    gantry(f,6.17,-10.193,13.623,11.331,YELLOW,3.496)
    for z in [-15.,-4.4,6.1]:
        casting_bed(f.at(-11.524,0,z,-PI/2))
    stock(f.at(-11.324,0,18.19,-PI/2),3)
    # Distribution cabinet, enclosed stair to the craneway, interior return.
    for z in [6.339,18.541]:stock(f.at(11.727,0,z,PI/2),2,True)
    gear=f.at(14.61,0,12.526,PI/2)
    ladder(gear,0,0,.11,10.96,AMBER,True)
    gear.box(0,10.851,.62,4.736,.268,1.989,IRON,tier='join')
    rail(gear,(-2.328,11.,1.614),(2.341,11.,1.614))
    for z in [10.26,14.846]:
        f.span((14.39,8.943,z),(13.36,10.819,z),.154,.187,NICKEL,'join')
    intake=f.at(-14.116,0,-22.861,-PI/2)
    intake.box(0,1.482,0,4.117,3.342,1.482,PLATE,True,tier='join',bev=.149)
    for x in [-1.254,.0,1.254]:
        duct(intake,x,1.798,.773,1.053,1.316,IRON)
        intake.box(x,2.692,.785,.482,.191,.076,GLOW,tier='furnish')
        pipe(intake,[(x,2.816,0),(x,4.633,0),(x,4.99,-.987)],.149,PLATE)
    # In-bay delivery gate. No lip above rail or concrete.
    q=f.at(15.1,0,-9,-PI/2)
    q.box(0,11.175,0,12.41,7.11,.656,SIDING)
    q.box(0,7.886,0,12.34,.726,.934,YELLOW,True)
    q.at(a=PI).sign(0,8.636,.429,9.211,.98,"ПЕРРОН   ↑     /    17",INK,YELLOW)
    for s in SIDES:
        q.box(s*5.917,3.728,.044,.611,8.056,1.092,IRON)
        q.box(s*5.863,1.25,0,.694,2.735,1.194,STRIPE,tier='join')
        q.box(s*5.883,4.884,-.601,.234,.699,.159,GLOW,tier='join')
        q.box(s*5.927,3.532,.718,.146,7.228,.216,NICKEL,tier='furnish')
        q.box(s*6.46,7.71,.812,.53,.949,.93,REDROOF,tier='join')
        q.tube((s*6.46,7.733,.823),(s*5.938,7.733,.823),.301,ZINC,8,'furnish')
    q.tube((-5.994,7.756,.652),(5.994,7.756,.652),.36,IRON,12,'join')
    q.box(0,8.379,.513,12.7,.169,1.766,NICKEL,tier='join')
    q.sign(0,7.644,.984,6.041,.881,"СКВОЗНОЙ   ↑",CREAM,MARINE)
    for s in SIDES:
        f.arrow(s*1.904,19.5,PI if s==1 else 0.,.952)
    f.track([(0.,33.4),(.021,15.23),(.39,6.861),(1.43,.676),(3.442,-3.231),(6.216,-6.306),
             (10.616,-8.137),(15.1,-8.83),(26.181,-9.6),(32.28,-10.94),(41.23,-15.74),(45.412,-20.622)])
    # Space to swing a trailer, supporting bays are off the guest's line.
    f.pad(25.,-9.717,21.856,12.98,2)
    f.paving(23.432,-9.312,17.69,11.65,PAVING,.029)
    f.ribbon([(15.469,-4.4),(23.113,-4.562),(29.639,-5.562),(35.613,-7.123)],.157,LINE,.049)
    f.ribbon([(15.42,-13.631),(24.173,-13.531),(29.424,-14.607),(34.83,-17.517)],.157,LINE,.049)
    f.paving(.077,33.237,11.206,12.493,PAVING,.027)
    f.ribbon([(4.489,27.336),(4.846,34.438),(6.122,37.454),(8.108,39.789)],.154,WHITE,.046)
    for i in range(-4,5):f.paving(i,33.178,.547,1.825,'c4c0ac11',.048)
    f.paving(0.,-33.388,10.996,12.888,PAVING,.029)
    q.arrow(-2.376,5.743,0,1.119)
    q.arrow(2.396,10.23,PI,.943)
    return f


def trestle(f,w,h,coat=YELLOW,foot=1.,slant=.67):
    # The feet land independently on the sampled bed. The top chord always
    # follows the elevation of the connected run, even on staggered terraces.
    delta=min(h*.15,slant)
    for s in SIDES:
        x=(w*.5+delta)*s
        y=f.bed(x,0.)
        col=(x,y+.425,0)
        f.box(x,y-.266,0,foot,1.767,foot*1.72,JAMB,True)
        f.box(x,y+.648,0,foot*.75,.186,foot*1.375,IRON,tier='join')
        f.span(col,(s*w*.5,h-.319,0),.391,.644,coat)
        for t in SIDES:
            f.span((x+t*.222,y+.706,0),(s*w*.5+t*.222,h-.398,0),.126,.767,IRON,'join')
            bolt(f,x+.25*t,y+.731,.622)
        f.collision(x-s*delta*.5,(h+y)*.5,0,.443+delta,h-y,.684)
    steps=max(2,round(h/3.982))
    for j in range(steps):
        def leg(t,s):return ((w*.5+delta*(1-t))*s,.749+(h-1.42)*t,0.)
        for t in SIDES:f.span(leg(j/steps,t),leg((j+1)/steps,-t),.137,.128,coat,'join')
        f.span(leg(j/steps,1),leg(j/steps,-1),.177,.179,IRON,'join')
    f.box(0,h-.643,0,w+1.055,.621,1.212,IRON)
    for edge in SIDES:f.box(0,h-.623,.609*edge,w+.824,.257,.117,ZINC,tier='join')

def feed(yard,f):
    g=yard.open('kiln',-474.,24.,327.)
    p=np.array((47.,23.544,-22.))
    b=f.plan(25.46,-22.8)
    q=np.array((b[0]+474.,15.47,b[1]-327))
    az=math.atan2(-(q[0]-p[0]),q[2]-p[2])
    conveyor(g,p,q,2.85,YELLOW)
    for x in [10.,-45.]:
        u=p+(q-p)*((x-p[0])/(q[0]-p[0]))
        trestle(g.at(x,0,u[2],az),2.54,u[1],YELLOW)
    # Discharge at the existing mixing plant, short dust hood and bridge.
    src=g.at(*p,az)
    src.box(0,.27,-.782,3.737,3.289,3.584,PLATE)
    src.box(0,1.991,-.78,4.217,.164,3.973,IRON)
    src.box(0,-1.642,-.26,4.518,.325,4.986,IRON)
    for s in SIDES:
        rail(src,(s*2.174,-1.467,-2.682),(s*2.174,-1.467,2.09))
        src.span((s*1.7,-1.573,1.636),(s*1.75,-4.,-2.),.266,.271,YELLOW,'join')
    duct(src,0,.314,.983,1.943,1.)
    chute(src.at(0,0,-1.669),0,0,-6.22,5.091,3.169,3.378,1.758,COVER)
    # Motor housing above the low screening annex, bottom opens to the west.
    t=f.at(25.46,0,-22.8)
    t.box(0,4.796,0,6.432,10.869,7.251,SIDING,True)
    t.box(0,.56,0,6.71,1.462,7.528,JAMB,tier='join')
    t.box(0,10.216,0,7.357,.425,8.36,IRON)
    t.box(0,13.073,0,5.677,5.623,6.775,PANEL)
    t.box(0,16.372,0,4.393,2.879,4.843,MARINE)
    t.box(0,17.886,0,4.934,.191,5.43,IRON)
    for s in SIDES:
        q=t.at(s*3.23,0,0,-s*PI/2)
        rail(q,(-3.982,10.397,.376),(3.948,10.397,.376))
        q.box(0,8.231,.043,7.231,1.213,.093,YELLOW)
        for x in [-3.519,0.,3.519]:
            q.box(x,5.211,.064,.186,10.624,.232,IRON,tier='join')
            q.box(x,9.724,.317,.428,.52,.569,IRON,tier='join')
        q.box(0,12.715,-.362,6.728,.267,.154,MARINE,tier='join')
        duct(q,0,14.116,-.301,3.764,1.477)
        q=t.at(0,0,s*3.645,0 if s==1 else PI)
        if s<0:
            ladder(q,1.722,0,.142,11.354,AMBER,True)
            personnel(q,-.775,-.071,.0)
            q.sign(-.67,3.212,.141,2.943,.635,'ПОДАЧА',CREAM,INK)
        else:
            duct(q,0,3.583,.042,4.429,2.323,IRON)
            pipe(q,[(-1.926,.079,.501),(-1.926,5.786,.501),(1.376,5.786,.501),(1.376,6.961,-.771)],.147,ZINC)
        q.box(0,9.637,.29,5.995,.206,.789,IRON,tier='join')
        flood(q,0,9.372,.33,1.669)
    conveyor(f,(24.018,13.766,-22.8),(14.45,11.411,-22.8),2.73,SHEET,True)
    # Gallery from the screening housing to dispatch. The driver passes
    # below a real steel truss and sees the light strip in the side panes.
    u=f.at(25.46,0,-9.298,PI/2)
    u.roof(0,0,20.281,4.275,6.635)
    u.box(0,6.876,0,20.322,.467,3.472,IRON,True)
    u.box(0,10.351,0,20.881,.242,3.82,SHEET)
    for s in SIDES:
        v=u.at(0,0,s*1.614,PI if s<0 else 0)
        v.box(0,7.559,0,20.334,1.229,.146,SIDING)
        v.box(0,9.832,0,20.334,1.032,.146,SIDING)
        for j in range(6):
            x=(j-2.5)*3.392
            shopfront(v,x,0.,8.194,3.356,1.148,2)
            v.span((x-1.697,6.962 if j%2 else 10.186,.214),
                   (x+1.697,10.186 if j%2 else 6.962,.214),.144,.173,YELLOW)
            v.box(x+1.679,8.496,.153,.144,3.268,.161,IRON,tier='join')
        v.box(0,6.947,.218,20.756,.497,.287,YELLOW)
        v.box(0,10.213,.208,20.864,.295,.212,IRON)
        v.sign(.105,7.665,.422,8.753,.839,"ПОДАЧА    /    ЖБ–17",INK,YELLOW)
        for j in [-5.,0.,5.]:
            strip_light(v,j,6.511,-1.546 if s==1 else -.677,1.625)
    u.lamp(0,6.066,0,1.611,7.886)
    u.live("motor",-8.48,8.318,-.369)

def dispatch(f):
    b=f.at(25.46,0,4.625)
    b.box(0,4.733,0,4.815,10.646,8.011,SIDING,True)
    b.box(0,1.655,0,4.963,4.305,8.272,JAMB,tier='join')
    b.box(0,10.212,0,5.66,.319,8.772,NICKEL)
    b.box(0,10.72,1.163,3.44,.646,4.228,MARINE,tier='join')
    for s in SIDES:
        q=b.at(s*2.464,0,0,-s*PI/2)
        q.box(0,6.781,.011,7.984,.316,.197,YELLOW)
        for x in [-3.823,.0,3.823]:
            q.box(x,4.861,.104,.299,10.461,.278,IRON)
            q.box(x,1.369,.091,.381,2.991,.458,STRIPE,tier='join')
        for x in [-1.888,1.888]:
            duct(q,x,5.137,.086,2.743,1.446)
            q.box(x,8.289,.003,2.387,1.271,.206,INK,tier='join')
            for k in SIDES:q.box(x+k*.599,8.289,.117,1.073,1.038,.106,'71898f02',tier='join')
        if s==1:
            personnel(q,-2.032,0,.109)
            q.sign(-2.082,3.026,.211,2.856,.626,"ПУЛЬТ",PALE,INK)
            radiator(q,2.111,2.099,.267,2.49,1.618)
    q=b.at(0,0,-4.204,PI)
    drain(q,-1.945,.08,.173,10.399)
    door(q,0,-.078,.0,2.805,4.478,PLATE)
    flood(q,0,5.962,.228)
    q.sign(0,5.554,.144,2.836,.614,'ОТГРУЗКА',INK,YELLOW)
    # Clear the existing marshal, tractor-trailer and reach of the side gate.
    b=f.at(20.746,0,17.814,-PI/2)
    b.pad(0,0,18.63,11.704)
    b.paving(.0,0.,18.668,11.622,'a6a39110',.031)
    for x in [-5.851,0.,5.984]:b.paving(x,0.,.041,11.62,'62594911',.042)
    b.roof(0,0,18.417,11.039,6.428)
    b.box(0,6.732,0,18.949,.239,11.976,COVER)
    b.box(0,6.497,5.973,18.957,.47,.228,IRON)
    b.box(0,6.479,6.111,18.869,.163,.082,YELLOW,tier='join')
    for x in [-8.922,-2.938,3.046,8.914]:
        girder(b,x,5.669,0.,6.612,.371,MARINE)
        b.span((x,4.52,5.636),(x,6.527,3.647),.15,.18,IRON,'join')
        b.box(x,6.476,.046,.289,.398,11.517,YELLOW,tier='join')
        if x>8.5 or x<-8.5:drain(b,x-.368,5.957,-.074,6.731)
    for x in (-5.85,.0,5.92):strip_light(b,x,6.224,-.343,3.42,HOT)
    b.sign(-5.65,5.868,6.041,5.495,.753,'17   /   ПАНЕЛИ',INK,YELLOW)
    for t in [-4.282,4.111]:
        stock(b.at(t,0,-3.69),2,True)
        b.paving(t,-3.577,6.262,2.331,'81796210',.043)
    b.box(-.386,6.128,-3.615,17.477,.467,.388,YELLOW,tier='join')
    rail(b,(-8.731,.077,-5.216),(8.613,.077,-5.216),IRON)
    b.lamp(0,5.927,.354,2.853,11.814)
    b.ribbon([(-13.611,-2.344),(9.566,-2.344),(15.398,.023),(20.092,1.344)],.136,LINE,.048)
    b.track([(-18.,-.337),(-11.,.22),(.231,.64),(10.061,1.11),(14.371,2.61)])
    for x in (-9.335,9.34):b.box(x,6.574,0,.201,.492,12.022,IRON,tier='join')
    u=f.at(0,0,29.3)
    grate(u,0,0,8.782,.581)
    u.paving(0,1.868,8.299,.392,LINE,.053)
    u.track([(0.,.162),(-.183,4.336),(-1.724,9.667),(-4.068,13.191),(-9.581,17.82),(-15.114,20.16),(-20.228,21.817)])
    f.track([(0.,-27.337),(-.214,-32.72),(.295,-37.32),(2.052,-44.736),(4.541,-50.122),(6.358,-56.397),(7.32,-65.94)])

def build(yard):
    f=shop(yard)
    feed(yard,f)
    dispatch(f)
    fr=ROADS['freight']
    st=ROADS['stack']
    yard.path('Casting',[*fr[72:74],(-580.,427.62),(-567.,425.),(-558.,419.),(-554.,411.),
        f.plan(0,27),f.plan(0,10), f.plan(1,2),f.plan(3,-3), f.plan(7,-7),f.plan(12,-8.7),
        f.plan(20,-9),f.plan(30,-10),(-515.,363.),(-508.,358.),(-501.,350.),*st[39:41]],7.8)
    yard.path('CastingStreet',[*fr[72:80],(-522.,426.9),(-514.861,423.3),(-510.631,418.4),*st[33:41]],10.7)
