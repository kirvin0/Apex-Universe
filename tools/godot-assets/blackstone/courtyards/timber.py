"""Lestsekh 2. A closed band mill under the old forest team checkpoint.

The front is the logging road itself. Sawn stock goes up the shallow fork
into the hidden cut. The old crawler sits in the layback behind the mill.
"""
from parts import *

LARCH='97694808'
CROSS='6b4d3508'
RED='883f2b07'
PAINT='364c4207'
LATH='99664a08'
PATINA='58423602'
MOSS='626d5b05'
BARK='52382708'
RINGS='c795600e'
SUGAR='d8bf9408'

def portals(f):
    for x in [-5.302,5.302,12.681]:
        b=5.173 if x<6 else 3.624
        wood=LARCH if x<6 else CROSS
        f.box(x,(b-1.159)*.5,.0,.414,b+1.482,.41,wood)
        f.box(x,.251,0,.487,2.68,.481,CEMENT,tier='join',bev=.032)
        for h in [1.209,1.342]:
            f.box(x,h,0,.508,.096,.502,RED if h<1.3 else SAWN,tier='join')
        for s in SIDES:
            f.box(x,1.616,s*.224,.353,.564,.038,PATINA,tier='join')
            f.box(x,b-.309,s*.226,.28,.747,.057,PATINA,tier='join')
            for h in [1.438,1.733,b-.514,b-.044]:
                f.at(x,h,s*.249,PI if s<0 else 0).tube((0,0,0),(0,0,.051),.041,ZINC,6,'bolt')
    # Queen posts and dropped tie across a clear truck lane.
    for s in SIDES:
        f.span((s*5.31,5.156,0),(s*5.31,5.156,.3),.279,.246,LARCH)
        f.span((s*5.873,5.309,0),(0.,7.594,.0),.306,.39,LARCH,caps=True)
        f.span((s*5.262,3.546,0),(s*3.747,5.325,0),.243,.246,FIR,caps=True)
        f.box(s*2.36,5.987,0,.189,1.358,.21,CROSS)
        f.span((s*2.304,6.527,0),(0.,5.272,0),.164,.198,FIR,tier='join')
        f.box(s*2.37,5.255,.0,.114,.558,.439,IRON,tier='join')
    f.box(.0,5.214,.0,11.754,.339,.349,LARCH)
    f.box(0.,6.367,0.,.228,2.138,.254,CROSS)
    f.span((5.32,5.042,0),(13.336,3.562,0),.28,.302,LARCH,caps=True)
    f.span((12.667,2.462,.0),(11.421,3.963,.0),.191,.191,CROSS,caps=True)
    f.box(.0,5.318,.213,.682,.506,.063,IRON,tier='join')
    for s in SIDES:bolt(f,s*.211,5.32,.248)

