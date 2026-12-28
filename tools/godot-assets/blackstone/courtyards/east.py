"""One station on the bypass. The hillside determines both the forecourt
level and the small size of the two lay-bys. No new fuel trade triggers.
"""
from parts import *

ROAD='225d4b07'
WOOD='88583b08'
CHALK='dfdbcd07'
BLACK='25323607'
RED='c0403207'
DUSK='64615c10'

def marker(f,x,z,a,caption,small='',width=7.68,bottom=2.,colour=ROAD,fill=0.):
    y=f.bed(x,z)+fill
    g=f.at(x,y,z,a)
    h=2.31 if small else 1.55
    for s in SIDES:
        pos=s*width*.362
        girder(g,pos,0,-.483,bottom+h,.219,NICKEL)
        g.box(pos,.254,0,.526,.743,.499,CEMENT,tier='join',bev=.044)
    g.box(0,bottom+h*.5,0,width,h,.221,ZINC,True)
    g.sign(0,bottom+h-.728,.158,width-.136,1.34,caption,PALE,colour)
    if small:g.sign(0,bottom+.455,.158,width-.136,.791,small,CHALK,BLACK)
    for y0 in (bottom+.23,bottom+h-.25):
        g.box(0,y0,-.174,width-.21,.086,.084,ZINC,tier='join')
    for s in SIDES:flood(g,width*.324*s,bottom+h,.17,1.93)

def hillside(f):
    # Stepped cut. The ribbed rear faces return into the natural slope.
    # A drain discharges to the shallow swale beside the exit.
    levels=[(-69.,-53.,2.81),(-53.,-37.,3.91),(-37.,-25.,4.67),
            (-25.,-9.,5.72),(-9.,11.,6.62),(11.,27.,6.91),(27.,47.,6.059)]
    for j,(left,right,h) in enumerate(levels):
        x=(left+right)*.5
        w=right-left
        f.box(x,h*.5-.591,-19.925,w,h+1.182,.779,CEMENT,True)
        f.box(x,h-.087,-19.792,w,.233,1.092,LIME)
        for k in range(int(w/4.)):
            u=left+2.+4*k
            f.box(u,h*.48,-19.532,3.911,h*.961,.124,CONCRETE,tier='join')
            if k%2==0:
                f.box(u,.576,-19.394,.32,.298,.205,IRON,tier='join')
                f.tube((u,.585,-19.26),(u,.563,-19.029),.104,NICKEL,10,'furnish')
            f.span((u+1.936,-.26,-18.95),(u+1.936,h-.19,-19.332),.372,.63,CEMENT,'join',True)
        if j:pipe(f,[(left,levels[j-1][2]-.452,-19.183),(left,.292,-19.183),(left,.082,-18.83)],.121,IRON)
        if 1<j<6:rail(f,(left,h,-19.925),(right,h,-19.925),ZINC)
        f.ribbon([(left,-18.699),(right,-18.699)],.216,GREASE[:6]+'10',.043)
        for i in np.arange(left+2,right-1.,7.):grate(f,i,-18.721,1.214,.38)
    for x,s,h in [(-69.,-1.,2.47),(47.,1.,5.76)]:
        for i in range(3):
            y=(1.-i*.291)*h
            f.box(x,y*.5-.422,-17.213+4.553*i,.672,y+.844,4.561,CEMENT,True)
            f.box(x,y,-17.213+4.553*i,.797,.181,4.57,SILL)

