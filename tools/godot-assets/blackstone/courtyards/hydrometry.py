"""The original marsh-cut gauge. One service walk links the wet staff to
the recorder. A splayed dry-side entrance leaves the soft shoulders intact.
The gauge reads a real 5 mm cell, not a random water level animation.
"""
from parts import *

STORM='46676905'
PEACOCK='39646707'
PICKLE='54564808'
SALMON='c6563807'
OLD='69513e08'
WHITEWASH='c4c1a708'
TAR='3a3b3606'
WET='443d3208'
WARD='c1ba9c07'
FERRO='4d565202'

def piles(p):
    for x in [-1.451,1.466]:
        p.tube((x,-1.23,.0),(x,1.342,.0),.166,OLD,10)
        p.tube((x,-.781,.0),(x,.458,.0),.179,WET,10,'join')
        for h in (.402,1.026):
            p.tube((x,h,.0),(x,h+.107,.0),.192,FERRO,10,'join')
        p.box(x,1.281,0,.393,.151,.412,FIR,tier='join')
    p.box(.0,.994,.0,3.588,.224,.239,LARCH)
    for s in SIDES:
        p.span((s*1.396,-.203,.149),(-s*1.398,.872,.149),.119,.09,OLD,'join')
        bolt(p,s*1.458,.939,.267,.047)