def hall(f):
    # The original 10.6 m loading gauge and road crown remain continuous.
    f.clear(3.21,0,20.,18.451)
    rack_pts=(-7.4,-3.7,0.,3.7,7.4)
    portals(f.repeat('queens',[f.at(0.,0.,z) for z in rack_pts]))
    for z in rack_pts:
        for x in [-5.302,5.302,12.681]:
            f.collision(x,2.073,z,.471,6.274,.475)
    for x in (-5.323,5.313,12.677):
        top=5.241 if x<6 else 3.783
        f.box(x,top-.051,0,.442,.361,16.913,CROSS)
        for s in SIDES:
            f.span((x,top-1.189,s*7.40),(x,top,s*5.837),.194,.229,LARCH,'join')
            f.span((x,top-1.189,s*3.75),(x,top,s*5.276),.194,.229,LARCH,'join')
    for s in SIDES:
        # Split-height ridge vent admits light from the yard side.
        v=f.at(3.041*s,6.624,0,tilt=roll(-s*.371))
        v.box(0,0,0,6.655,.147,17.42,MOSS)
        for z in np.linspace(-8.611,8.611,19):
            v.box(.0,.088,z,6.713,.071,.037,IRON,tier='join')
        for t in range(5):v.box(-2.976+t*1.527,-.169,.0,.154,.219,16.936,CROSS,tier='join')
        for t in SIDES:v.box(.0,-.074,t*8.677,6.835,.306,.138,LARCH,tier='join')
        q=f.at(0,0,8.293*s,PI if s<0 else .0)
        q.box(0.,5.743,.0,11.748,.535,.186,BOARD)
        for i in range(-13,14):
            z=i*.337
            h=1.469-.322*abs(z)
            if h<.052:continue
            q.box(z,5.938+h*.5,-.05,.311,h,.091,FIR if i%7 else CROSS,tier='join')
        q.box(.0,5.94,.04,8.747,1.327,.109,PAINT)
        q.sign(.0,5.92,.109,8.463,1.177,'ЛЕСОПИЛКА    2',SUGAR,PAINT)
        for x in [-4.3,4.3]:q.box(x,5.882,.131,.147,1.326,.188,LARCH,tier='join')
        q.tube((0,7.114,.091),(0,7.114,.224),.387,RED,16,'join')
        for j in range(5):
            q.box((j-2)*.091,7.108,.238,.052,.561-abs(j-2)*.147,.04,SUGAR,tier='join')
        q.tube((-5.842,5.412,-16.77),(-5.842,5.412,.396),.122,ZINC,10,'join')
        drain(q,-5.796,-.74,-.591,5.455)
    for i in range(10):f.box(.0,8.127,-8.024+1.768*i,.207,.097,1.757,IRON,tier='join')
    f.box(.0,7.798,.0,.532,.641,17.452,CROSS)
    for s in SIDES:
        f.box(.313*s,7.845,0,.14,.446,17.412,INK,tier='join')
        for j in range(3):f.box(.429*s,7.715+.147*j,0,.215,.062,17.412,NICKEL,tier='join')
        f.at(.421*s,8.203,0,tilt=roll(-s*.25)).box(.0,.0,0,.872,.14,17.768,REDROOF)
    shed=f.at(9.185,4.567,-.34,tilt=roll(-.183))
    shed.box(0,.038,0,8.591,.176,16.837,'79534505')
    for z in np.linspace(-8.346,8.346,19):
        shed.box(0.,.149,z,8.611,.073,.042,IRON,tier='join')
    shed.box(4.172,-.127,.0,.291,.312,16.837,CROSS)
    f.tube((13.427,3.688,-8.749),(13.427,3.688,8.063),.155,PATINA,10,'join')
    drain(f,13.418,-7.528,-.523,3.655)
    for x in [-4.733,4.733]:
        f.band([(x,4.86,-7.57),(x,4.753,-.37),(x,4.887,7.448)],.024,RUBBER)
    for z in (-5.54,1.95,5.57):
        f.box(0.,5.051,z,10.597,.146,.204,CROSS,tier='join')
        strip_light(f,-1.34,4.637,z,2.326,HOT,.269)
    f.lamp(.712,4.375,2.417,1.086,8.92,HOT)
    f.roof(.069,.0,10.562,16.691,6.813)
    f.roof(9.442,-.054,7.843,16.27,4.721)

def log_store(f):
    # Two lift bundles staggered, showing rough bark and end grain. Load
    # clips rest on raised hardwood sleepers, not inside the ground.
    rng=np.random.default_rng(23)
    for s in SIDES:
        g=f.at(-7.529,.219*s,4.348*s,PI if s<0 else .0)
        g.pad(.0,.0,3.411,8.046,-1,0.,1.66)
        g.collision(0,1.018,.0,2.991,2.673,7.917)
        for t in [-2.734,2.723]:
            g.box(.0,.065,t,3.018,.217,.301,CROSS)
            for x in [-1.501,1.501]:
                g.box(x,1.157,t,.151,2.434,.229,LARCH)
                g.span((x*1.293,-.128,t),(x,1.014,t),.094,.137,LARCH,'join')
        for j in range(5 if s>0 else 4):
            for i in range(6-j%2):
                r=.229+rng.uniform(-.021,.009)
                a=(i-2.5+.5*(j%2))*.478
                y=.415+j*.394
                length=7.712+rng.uniform(-.254,.306)
                q=g.at(a,y,rng.uniform(-.16,.128))
                q.tube((0,0,-length*.5),(0.,0.,length*.5),r,dark(BARK,rng.uniform(.77,1.4)),10,'join',False,r*.962)
                for side in SIDES:
                    ep=side*length*.5
                    q.tube((0,0,ep-side*.023),(0,0,ep+side*.011),r*(.969 if side>0 else .998),dark(RINGS,rng.uniform(.8,1.14)),10,'join')
                    if (i+j*3)%7==0:
                        q.box(.027,.0,ep+side*.017,.183,.091,.013,RED,tier='furnish')
        for j in (-3.19,3.173):
            g.box(.0,1.241,j,2.973,2.214,.094,PATINA,tier='join',skip='FB')


