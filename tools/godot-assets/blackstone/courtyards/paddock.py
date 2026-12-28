"""One-way tyre lane on the old maintenance base, high judge at the hairpin."""
from parts import *

LIVERY='13867707'
PERSIMMON='e0643e07'
SHADE='243b4007'
SLATE='3e494f05'

def changer(f):
    # Bead breaker arm and four shoes visible on the turntable.
    f.box(0,.381,0,.78,.721,.824,LIVERY,tier='join',bev=.044)
    f.box(.226,.877,-.44,.196,1.88,.189,SHADE,tier='join')
    f.box(.187,1.72,-.09,.139,.237,.901,LIVERY,tier='join')
    f.tube((0,.73,0),(0,.816,0),.34,NICKEL,12,'furnish')
    for s in SIDES:
        f.box(.31*s,.846,0,.071,.122,.115,ZINC,tier="furnish")
        f.box(0,.846,.31*s,.113,.121,.07,ZINC,tier="furnish")
        f.box(.131*s,.096,.469,.118,.074,.271,RUBBER,tier='furnish')
    pipe(f,[(.19,1.133,.244),(.19,1.88,.244)],.033,ZINC,8)
    f.band([(.31,1.69,-.39),(.5,1.11,-.26),(.5,.597,.199),(.38,.263,.302)],.022,RUBBER,7,'bolt')

def toolbox(g):
    g.box(0,.57,0,1.882,1.034,.742,LIVERY,tier='join',bev=.05)
    g.box(0,1.105,0,2.065,.104,.83,BOARD,tier='join',bev=.027)
    for i in range(5):g.box(0,.324+i*.17,.391,1.731,.038,.071,ZINC,tier="furnish")
    for x in [-.806,.806]:
        for z in SIDES:g.tube((x-.063,.099,z*.277),(x+.062,.099,z*.277),.105,RUBBER,8,'furnish')
    g.box(.39,1.192,0,.76,.121,.405,SHADE,tier='furnish')
    for x in (.12,.23,.34,.461,.59,.72):
        g.tube((x,1.24,0),(x,1.317,0),.042,NICKEL,8,'bolt')

def tyrebank(g,n):
    g.box(0,1.283,-.569,n*.343+.229,2.46,.11,SLATE,tier='join')
    for x in [-.5,.5]:g.box(x*(n*.343+.082),1.236,0,.088,2.43,.957,OXIDE,tier='join')
    for j in range(2):
        for s in SIDES:g.box(0,j*1.117+.241,s*.255,n*.343,.144,.139,ZINC,tier='join')
        for k in range(n):
            x=(k-.5*(n-1))*.343
            radius=.374+.029*(1-j)
            g.tube((x-.151,.572+j*1.117,0),(x+.151,.572+j*1.117,0),radius,RUBBER,14,'join')
            if k in (0,n-1):g.tube((x-.174,.572+j*1.117,0),(x+.174,.572+j*1.117,0),.216,GREASE,12,'furnish')
            if k in (2,4):g.box(x,.61+j*1.117,radius+.005,.12,.064,.03,CREAM,tier='furnish')