def meet(f):
    # Warm side facing the lake and the four ordinary parking stalls.
    # Suspended sloping canopy tied into a long stone base on the cut.
    g=f.at(29.,0,-14.391)
    g.collision(0,1.957,0,24.336,4.832,7.357)
    g.box(0,.084,0,24.74,.547,7.74,CEMENT)
    g.box(0,.661,0,24.326,.887,7.345,CONCRETE)
    g.box(0,3.875,0,24.61,1.35,7.406,CHALK)
    g.box(0,2.214,-3.521,24.336,4.471,.374,TIN)
    g.box(-1.152,2.224,.42,.266,4.498,6.451,CLINKER,tier="join")
    for s in SIDES:
        end=g.at(s*12.138,0,0,-s*PI/2)
        end.box(0,2.194,0,7.384,2.207,.187,BRICK)
        duct(end,1.287,2.748,.164,2.786,.718,ZINC)
    shopfront(g,5.547,3.54,1.151,12.882,2.138,8,BLACK)
    g.box(-6.683,2.168,3.581,11.021,2.23,.231,BRICK)
    personnel(g,-2.729,.082,3.637,ROAD)
    door(g,-8.554,.256,3.831,4.972,2.964,BLACK)
    g.box(-8.57,4.118,4.016,6.245,.782,.715,BLACK,tier="join")
    g.sign(-8.57,4.118,4.389,6.11,.724,"ДОРОЖНАЯ СЛУЖБА",PALE,BLACK)
    g.sign(5.79,3.962,3.784,9.872,1.01,"ВОСТОК   /   ПЛОЩАДКА  4",PALE,ROAD)
    # Dispatch counter, shared table and a laminated road diagram.
    desk(g,4.417,.371,1.322,4.216)
    g.box(7.401,1.18,-.97,4.38,.139,1.012,SAWN,tier='join')
    for x in [5.52,9.12]:g.box(x,.638,-.962,.288,1.024,.717,IRON,tier='join')
    g.sign(6.042,2.117,-3.282,4.717,1.356,"БРИГАДА    /    12",PALE,ROAD)
    roof=g.at(0,4.884,1.482,tilt=pitch(-.069))
    roof.box(0,0,0,26.599,.17,11.597,TIN)
    for x in np.linspace(-13,13,22):
        roof.box(x,.097,0,.061,.116,11.584,ZINC,tier='join')
    roof.box(0,-.237,5.887,26.688,.668,.192,RED)
    roof.box(0,-.611,5.887,26.72,.1,.132,HOT,tier="join")
    for x in [-12.492,-4.717,-.264,11.965]:
        girder(g,x,4.783,-.172,4.889,.219,BLACK)
        g.span((x,3.237,4.78),(x,4.978,6.891),.167,.183,BLACK,'join',True)
        g.box(x,4.686,2.68,.161,.242,8.796,ZINC,tier="join")
    for x in (-8.72,-.63,7.364):strip_light(g,x,4.801,5.03,2.494,HOT,.173)
    for x in [-12.611,12.611]:drain(g,x,-3.926,.19,4.657)
    g.box(0,4.418,-3.989,26.44,.221,.243,ZINC)
    g.box(-7.23,5.103,-.271,4.28,.884,2.54,CHALK,tier='join')
    duct(g,-7.23,5.268,1.118,3.754,.683,ZINC)
    g.box(0,.103,5.491,26.41,.349,3.458,SILL,True,tier="join",bev=.087)
    g.lamp(3.017,4.142,4.63,1.532,9.65)
    for x in [-11.21,-4.719,11.941]:
        bollard(g,x,.24,7.093,1.038,c=RED)
    # Fuel traffic has its own channel: do not make a short cut through
    # waiting cars or the tanker unloading pad.
    parking(f,35.,-3.391,4,3.465,6.538)
    for x in [29.81,33.268,36.73,40.196]:
        curb(f,x,-6.317,1.936,.278,.029,BLACK,True)
    clippings(f,26.317,-3.057,2.476,6.035)
    f.ribbon([(17.33,-6.),(17.33,-.102),(24.126,-.102),(24.126,-6.)],.141,WHITE)
    # Air tap inset on the edge of the service slab.
    f.box(24.654,1.045,-5.681,.866,2.133,.766,RED,True,bev=.066)
    f.sign(24.65,1.596,-5.266,.76,.283,"PSI",PALE,BLACK)
    f.band([(24.111,1.389,-5.619),(23.868,.442,-5.622),(24.096,.217,-5.811),(24.184,1.265,-5.94)],.039,RUBBER,7,'furnish')