def bandmill(f):
    # A hand-fed band mill. Recessed flywheels share the far upright and
    # a continuous band passes through two guides past the carriage.
    q=f.at(8.435,0.,.07)
    q.pad(0,0,5.633,14.26,-1,-.002,2.127)
    q.box(.0,-.224,.0,5.291,.529,13.858,CEMENT,True)
    q.box(.0,.118,0,4.637,.159,13.376,BOARD,tier='join')
    for s in SIDES:
        q.box(s*1.35,.411,.0,.195,.512,13.12,PATINA)
        q.box(s*1.35,.71,.0,.161,.147,13.112,IRON,tier='join')
        for z in (-6.19,6.21):q.box(s*1.35,.893,z,.286,.731,.193,RED,tier='join')
    for z in np.linspace(-5.964,5.964,19):
        q.tube((-1.346,.58,z),(1.344,.58,z),.087,ZINC,8,'join')
    q.tube((0,1.116,-5.492),(0,1.116,1.311),.454,BARK,16,'join',False,.411)
    q.tube((0,1.116,-5.431),(0,1.116,-5.496),.435,RINGS,16,'join')
    q.box(.96,1.944,.004,.538,3.636,.614,PAINT)
    q.box(-.415,1.722,.0,.837,2.025,.258,'92827602',tier='join')
    q.box(-.416,2.013,.11,.808,1.373,.271,PAINT,tier='join')
    for y in [1.046,3.006]:
        q.box(.0,y,-.294,2.486,.348,.556,PAINT)
        q.tube((-.427,y,-.465),(-.427,y,-.064),.194,IRON,14,'join')
        q.tube((-.427,y,-.151),(-.427,y,.193),.699,PATINA,22,'join',False)
        q.tube((-.427,y,-.153),(-.427,y,.197),.624,RED,22,'join',False)
        for t in range(10):
            a=TAU*t/10.
            q.span((-.427,y,.0),(-.427+.658*cos(a),y+.658*sin(a),.0),.081,.067,RED,'join')
        q.tube((-.427,y,-.116),(-.427,y,.187),.167,NICKEL,12,'join')
        q.tube((-.427,y,.144),(-.427,y,.24),.108,PAINT,8,'join')
        for s in SIDES:bolt(q,-.427+.104*s,y,.191,.026)
    for x in (-1.132,.277):q.box(x,2.027,.023,.035,1.987,.109,NICKEL,tier='join')
    for y in (1.51,2.497):
        q.box(.587,y,.0,.771,.138,.271,RED,tier='join')
    q.box(.313,3.818,.003,2.731,.207,.627,RED,tier='join')
    q.collision(0,1.736,.0,3.2,3.834,1.24)
    q.collision(0,.633,.0,3.249,1.363,13.442)
    q.box(1.995,.806,-3.077,.658,1.31,1.682,PAINT,tier='join')
    q.tube((1.993,1.472,-3.731),(1.993,1.472,-2.346),.386,PAINT,12,'join')
    for j in range(8):
        q.tube((1.993,1.472,-3.631+.109*j),(1.993,1.472,-3.594+.109*j),.427,IRON,12,'furnish')
    pipe(q,[(1.963,.629,-3.127),(1.913,.619,0),(1.134,.749,0)],.159,PATINA)
    # Offcut transfer. The fretted weather screen only encloses the
    # cutter's side, leaving a clear line around the truck lane.
    for i in range(-27,28):
        z=i*.232
        if -2.<z<2.:continue
        y=.57+.032*((i*73)%4)
        q.box(4.022,1.964+y*.5,z,.127,3.514-y,.213,FIR if i%7 else LARCH,tier='join')
    for y in [1.134,3.14]:
        q.box(4.079,y,.0,.258,.242,14.81,CROSS)
    q.collision(4.082,1.893,.0,.238,3.284,14.815)
    for i in range(9):
        x=-.419+(i%3)*.338;y=.824+i//3*.159
        q.box(x,y,3.726,.308,.151,4.432-i*.051,SAWN,tier='join')
    for z in (2.07,5.182):q.box(-.079,1.036,z,1.102,.596,.067,IRON,skip='FB',tier='join')
    # A defunct, belt-driven machine stays silent. The truck lane is
    # widened only at the two loading faces and retains existing soil.
    q.box(-2.51,.608,-4.726,.146,.871,2.64,FIR)
    q.at(-2.578,.602,-4.726,PI*.5).sign(0,0,.053,2.671,.633,'ПОДАЧА    →',SUGAR,PAINT)
    for z in [-5.934,-3.544]:q.box(-2.534,.78,z,.173,1.537,.162,RED,tier='join')