def posts(f):
    for x in [-5.07,5.07]:
        for z in range(-9,10,6):
            girder(f,x,z,-.064,4.954,.308,SHADE)
            if x<0:continue
            f.box(x,.505,z,.637,1.068,.616,CEMENT,tier='join',bev=.065)
            f.box(x,.865,z,.665,.173,.641,PERSIMMON,tier='join')
    for z in range(-9,10,6):
        truss(f,z,-5.22,5.22,4.35,.848,NICKEL,8,.443)
    for side in SIDES:
        end=f.at(0,0,side*9.408,0 if side>0 else PI)
        end.box(0,4.615,-.132,10.88,1.262,.341,LIVERY)
        end.box(0,5.331,-.141,7.,.489,.232,SAWN,tier='join')
        door(end,0,.05,.024,8.15,3.651,SHADE,True)
        for k in SIDES:
            end.box(4.729*k,1.941,-.012,1.16,4.25,.422,CLINKER,True)
            end.box(4.235*k,2.188,.192,.194,4.427,.155,ZINC,tier="join")
            end.box(4.215*k,.717,.278,.241,1.492,.145,PERSIMMON,tier="join")
            bollard(end,4.419*k,0,.984,1.12,c=ZINC)
            drain(end,k*5.091,.275,.1,4.656)
        end.sign(0,4.734,.222,6.482,.742,"ПОСТ 04    /    ШИНЫ" if side<0 else "ВЫЕЗД   ·   04",PALE,SHADE)
        flood(end,-3.,5.214,.0,1.411)
        grate(end,0,.477,7.699,.416)
    ridge(f,0,0,11.01,19.255,4.941,.98,SLATE,.348,skylight=True)
    for s in SIDES:
        f.box(s*5.224,4.066,0,.343,1.679,18.733,LIVERY)
        for z in [-6.,0.,6.]:
            strip_light(f,s*2.35,4.586,z,2.537,COOL,.569)
        f.lamp(s*2.35,3.738,s*3.761,1.868,7.077,COOL)
    # Remove the old solid pit wall facing the bend. The original columns,
    # lower rail, overhead crane spur and old brick repair room remain.
    for z in [-6,0,6]:
        f.box(5.024,.215,z,.376,.546,5.566,CEMENT,True,tier='join',bev=.061)
        for h in [.624,.933]:f.box(5.066,h,z,.235,.162,5.793,ZINC,tier='join')
        f.collision(5.026,.568,z,.316,1.241,5.728)
    f.box(-5.189,1.475,0,.351,3.727,18.639,BRICK,True)
    base=f.at(-3.87,0,0,-PI*.5)
    base.collision(0,1.131,-.33,16.722,2.58,1.481)
    for z in [-5.862,.0,5.862]:
        base.box(z,2.66,-1.065,5.218,.782,.236,SHADE,tier='join')
        duct(base,z,2.67,-.89,4.793,.576,ZINC,6)
    toolbox(base.at(-3.381,0,-.284))
    changer(base.at(.0,0,-.222))
    tyrebank(base.at(4.651,.11,-.176),8)
    tyrebank(base.at(-6.326,.051,-.091),6)
    base.box(2.135,1.62,-.69,1.39,.966,.424,INK,tier='join',bev=.089)
    base.sign(2.135,1.677,-.45,1.25,.556,"PSI   /   °C",GLOW,INK)
    base.tube((1.246,.337,-.262),(2.872,.337,-.262),.339,PERSIMMON,12,'join')
    base.band([(1.181,.402,-.283),(.879,.894,-.416),(.864,2.343,-.594),(-1.,2.456,-.54),(-1.166,1.638,-.112),(-1.,.254,.035),(-.311,.123,-.218)],.036,AMBER,8,'furnish')
    base.live("motor",1.779,.603,-.262)
    pipe(f,[(-4.784,3.625,-9.494),(-4.784,3.625,8.991),(-4.79,1.044,8.991)],.087,CARMINE)
    for z in [-4.786,4.786]:
        for x in [-2.496,2.496]:
            f.ribbon([(x*.45,z),(x,z),(x,z*.61)],.185,WHITE)
    for x in SIDES:
        f.ribbon([(x*1.073,-5.808),(x*1.073,5.808)],.427,SCUFF,.052)
        for z in [-1.471,1.471]:f.paving(x, z, .62,.98,"645f5910",.041)
    f.arrow(0,-7.21,0,.71)
    f.arrow(0,7.21,0,.71)
    f.roof(0,0,10.32,19.,5.171)
    f.gate("tyres",0,0,5.224,10.)