def freight(f):
    # Articulated vehicles are ~16 m long with an offset origin over
    # the fifth wheel. Account for the rear body in the parking boxes.
    f.prop("Tanker",-50.11,-13.21,PI/2)
    for z in [-16.327,-10.288,-4.26]:
        f.ribbon([(-64.5,z),(-28.5,z)],.153,WHITE)
    clippings(f,-30.047,-13.1,2.88,5.719,5)
    for z in [-13.,-7.03]:f.arrow(-60.231,z,PI/2,1.193)
    for z in [-16.65,-9.821]:
        f.box(-32.,.129,z,8.56,.273,.414,CEMENT,True,tier='join',bev=.049)
        for x in [-35.81,-32.114,-28.312]:bollard(f,x,.21,z,.97,c=RED)
    # Vent line, manifold, spill tray and protective backboard at the
    # dedicated tanker berth. The underground feed turns toward the pumps.
    f.box(-31.66,1.39,-12.591,2.649,3.034,4.16,SHEET,True)
    f.box(-31.66,3.052,-12.591,2.931,.287,4.483,RED)
    for i in range(3):
        x=-34.37-i*.688
        f.tube((x,-.011,-12.53),(x,.86,-12.53),.211,ZINC,10,'join')
        f.tube((x,.724,-12.53),(x,.964,-12.53),.244,[AMBER,RED,ROAD][i],10,'join')
        pipe(f,[(x,.351,-12.529),(x,.359,-13.563),(x,1.118,-13.563),(-32.789,1.118+i*.094,-13.56)],.097,ZINC)
        pipe(f,[(-31.91+i*.545,2.345,-12.375),(-31.91+i*.545,4.19,-12.375),(-31.91+i*.545,4.19,-12.046)],.114,IRON)
    f.at(-33.018,0,-12.29,PI/2).sign(0,2.092,0,2.967,.736,"ПРИЁМ   /   95",CHALK,BLACK)
    f.collision(-34.712,.427,-13.19,3.41,1.161,1.88)
    f.box(-52.,1.099,-17.521,25.111,.163,.239,IRON,tier='join')
    for x in np.linspace(-63,-41,6):f.box(x,.543,-17.526,.128,1.154,.121,ZINC,tier='join')
    f.sign(-48.,2.631,-19.163,12.884,1.384,"ТЯГАЧИ   /   СТОЯНКА",PALE,BLACK)

def advance(at,split):
    # Signed approaches refer to the first point of the taper rather
    # than the pump island. The curve contributes its full arc length.
    path=ROADS['bypass']
    p=np.asarray(at)
    i=int(np.argmin(np.sum((path-p)**2,axis=1)))
    along=unit(path[i+1]-path[i-1])
    start,end=sorted([i,split])
    run=np.linalg.norm(np.diff(path[start:end+1],axis=0),axis=1).sum()
    return round((run-np.sign(split-i)*np.dot(p-path[i],along))/10.)*10