def crawler(f):
    # Abandoned tracked skidder in the layback. The blade faces the road
    # and the drum faces the cut. The drive chains run over five bogies.
    f.collision(0,1.227,-.336,3.028,3.103,4.961)
    f.collision(0,.423,2.318,3.552,1.064,.633)
    for s in SIDES:
        x=1.199*s
        q=f.at(x,0,0)
        q.box(.0,.666,-.401,.429,.576,3.993,PATINA,bev=.11)
        q.box(.0,1.442,-.487,.825,.167,4.767,'7f4e3207',bev=.076)
        for z in np.linspace(-2.361,1.548,5):
            r=.568 if abs(z+.4)>1.8 else .372
            y=r+.106
            q.tube((-.24,y,z),(.24,y,z),r,RUBBER,12,'join')
            q.tube((.207*s,y,z),(.264*s,y,z),r*.881,PATINA,14,'join')
            q.tube((.246*s,y,z),(.329*s,y,z),r*.449,NICKEL,10,'join')
            q.tube((.31*s,y,z),(.392*s,y,z),r*.267,RED,8,'join')
        # Tangent runs and circular returns. Keep the chain grouped.
        for y in (.072,1.267):
            q.box(.0,y,-.407,.634,.106,3.937,PATINA,tier='join')
            for z in np.linspace(-2.18,1.521,16):
                q.box(0,y+.073*(1 if y>.8 else -1),z,.693,.084,.114,IRON,tier='furnish')
        for az in SIDES:
            for j in range(9):
                a=(j+.5)*PI/9.
                q.at(0,.669+.591*cos(a),-.407+az*(1.953+.591*sin(a)),tilt=pitch(a*az)).box(
                    .0,.0,.0,.668,.143,.228,PATINA,tier='join')
        q.box(s*.341,.867,-1.052,.101,.243,2.93,RED,tier='join')
        q.span((s*.4,.839,-.872),(s*.405,.634,2.177),.19,.233,PATINA,'join')
        q.span((s*.008,1.569,.041),(s*.14,.894,2.189),.139,.143,RED,'join')
    f.box(.0,1.166,-.163,1.819,.626,3.613,PATINA)
    f.box(.0,1.739,.926,1.542,1.282,2.038,'9b4b2907',bev=.153)
    f.box(.0,2.422,.867,1.577,.109,2.116,RED,tier='join',bev=.096)
    f.box(.0,1.796,1.981,1.236,.852,.099,INK,tier='join')
    duct(f,.0,1.798,2.043,1.182,.794,IRON,11)
    f.tube((.45,2.351,1.335),(.45,3.599,1.335),.084,IRON,10,'join')
    f.tube((.45,2.588,1.335),(.45,3.155,1.335),.173,PATINA,12,'join')
    f.tube((.45,3.613,1.335),(.45,3.73,1.335),.133,PATINA,10,'join',True,.047)
    # Ground-set, curled blade with wear bar and cheek plates.
    for j in range(6):
        a=(j-2.5)*.212
        f.at(0,.678+a,.233*a*a+2.331,tilt=pitch(a*.63)).box(0,0,0,3.548,.232,.119,'85462d07',tier='join')
    f.box(0,.156,2.454,3.654,.194,.134,NICKEL,tier='join')
    for j in range(-5,6):bolt(f,j*.309,.155,2.519,.029)
    for u in SIDES:
        f.box(u*1.787,.721,2.291,.087,1.292,.298,PATINA,tier='join')
        f.tube((u*.663,2.263,1.828),(u*.663,2.263,2.08),.15,IRON,12,'join')
        f.tube((u*.663,2.263,2.081),(u*.663,2.263,2.111),.108,'ac9a7007',12,'join')
        for z in (-2.021,-.233):
            f.box(.773*u,2.432,z,.105,2.332,.115,PATINA,tier='join')
        f.box(.778*u,1.935,-1.142,.092,.936,1.861,RED,tier='join')
        f.box(.798*u,2.923,-1.143,.047,.992,1.562,GLASS)
        f.box(.882*u,2.918,-1.603,.078,.796,.111,IRON,tier='join')
        f.box(.788*u,1.948,-2.559,.27,1.08,.881,PATINA,tier='join')
    f.box(0,3.577,-1.126,1.988,.188,2.293,'65574905',bev=.14)
    f.box(.0,2.923,-.255,1.489,.958,.041,GLASS)
    f.box(.0,2.087,-.241,1.417,.639,.106,RED)
    f.box(0,1.949,-1.899,1.595,.94,.361,RED)
    f.box(.0,1.916,-1.157,.648,.196,.676,RUBBER,tier='join')
    f.box(.0,2.281,-1.457,.626,.682,.112,RUBBER,tier='join')
    f.tube((-.687,1.831,-2.604),(.688,1.831,-2.604),.398,STRANDS,16,'join')
    f.tube((-.711,1.831,-2.604),(.704,1.831,-2.604),.187,RED,10,'join')
    f.at(.0,2.914,-2.023,PI).box(.0,.0,.0,1.419,1.09,.042,GLASS)
    for i in range(-3,4):f.box(i*.211,2.907,-2.082,.041,1.041,.051,IRON,tier='join')