def side_shed(f):
    # Narrow extension of original shop. Separate air-line corridor on
    # the north side and a sheltered team stand raised off the pit lane.
    g=f.at(-9.634,0,0)
    g.box(0,1.915,0,8.143,4.92,16.931,CLINKER,True)
    g.box(0,.341,0,8.271,.877,17.082,CEMENT)
    g.box(0,4.04,0,8.26,.356,17.178,SAWN)
    g.box(0,4.443,0,8.914,.286,17.683,SLATE)
    g.box(-1.385,4.854,2.247,3.153,.64,5.169,NICKEL)
    g.box(-1.385,5.21,2.247,3.346,.105,5.38,ZINC)
    for i in range(6):g.box(-1.385,5.28,.307+i*.757,2.97,.094,.391,SHADE,tier='join')
    for s in SIDES:
        side=g.at(0,0,8.53*s,PI if s<0 else 0)
        door(side,0,.0,0,5.576,3.348,OXIDE)
        side.sign(0,3.822,.122,2.86,.655,"БОКС  05" if s<0 else "СКЛАД",PALE,SHADE)
        for u in SIDES:side.box(3.553*u,1.872,.123,.36,4.716,.481,BRICK,tier='join')
        drain(side,3.44,.477,.12,4.412)
        flood(side,-.8,4.234,.07)
    wall=g.at(-4.152,0,0,PI*.5)
    for z in [-6.225,-1.591,2.137]:
        wall.box(z,2.253,.015,2.732,1.745,.165,IRON,tier="join")
        duct(wall,z,2.287,.138,2.37,1.374,ZINC,8)
    personnel(wall,6.357,.0,.115,LIVERY)
    for h in [3.495,3.732]:
        pipe(wall,[(-8.,h,.255),(3.1,h,.255),(4.,h,.91),(4.,-.2,.91)],.098,OXIDE)
    f.paving(-16.127,.0,4.369,18.41,"81756910")
    for k in [-7.,-4.9,1.92]:
        wall.box(k,.711,1.183,1.851,1.739,1.234,ZINC,True,bev=.066)
        duct(wall,k,.866,1.815,1.644,1.045,NICKEL,6)
    # Open judge deck, the clerestory is the sheltered portion.
    deck=f.at(5.26,0,0,-PI*.5)
    deck.box(0,1.31,1.44,13.42,.234,3.138,CEMENT,True)
    deck.box(0,1.807,3.104,13.58,.837,.149,LIVERY,True)
    deck.sign(0,1.821,3.247,6.32,.642,"04   /   ПИТ-ЛЕЙН",PALE,SHADE)
    for j in range(-6,7,3):
        deck.box(j,.63,2.887,.376,1.281,.357,SHADE,True)
        deck.span((j,2.452,.06),(j,3.845,3.264),.122,.185,ZINC,tier='join')
        deck.box(j,3.937,1.966,.118,.191,4.041,ZINC,tier="join")
    deck.collision(0,.614,1.566,13.111,1.461,2.877)
    deck.box(0,4.041,1.934,13.512,.134,4.134,LIVERY)
    rail(deck,(-6.631,1.408,3.018),(6.644,1.408,3.018),NICKEL)
    deck.box(0,1.928,.955,9.81,.119,.697,BOARD,tier="join")
    for x in [-4.,-2.,0.,2.,4.]:
        deck.box(x,1.688,.916,.151,.748,.25,SHADE,tier="furnish")
    for i in range(7):
        deck.box(-8.916+.296*i,.117+i*.093,1.626,.31,.23+i*.186,2.116,ZINC,True,'join')
    rail(deck,(-9.,.16,2.61),(-6.863,1.454,2.61),NICKEL)