def connection(yard,f):
    f.pad(-10.,-7.15,117.,25.66,2,.0,2.994)
    f.paving(-9.813,-7.12,115.195,24.821,DUSK,.024,2.081)
    # Retain the original tyre material and two slab seams under the
    # dispensers. New concrete continues beyond the old forecourt.
    f.ribbon([(0,-13.),(0,-7.642)],.16,WHITE)
    parking_lane=[(88.,-.61,19.),(69.,-.49,11.917),(55.,-.226,6.2),(46.,.0,4.),
                  (35.,.0,3.98),(24.,.0,3.921),(17.428,.0,3.298)]
    west=[(-39.,0.,.229),(-51.,.0,.198),(-57.,.041,.977),(-62.,.165,2.944),
          (-68.,.421,6.875),(-76.,.74,11.754),(-86.,.854,15.322)]
    for line in (west,parking_lane):
        haul(f,line,8.981,2,2.581,DUSK,.023)
    path=[*[(x,z) for x,y,z in parking_lane],(13.612,1.461),(11.786,-1.993),(11.691,-8.26),
          (10.33,-12.9),(7.22,-14.207),(4.,-13.35),(1.376,-10.93),(.244,-7.066),(0,0),(0,9.515)]
    # Fork at the outside limit of the passenger apron.
    unladen=[*path[:9],(10.764,-7.258),(9.428,-10.758),(5.171,-13.682),(-1.861,-13.368),
             (-10.163,-12.314),(-16.79,-7.377),(-22.978,-1.892),(-29.583,.024),
             *[(x,z) for x,y,z in west]]
    other=[*[(x,z) for x,y,z in reversed(west)],(-34.,.0),(-25.,.023),
           (-18.765,-4.786),(-12.423,-11.868),(-7.821,-13.687),(-3.216,-12.387),(-.236,-8.23),(.0,0.),(.0,9.612)]
    p=ROADS["bypass"]
    yard.path("Layby",[*p[425:429],*[f.plan(*u) for u in unladen],*p[449:452]],8.5)
    yard.path("FuelNorth",[*p[425:429],*[f.plan(*u) for u in path]],6.841)
    yard.path("FuelSouth",[*p[452:448:-1],*[f.plan(*u) for u in other]],6.841)
    for start in [parking_lane,west]:
        pts=np.array([(x,z) for x,y,z in start])
        normal=np.gradient(pts,axis=0)
        across=normal[:,[1,0]]*[1,-1]/np.linalg.norm(normal,axis=1)[:,None]
        for s in SIDES:f.ribbon(pts+across*s*3.956,.135,WHITE,.062)
    for x,z,a in [(55,6.,1.957),(27.,3.91,1.576),(11.62,-6.741,PI),(0,-9.957,0),(-61.,0.,-1.534)]:f.arrow(x,z,a,.889)
    f.track(unladen[4:-3])
    f.track(path[8:-2])
    f.ribbon([(-15.87,1.34),(-12.887,-1.343),(-10.731,-4.521),(-10.032,-8.14)],.164,LINE)
    f.ribbon([(7.793,-7.),(7.663,2.987),(11.039,6.525)],.207,LINE)
    for x in [-24.3,-9.224,9.09,26.542,43.27]:
        drain_z=5.288 if x<12 else 1.139
        grate(f,x,drain_z,2.099,.528)
    # Two independent approach boards; leave the central reservation open.
    for i,side,split in [(414,-1.,428),(464,1.,449)]:
        b=yard.route('exit'+str(i),'bypass',i)
        # Along the south slip the lamp at chainage +2.434 m used to
        # mask the face for the whole approach. Fit the panel and both
        # uprights upstream of it. Measure back to the taper from here.
        station=4.21 if i==464 else .0
        distance=advance(b.plan(.0,station),split)
        marker(b,18.439*side,station,PI if side<0 else 0.,
               "АЗС   /   95 + EV", f"СЪЕЗД    ·    {distance} м",8.99,2.334)
    # One crown crossed the advance plate for 50 m of the fast approach.
    yard.transplant('stump',1730.41,-57.19)
    # Pylon at the south fork, readable along both the lane and the road.
    for x,z,angle in [(48.08,-1.981,-PI*.5),(-69.877,-2.974,PI*.5)]:
        v=f.at(x,f.bed(x,z),z,angle)
        for k in [-.916,.916]:girder(v,k,0,-.741,8.134,.326,BLACK)
        v.box(0,6.437,0,3.51,4.191,.482,RED,True)
        v.sign(0,7.277,.296,3.443,2.117,"АЗС",CHALK,RED)
        v.sign(0,5.588,.296,3.446,1.239,"P   +   EV",CHALK,ROAD)
        v.box(0,8.558,0,3.562,.157,.593,HOT)
        v.at(a=PI).sign(0,6.496,.29,3.433,1.432,"ВЫЕЗД",CHALK,BLACK)
        v.box(0,.438,0,3.185,1.154,1.121,CEMENT,True,bev=.066)
    # Refuge kerb between the straight stream of trucks and the pumps.
    for j in [0,1]:
        g=f.at(-22.33+j*3.394,0,4.437)
        g.box(0,.439,.0,3.348,1.137,.556,CONCRETE,True,tier='join',bev=.094)
        g.box(0,.739,.0,3.267,.32,.604,STRIPE,tier="join")