def mulch(f):
    # Small splinters transported by tyres fan out near the machine.
    # Place grain in the projected mesh so it follows the logging camber.
    rng=np.random.default_rng(568)
    for x,z,w,d in [(4.479,-2.337,.931,6.12),(4.311,5.487,1.091,2.211),
                    (-4.951,-8.234,1.646,3.717),(11.41,9.931,1.433,1.915)]:
        f.ribbon([(x+.129*s,z+d*s) for s in (-.6,.6)],w,'b1906118',.046)
        for i in range(63):
            r=rng.uniform(-1.712,1.712)
            q=f.at(x+rng.normal()*.57*w,0.,z+rng.uniform(-1.,1.)*d*.792,r)
            q.paving(0,0,rng.uniform(.028,.062),rng.uniform(.087,.281),
                     str(rng.choice(['ab866411','c6a06611','8c5a3911','65453411'])),.0481+rng.uniform(.0,.012))
    # Faint marks appear well before the timber frame is visible.
    f.ribbon([(-3.672,-38.716),(-.332,-27.756),(.162,-18.632),(1.603,-9.421)],.61,SCUFF,.039)
    f.track([(-4.026,-39.62),(-2.324,-29.132),(-.87,-19.23),(-.081,-7.51),(.77,3.644),
             (2.326,10.368),(8.319,15.842),(17.96,15.51)],2.158)
    f.track([(-1.21,-25.23),(-.46,-18.656),(.17,-3.447),(-.391,12.282),(-1.19,24.45)],1.964)
    # Offcut racks frame the mouth of the second, narrower route.
    q=f.at(15.814,.111,5.79,.084)
    q.pad(0,0,3.57,5.337,-1,0.,2.671)
    q.collision(0,.841,.0,2.847,1.996,4.741)
    for j in range(11):
        y=.182+j*.156
        for i in range(7):
            q.box((i-3)*.361,y,rng.uniform(-.118,.11),.349,.15,rng.uniform(4.538,4.824),
                  dark(SAWN,rng.uniform(.807,1.061)),tier='join')
    for s in SIDES:
        q.box(0,.057,s*1.433,2.738,.147,.194,LARCH)
        q.box(0,.957,s*1.433,2.543,1.731,.093,IRON,tier='join',skip='FB')
    q.box(.0,.942,2.517,2.719,1.009,.193,LARCH)
    q.sign(.0,.942,2.627,2.592,.802,'02    /    БРУС',PAINT,SUGAR)