LARCH='85674708'
def boardwalk(f):
    b=f.at(7.84,.0,-6.269)
    groups=[b.at(0.,0.,i*3.63) for i in range(-4,4)]
    piles(b.repeat('water_bent',groups))
    b.clear(0,-1.817,5.878,28.943)
    b.collision(0,.616,-1.817,3.464,1.432,26.317)
    for x in [-1.417,.0,1.417]:b.box(x,1.123,-1.82,.169,.185,26.527,OLD)
    for j in range(89):
        z=-14.886+j*.297
        b.box(0,1.262,z,3.718,.096,.288,dark(LARCH,.87+.044*(j*173%6)),tier='join')
        if j%2==0:
            for x in [-1.447,1.447]:
                b.box(x,1.315,z,.049,.008,.047,IRON,tier='bolt')
    # Long raised walk with open posts and tall side rails at the drops.
    rail(b,(1.632,1.296,-14.989),(1.632,1.296,-4.909),WHITEWASH,.071,1.61)
    rail(b,(-1.681,1.296,-10.872),(-1.681,1.296,10.471),WHITEWASH,.064,1.84)
    for x in (-1.691,1.628):b.box(x,1.358,-1.884,.091,.11,26.35,OLD,tier='join')
    for s in SIDES:
        z=-14.751 if s<0 else 10.926
        rail(b,(-1.628,1.304,z),(1.636,1.304,z),WARD)
        for x in [-1.664,1.662]:
            b.box(x,2.142,z,.117,1.756,.121,PEACOCK,tier='join')
            b.box(x,2.965,z,.127,.234,.141,SALMON,tier='join')
    # Stepped outlet into a real, damp pocket beside the boardwalk.
    # The cross pipe continues below the causeway to the western bank.
    z=-17.273
    f.tube((-10.357,-.105,z),(5.944,-.105,z),.38,SLATS,16,'join',False)
    q=f.at(6.08,.243,z,PI*.5)
    q.box(.0,.087,.0,2.177,1.243,.341,CEMENT,True,bev=.066)
    q.tube((.0,.047,.061),(.0,.047,.258),.436,IRON,22,'join')
    q.tube((.0,.047,.262),(.0,.047,.64),.436,FERRO,22,'join',False)
    q.tube((.0,.047,.262),(.0,.047,.63),.397,TAR,22,'join',False)
    q.tube((.0,.047,.611),(.0,.047,.689),.471,ZINC,22,'join',False,.411)
    for i in range(-3,4):
        h=math.sqrt(.174-i*i*.0115)
        q.box(i*.106,.054,.555,.025,h*2,.034,FERRO,tier='join')
    for s in SIDES:
        t=q.at(.98*s,.0,.151,-s*.247)
        t.box(0,.042,.402,.063,.657,1.087,CEMENT,tier='join')
        bolt(t,.0,.213,.974)
    # A small hand winch lifts the sample bottle. The chain reaches the
    # actual water-level stave, which has centimetre and decimetre ticks.
    h=f.at(5.615,.234,-19.749)
    h.tube((.0,-.496,.0),(.0,1.947,.0),.109,PICKLE,10)
    h.collision(0,.974,0,.264,2.199,.263)
    for t in (0.,PI*.5,PI):
        g=h.at(a=t)
        g.box(.0,.814,.123,.22,1.685,.038,WARD,tier='join')
        for j in range(33):
            w=.212 if j%2==0 else .109
            c=SALMON if (j//4)%2 else INK
            g.box((.211-w)*.5,j*.05,.145,w,.032,.011,c,tier='furnish')
        for j in range(4):g.box(-.127,j*.4+.201,.139,.032,.4,.021,INK if j%2 else SALMON,tier='join')
    h.tube((.0,1.683,0),(.0,1.989,0),.18,SALMON,10,'join')
    h.tube((.0,1.932,0),(.0,2.047,0),.185,HOT,10,'join')
    h.box(1.628,2.409,.0,.107,2.926,.116,IRON,tier='join')
    h.box(.828,3.843,0,1.923,.156,.136,IRON,tier='join')
    h.span((.772,3.79,.0),(1.62,3.087,.0),.087,.074,FERRO,'join')
    h.tube((1.327,2.317,-.147),(1.327,2.317,.147),.279,PEACOCK,14,'join')
    h.band([(1.13,2.28,0),(1.401,3.849,0),(.0,3.849,0),(.0,2.022,0)],.026,STRANDS)
    h.live("staff",.0,.0,.0)

def shelter(f):
    # Three-sided, raised observation booth with the meter facing the
    # road in both directions. The cable runs visibly back to the staff.
    g=f.at(7.938,1.309,-3.02,PI*.5)
    g.box(.0,1.656,-1.519,12.67,3.308,.159,PEACOCK)
    for j in range(4):
        x=j*4.06-6.089
        for z in (-1.592,1.562):
            g.box(x,1.727,z,.209,3.588,.203,LARCH)
            g.span((x,2.556,z),(x,3.341,.723*z),.173,.157,OLD,'join')
            g.box(x,.143,z,.242,.292,.28,IRON,tier='join')
        g.box(x,3.334,.0,.207,.167,3.62,LARCH)
        g.box(x,2.681,-1.71,.211,1.379,.134,PICKLE,tier='join')
    for s in SIDES:
        u=g.at(5.998*s,0.,.0,-s*PI*.5)
        u.box(.0,1.334,.016,3.052,2.536,.151,PEACOCK)
        u.box(.0,1.928,.109,2.842,1.168,.147,TAR)
        u.sign(.0,2.907,.096,3.064,.647,'У   РЕЙКИ',PALE,PEACOCK)
        u.live('depth',0.,1.974,.206)
        for x in (-1.334,1.334):
            u.box(x,1.974,.186,.078,.953,.053,WARD,tier='join')
        u.box(.0,2.554,.261,3.056,.087,.498,FERRO,tier='join')
        u.box(.0,.928,.127,2.896,.109,.149,WARD,tier='join')
        u.box(.0,.443,.136,2.873,.746,.091,LARCH,tier='join')
    g.collision(0,1.754,0,12.454,3.522,3.317)
    g.box(0,3.527,1.72,12.787,.516,.207,PEACOCK)
    g.sign(.0,3.537,1.85,7.261,.54,'ВОДОМЕРНЫЙ   ПОСТ',PALE,PEACOCK)
    for j in range(-15,16):
        g.box(.4*j,1.584,-1.632,.349,3.191,.086,OLD if j%5 else PICKLE,tier='join')
    r=g.at(.0,3.764,.0,tilt=pitch(-.108))
    r.box(0,0,0,13.42,.156,4.413,STORM)
    for x in np.linspace(-6.516,6.516,15):r.box(x,.114,0,.041,.096,4.415,IRON,tier='join')
    for z in (-2.152,2.151):r.box(.0,-.086,z,13.417,.312,.138,PICKLE)
    g.tube((-6.512,3.421,-2.31),(6.477,3.421,-2.31),.109,FERRO,10,'join')
    drain(g,-6.292,-2.59,-1.19,3.378)
    # An analogue stilling well and a local recording cabinet behind
    # angled safety glass. No decorative values on the equipment.
    g.tube((-3.741,-.09,.042),(-3.741,1.316,.042),.552,FERRO,16,'join')
    g.tube((-3.741,1.316,.042),(-3.741,1.38,.042),.612,ZINC,16,'join')
    g.box(-3.687,1.878,.03,1.204,1.082,.912,PEACOCK,tier='join',bev=.044)
    g.box(-3.687,1.901,.496,.989,.724,.045,GLASS)
    g.tube((-3.587,1.847,.419),(-3.587,1.847,.485),.222,'e0d5ae07',14,'join')
    g.box(2.222,.979,-.721,5.318,.116,1.12,WHITEWASH)
    for x in (.094,2.791,4.332):g.box(x,.433,-.749,.177,1.029,.938,LARCH,tier='join')
    for x in (.647,2.487,3.441):
        g.box(x,1.451,-.766,.737,.854,.547,'7b858002',tier='join',bev=.049)
        g.box(x,1.613,-.486,.514,.221,.047,TAR,tier='join')
    for x in (4.064,-3.742):strip_light(g,x,2.987,.0,2.631,HOT,.269)
    g.lamp(-1.231,2.878,.213,1.339,5.09,HOT)
    f.band([(7.146,2.963,-19.734),(7.146,1.044,-19.734),(7.146,1.044,-7.12),
            (7.146,1.34,-5.821)],.048,RUBBER)
    # Solar panels feed the recorder via a sealed gland on the eaves.
    for i in range(3):
        q=r.at(2.731*i+.166,.197,.0)
        q.box(.0,.0,0,2.584,.119,2.847,'38455407')
        for j in range(-5,6):q.box(.213*j,.063,0,.014,.017,2.79,FERRO,tier='furnish')
        for j in range(-4,5):q.box(.0,.071,.31*j,2.565,.021,.021,ZINC,tier='furnish')


def layback(f,yard):
    # This bank is dry in the original survey. Both turning lines stay
    # outside the marsh floor. Never raise the bed of the wet channel.
    floor=13.918-f.o[1]
    f.pad(-20.893,4.783,17.432,19.812,3,floor,4.335)
    road=[(-3.027,.958,-4.673),(-5.76,.963,-1.391),(-11.15,1.281,1.382),
          (-15.431,1.774,1.914),(-18.463,floor,2.114)]
    # A short apron runs from the free gap between two causeway posts.
    # Planks and the original culvert keep the raised road continuous.
    f.pad(-7.106,3.35,8.243,16.321,3,.98,2.377)
    for i in range(-4,5):
        d=i*.946
        q=f.at(0,0,d)
        q.paving(-5.672,2.003,6.835,.935,'78645017',.033,.782)
        q.paving(-3.396,2.003,.143,.896,'4e483617',.042)
    haul(f,road,6.934,3,3.424,'776e5c15',.019)
    haul(f,[(-16.722,floor,8.331),(-12.103,1.344,7.828),(-7.825,1.031,7.211),
            (-4.2,.976,7.944),(-2.885,.968,9.427)],6.469,3,3.383,'78695115',.017)
    # Fair the two tangents separately. Only the raised shoulders are
    # graded. The wet bed between them remains under the water solver.
    yard.fair([(1148.985,12.99,-1352.27),(1144.818,13.027,-1351.324),
               (1139.05,13.407,-1352.74),(1135.29,13.763,-1355.407),
               (1132.412,13.918,-1359.961)],5.85,1.712,curve=True)
    yard.fair([(1127.741,13.918,-1350.32),(1130.893,13.756,-1348.69),
               (1135.543,13.287,-1346.71),(1139.185,13.046,-1343.861),
               (1140.437,12.99,-1339.081)],5.318,1.867,curve=True)
    f.paving(-21.946,4.802,16.37,18.614,'77716415',.023)
    for s in SIDES:
        f.track([(-12.2,2.756+1.772*s),(-17.267,1.783+2.403*s),(-24.47,1.899+2.304*s),
                 (-26.125,2.183+2.167*s),(-26.184,7.67+2.011*s),(-21.687,8.22+2.093*s),
                 (-14.12,8.019+1.361*s)],1.586)
    q=f.at(-28.763,floor,3.954,-PI*.5)
    for s in SIDES:
        q.box(s*5.182,.259,0,6.687,.521,.31,OLD,True,bev=.066)
        q.box(s*5.182,.534,.0,6.728,.153,.42,LARCH)
        for x in [2.326,4.11,6.128,8.023]:
            q.box(x*s,.502,.0,.259,1.219,.582,PICKLE,True,bev=.029)
            q.box(x*s,.896,.0,.279,.124,.596,SUGAR,tier='join')
    q.box(0,1.183,.0,.116,2.437,.121,IRON,True)
    q.sign(0,2.014,.141,3.103,.69,'P   /   МЕРКА',PALE,PEACOCK)
    # A mooring ring and two backfilled retaining sills. This is the end
    # of the gravel, without a false through exit into the alder scrub.
    q.tube((0.,.019,.19),(0.,.349,.19),.252,IRON,12,'join')
    q.tube((0.,.297,.19),(0.,.394,.19),.327,PATINA,12,'join')
    route=ROADS['marsh-cut']
    path=[(.088,-9.843),(-2.677,-4.177),(-6.486,-.998),(-11.337,.951),
          (-16.387,.832),(-21.032,-.906),(-24.431,1.841),(-25.276,5.697),
          (-23.683,9.664),(-19.112,11.148),(-14.026,9.373),(-9.802,7.949),
          (-5.249,8.539),(-1.686,11.129),(.634,15.638)]
    yard.path('Basin',[*route[17:20],*[f.plan(x,z) for x,z in path],*route[23:26]],5.64)
    yard.path('Gauge',route[14:29],3.885)

SUGAR='d7c6a408'
PATINA='66564802'
def build(yard):
    f=yard.route('fen','marsh-cut',21)
    boardwalk(f)
    shelter(f)
    layback(f,yard)