def build(yard):
    f=yard.open('east',1824.,sample_bed(1824.,-288.),-288.,2.02)
    # The 26 individual trees on the two slabs and slip tapers only.
    for x,z in TREE_POCKETS:yard.transplant('stump',x,z)
    connection(yard,f)
    refuge(yard)
    hillside(f)
    freight(f)
    meet(f)
    f.roof(0,0,11.4,12.974,4.73)
    f.roof(29.966,-9.268,25.79,4.55,4.59)

TREE_POCKETS=[(1784.97, -221.89), (1791.51, -238.23), (1791.54, -228.83), (1792.38, -233.09), (1797.54,
        -245.68), (1803.61, -254.82), (1805.9, -257.05), (1807.88, -250.41), (1808.85,
        -243.79), (1812.27, -267.4), (1815.55, -267.61), (1817.89, -248.48), (1822.41,
        -269.92), (1829.46, -272.14), (1832.46, -298.96), (1838.97, -298.95), (1840.44,
        -291.32), (1844.8, -310.9), (1848.19, -300.28), (1849.87, -314.69), (1853.9, -331.13),
        (1855.92, -307.83), (1856.92, -341.16), (1860.57, -324.81), (1866.0, -337.17),
        (1870.2, -336.69)]


def refuge(yard):
    """Use one dry bay of the trumpet. Keep the next span (fork) free.
    The concrete box bottom runs at +6.1 to +6.4 m over the refuge.
    A two-way link bends through the middle between two pairs of piers.
    """
    f=yard.open('viaduct',1563.4,28.455,1375.808,-.582)
    yard.transplant('stump',1547.71,1358.94)
    lane=[(-56.,-.204,-41.51),(-44.,-.054,-38.88),(-34.,.057,-36.95),
          (-24.,.11,-33.95),(-15.,.189,-28.78),(-9.96,.233,-23.9),
          (-5.916,.196,-18.518),(-2.01,.094,-11.867),(-.58,.0,-6.315),
          (-.07,.0,.144),(.262,.0,6.496),(1.834,-.106,11.616),
          (6.14,-.207,16.817),(12.391,-.313,19.534),(18.981,-.381,19.29),
          (25.784,-.422,16.602),(34.567,-.437,12.493),(41.233,-.436,9.724)]
    f.pad(-.993,0,29.692,15.95,2,0.,2.78)
    haul(f,lane,8.534,2,2.1,DUSK,.017)
    pts=np.asarray(lane)[:,[0,2]]
    grad=np.gradient(pts,axis=0)
    right=grad[:,[1,0]]*[1,-1]/np.linalg.norm(grad,axis=1)[:,None]
    for s in SIDES:
        f.ribbon((pts+right*3.739*s)[1:8],.127,WHITE,.062)
        f.ribbon((pts+right*3.739*s)[11:-2],.127,WHITE,.062)
    line=ROADS['bypass']
    yard.path('Refuge',[*line[256:260],*[f.plan(*v) for v in pts],
                          *ROADS['fork'][25:21:-1]],8.122)
    f.paving(-.895,.011,30.119,15.124,'69665910',.032,1.71)
    f.roof(-.78,0,30.94,12.1,6.179)
    # Off-line short stay slots with back stops recessed from the columns.
    for s in SIDES:
        x=-11.14 if s<0 else 10.186
        parking(f,x,0.,3,3.535,6.586,PI*s*.5)
        for j in [-1,0,1]:
            f.box(x+2.803*s,.061,j*3.535,.32,.184,2.114,RUBBER,True,'join',bev=.032)
            for k in SIDES:f.box(x+2.798*s,.104,j*3.535+k*.63,.33,.109,.232,AMBER,tier='join')
        f.ribbon([(x-s*4.74,-4.88),(x-s*4.74,4.88)],.119,WHITE)
        for u in (-5.64,5.64):bollard(f,x+2.741*s,.0,u,.964)
        # Drain leaders run back to the existing shaft, then below the pad.
        px=-15.829 if s<0 else 14.074
        for sign in SIDES:
            z=sign*3.23
            pipe(f,[(px,-.174,z),(px,3.681,z),(px,4.174,z+sign*1.249),
                    (px,6.382,z+sign*1.249),(px,7.503,z+sign*2.519)],.135,IRON)
            for level in (.357,1.376,3.167):
                f.box(px+.211*s,level,z,.63,.094,.343,ZINC,tier='join')
            grate(f,px-.401*s,z,1.114,.857)
            f.box(px+.162*s,1.139,z-sign*.593,.168,1.952,.709,AMBER,tier='join')
        pipe(f,[(px,2.04,-1.682),(px,5.132,-1.682),(px-s*.49,5.655,.141),(x,5.655,.14)],.072,NICKEL)
        f.at(px,0,0,s*PI*.5).sign(0,3.269,.032,2.173,1.096,'P     03',PALE,ROAD)
        f.box(px+s*.292,3.27,0,.49,1.375,2.263,IRON,tier='join')
    for s in SIDES:
        g=f.at(-.458,0,0,PI if s<0 else .0)
        g.arrow(2.049,-7.981,.0,.76)
        g.box(0,5.696,3.015,25.86,.129,.19,IRON,tier='join')
        for x in [-12.5,-5.,0.,5.,12.5]:
            g.box(x,6.195,3.02,.087,1.,.139,IRON,tier='join')
        for x in [-9.675,-.63,9.341]:
            strip_light(g,x,5.442,3.021,3.936,HOT,.237)
            if x<0:g.lamp(x,5.19,3.031,2.4,8.89,HOT)
    f.box(0,4.734,0,7.018,1.224,.362,ROAD,True)
    for x in [-2.594,2.594]:f.box(x,5.755,0,.104,1.347,.151,ZINC,tier='join')
    f.sign(0,4.728,.198,6.937,1.151,"P    /    ↑   ШОССЕ",CHALK,ROAD)
    f.at(a=PI).sign(0,4.728,.198,6.937,1.151,"P    /    ↑   РАЗВЯЗКА",CHALK,ROAD)
    # Road crew call point on the east pier, inspection lighting breaker
    # and guarded escape above the concrete sump. Keep the west side spare.
    q=f.at(13.955,.0,1.108,PI*.5)
    q.box(0,1.3,0,.757,2.232,.373,'ab583507',True,'join',bev=.044)
    q.box(0,1.466,.2,.622,1.048,.09,IRON,tier='join')
    q.sign(0,1.916,.254,.64,.206,'SOS',PALE,RED)
    for k in range(5):q.box(.073,1.529-.051*k,.256,.273,.026,.014,INK,tier='furnish')
    pipe(q,[(-.415,1.71,.161),(-.415,1.21,.161),(-.217,1.21,.161)],.046,RUBBER)
    q.box(-.127,.629,-.371,.184,1.391,.516,IRON,tier='join')
    # A shallow taper keeps the existing road-posts outside the shoulder.
    marker(f,-13.351,-17.764,PI+.732,'P    ЭСТАКАДА','',5.04,1.88)
    marker(f,11.314,24.181,-1.382,'P    ЭСТАКАДА','',4.72,1.87)