# The clearing follows a very small widening on the old loader side.
# Outside the work pad only single stems crossing the wheel corridor go.
TRAIL=[(.513,.28,5.),(2.627,.594,11.632),(6.853,.83,15.853),
       (11.52,.974,18.336),(18.38,1.071,19.918),(24.621,1.388,23.055),
       (29.241,1.721,27.792),(32.671,2.013,33.011),(33.79,2.246,36.73)]

def build(yard):
    f=yard.route('grove','logging',23)
    hall(f)
    log_store(f)
    bandmill(f)
    mulch(f)
    # The compacted fork is bounded by the saw and the surviving firs.
    # No new gate across either forest route. Preserve the running line.
    f.pad(18.771,17.988,18.282,13.994,3,None,3.713)
    f.pad(22.116,5.991,5.481,6.127,3,.071,2.13)
    f.pad(5.196,13.43,6.383,9.183,3,None)
    f.pad(12.224,10.82,5.113,5.113,3,None)
    haul(f,TRAIL[1:-1],6.798,3,3.29,None,.028)
    # The compacted fork and the log road share a crown at the split.
    # At the opposite end the old logging road bends back up the bank.
    yard.fair([(-51.68,58.067,-578.58),(-48.81,58.568,-588.16),
               (-47.25,58.827,-593.2),(-45.87,59.15,-597.71),
               (-43.,59.745,-607.28)],5.88,3.148)
    yard.fair([(-69.,59.474,-607.51),(-72.16,59.771,-613.332),
               (-74.031,60.138,-619.295),(-73.685,60.383,-623.36),
               (-67.09,60.89,-630.3),(-59.91,61.44,-637.3)],6.336,2.83)
    yard.fair([(-54.72,59.284,-602.065),(-58.94,59.33,-605.528),
               (-63.352,59.354,-607.067),(-65.81,59.388,-607.271),
               (-67.827,59.375,-606.604),(-69.698,59.269,-605.159),
               (-70.65,59.018,-601.681),(-69.83,58.723,-598.139),
               (-67.486,58.617,-595.862),(-61.33,58.705,-594.5),
               (-55.965,58.842,-594.027)],4.528,1.96,curve=True)
    # The logging road and equipment loop cross on a common sloped apron.
    # Feather this last so neither route owns a raised lip across the other.
    yard.fair([(-65.805,58.987,-600.482),(-66.873,59.229,-603.783),
               (-69.218,59.666,-611.022),(-71.038,60.034,-616.653)],6.051,3.424)
    # Carry the fall down the outer tyre line of the low-speed hairpin.
    yard.fair([(-72.197,59.459,-606.547),(-71.264,59.208,-603.267),
               (-70.584,58.994,-600.878),(-69.603,58.708,-597.43),
               (-68.758,58.594,-594.463)],4.342,2.088,curve=True)
    # A flush water bar takes hillside runoff across the log road at
    # the upper fork. Only this short culvert is hard. Both approaches
    # retain the soft loam and wheel furrows of the original forest.
    at=Form(f.zone,np.array([-36.39,61.64,-636.49]),yaw(.171))
    at.pad(0,0,6.31,5.51,2,None,1.21)
    yard.fair([(-38.107,60.842,-626.577),(-37.361,61.205,-630.892),
               (-36.704,61.592,-634.71),(-36.39,61.65,-636.49),
               (-36.103,61.706,-638.33),(-35.563,62.074,-642.021),
               (-35.117,62.331,-645.905)],6.31,1.478,curve=True)
    for k in (-1,1):
        for j in range(3):
            at.paving((j-1)*2.099,k*1.516,2.081,2.475,
                      '90827110' if (j+k)%3 else '9c8b7510',.024,.667)
        at.paving(0,k*2.813,6.322,.126,'66594511',.042)
        at.paving(k*3.097,.0,.117,5.438,'d6c28a11',.046)
        at.paving(k*3.492,.0,.855,.472,'4c413516',.018,.289)
        at.ribbon([(1.077*k,-3.44),(.941*k,.0),(.959*k,3.54)],.285,TRACK,.051)
    at.paving(0,0,6.388,.538,'29292911',.032,.412)
    for j in range(-19,20):
        at.paving(j*.161,0,.077,.486,'847e7311',.049)
    for z in (-.232,0.,.232):at.paving(0,z,6.393,.047,'77736311',.053,.505)
    f.track([(24.632,22.731),(26.461,19.841),(25.329,14.666),(20.479,12.837),
             (13.611,15.326),(10.928,18.086)],2.021)
    crawler(f.at(22.116,.091,5.991,.207))
    # Two pre-existing fallen trees lay crosswise under the bed of
    # the fork. The ecological mesh and all five hulls retire together.
    yard.cut("trunk",-58.94,-600.85,3.8,6.426)
    yard.cut("trunk",-65.401,-596.518,3.244,6.243)
    for x,z in CLEARING:yard.transplant('stump',x,z)
    log=ROADS['logging']; trail=ROADS['hidden-cut']
    yard.path('Timber',log[17:30])
    through=[*log[18:24],*[f.plan(x,z) for x,y,z in TRAIL],
                          *trail[-6:-3]]
    loop=[(.271,8.421),(3.622,16.219),(9.371,21.747),(14.316,23.986),
          *[(19.127+6.01*cos(a),18.21+6.007*sin(a)) for a in np.linspace(PI*.5,-PI*.5,9)],
          (13.661,12.626),(8.341,13.667),(4.202,12.438),(.873,7.728)]
    # Follow the outer tyres round the end of the landing. The rectangular
    # machine bay used to leave a strip of grass across the curved entries.
    # Same gravel as the turning pad, no hard floor above the live ruts.
    for leg in (loop[1:6],loop[11:16]):
        points=np.asarray(leg)
        for start,end in zip(points,points[1:]):
            x,z=.5*(start+end)
            dx,dz=end-start
            f.at(x,0,z,math.atan2(-dx,dz)).pad(0,0,5.63,math.hypot(dx,dz)+1.55,3,None)
    turn=[*log[20:24],*[f.plan(*p) for p in loop],*log[23:19:-1]]
    yard.path('TimberCut',through,7.093)
    yard.path('Skidder',turn,6.35)
    # The loaded vehicles share one rolled track past the sawmill and
    # their tyre paths overlap at the sorting fork. Only the mobile cap
    # is compacted. Keep the existing damp film, material and soft verges.
    spurs=[[*log[17:30],(-35.75,-640.53)],turn[2:-2],through[2:]]
    yard.data['rolling']=[dict(lines=[[roundv(p) for p in line] for line in spurs],
                               width=4.46,verge=2.18,passes=10,gravel=74,loam=21)]

CLEARING=[(-63.57, -609.6), (-60.64, -607.73), (-73.51, -598.16), (-73.07, -592.09), (-70.42, -590.48), (-70.37, -597.06), (-70.33,
        -607.22), (-67.42, -601.24), (-67.31, -585.92), (-66.04, -593.32), (-65.04, -575.69),
        (-64.99, -602.47), (-64.19, -588.31), (-62.57, -581.18), (-62.17, -596.34), (-59.23,
        -590.14), (-58.36, -597.5), (-56.54, -602.1)]