def exit_turn(yard):
    # Judge's booth replaces the thin timekeeper on the outside of turn 107.
    # This sits against the actual track rail; do not make a false driveway.
    f=yard.route('judge','s-ribbon',107)
    for z in [-5.97,0.,5.97]:
        for x in [13.8,21.8]:girder(f,x,z,-.837,6.94 if z<0 and x<15 else 4.45,.228,SHADE)
        f.span((13.227,4.421,z),(22.54,4.87,z),.148,.237,ZINC,'join',True)
    g=f.at(17.67,0,0,PI*.5)
    g.box(0,4.519,0,12.746,.327,9.224,LIVERY)
    g.box(0,4.798,0,12.918,.219,9.321,ZINC)
    g.box(0,.68,0,12.33,2.81,7.589,CLINKER,True)
    watch(g.at(1.48,1.887,-.351),7.92,5.963,2.633,SHADE,.836)
    g.box(0,.737,3.812,11.794,1.335,.274,ZINC,tier="join")
    g.sign(0,.731,4.056,8.24,1.26,"←    ПИТ-ЛЕЙН   /    04",PALE,SHADE)
    g.box(-4.43,2.034,.096,3.866,.273,6.841,CEMENT)
    rail(g,(-5.97,2.164,3.273),(-2.358,2.164,3.273))
    rail(g,(-5.97,2.164,-3.273),(-5.97,2.164,3.273))
    g.box(-4.597,2.796,2.03,1.923,.181,.94,ZINC,tier="join")
    for x in [-5.25,-3.942]:g.box(x,2.482,2.03,.161,.722,.211,INK,tier='join')
    g.box(-4.597,3.212,1.82,.903,.627,.126,INK,tier='join')
    girder(f,-13.8,-6,-.978,6.94,.282,SHADE)
    for s in SIDES:
        f.span((s*13.8,4.812,-5.988),(s*12.207,5.928,-5.988),.166,.177,ZINC,tier="join")
    truss(f,-6.,-13.8,13.8,5.914,.097,ZINC,17,1.091)
    for s in SIDES:
        g=f.at(0,0,-6,PI if s<0 else 0)
        g.sign(0,6.509,s*.0+.207,6.33,1.5,"04   /   ПАДДОК",PALE,LIVERY)
        for x in [5.687,8.728]:
            g.box(x,5.732,.188,2.83,.721,.39,SHADE)
            for i in range(5):
                g.box(x-.93+i*.461,5.736,.429,.353,.437,.131,AMBER if i%2 else WIRE,tier='join')

def build(yard):
    yard.transplant('stump',-360.43,778.28)
    f=yard.open('pressure',-365.60,24.869,785.133,PI*.5+.048)
    f.pad(-4.6,.0,25.39,28.,2,0.,4.)
    f.paving(-4.528,0,24.798,27.331,PATCH,.019,2.16)
    posts(f)
    side_shed(f)
    base=yard.open("pitwalk",-365.6,24.869,785.133)
    # Off-line entrance after the S and exit in the direction of sector one.
    road=[[-276.,815.79],[-294.27,812.643],[-301.71,810.76],[-306.8,807.45],
          [-313.136,797.58],[-322.26,791.38],[-336.161,788.33],[-345.892,786.844],
          *[f.plan(0,z).tolist() for z in [-12.,0.,13.]],
          [-385.,784.19],[-391.63,785.42],[-397.212,788.62],[-403.8,796.55],[-410.62,800.61],
          [-421.56,802.116],[-433.015,802.37]]
    floor=np.array(road)-base.o[[0,2]]
    for section in [floor[3:9],floor[10:16]]:
        haul(base,[(x,min(.116,max(0.,base.bed(x,z))),z) for x,z in section],10.75,2,2.,'76756f10',.017)
        tangent=np.gradient(section,axis=0)
        norm=tangent[:,[1,0]]*[1,-1]/np.linalg.norm(tangent,axis=1)[:,None]
        for s in SIDES:base.ribbon(section+s*norm*3.528,.147,WHITE,.062)
        for i in [1,4]:base.arrow(*section[i],math.atan2(-tangent[i][0],tangent[i][1]),.849)
    for xx,zz,a,words in [(-314.332,786.,-1.037,"ПИТ   /   04    ↑"),(-402.,787.,2.068,"ВЫЕЗД    ↑")]:
        g=base.at(xx+365.6,base.bed(xx+365.6,zz-785.133),zz-785.133,a)
        for x in SIDES:girder(g,1.709*x,.0,-.289,2.181,.138,NICKEL)
        g.box(0,1.824,0,4.382,1.124,.142,SHADE,True)
        g.sign(.0,1.835,.136,4.354,1.067,words,PALE,LIVERY)
    yard.path("Pits",road,6.9)
    exit_turn(yard)
