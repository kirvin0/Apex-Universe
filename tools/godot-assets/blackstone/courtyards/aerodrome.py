"""03, the two-ended air maintenance shed and the old cargo court.

Keep the taxiway centre clear, also of detached parked traffic. The curved
timber lattice follows the rise of the original shed. The thinner arches
admit light along the workbench, the projecting tracks carry the outer leaves.
"""
from parts import *

PRIMER = '35596907'
ALLOY = '85959702'
AZURE = '23729107'
IVORY = 'ded4bd05'
ALERT = 'df612e07'
WOOD = 'bb895708'

def ribs(f):
    def arch(x):
        return 6.42+4.41*(1.-(x/12.3)**2)
    xs=np.linspace(-12.28,12.28,29)
    for i,(l,r) in enumerate(zip(xs[:-1],xs[1:])):
        p=np.array([l,arch(l),0.])
        q=np.array([r,arch(r),0.])
        u=unit(q-p)
        normal=np.cross(Z,u)
        bit=f.at(*((p+q)*.5),tilt=np.array([u,normal,Z]))
        width=np.linalg.norm(q-p)
        if i not in (6,7,20,21):
            bit.box(0,0,0,width+.008,.181,26.24,ALLOY if i in (0,27) else TIN,skip='LR' if 0<i<27 else '')
        else:
            bit.face([(-width/2,0,13.12),(width/2,0,13.12),(width/2,0,-13.12),(-width/2,0,-13.12)],OPAL)
            if i in (6,20):
                for z in range(-13,14,2):bit.box(width*.5,-.032,z,width*2.08,.12,.105,PRIMER,tier='join')
        if not i%2:
            bit.box(.32,-.161,0,.139,.161,25.8,BOARD,tier='join')
        if i in (0,6,7,8,14,20,21,22,27):
            bit.box(-width*.5,.087,0,.112,.12,26.27,ZINC,tier='join')
        for side in SIDES:
            # Close both ends down to the actual door frame. Truss behind.
            z=side*12.586
            f.face([(l,5.91,z),(r,5.91,z),(r,arch(r),z),(l,arch(l),z)],IVORY if i%7 else SHEET)
            bit.box(0,0,z+side*.519,width+.012,.346,.161,PALE)
            if i%2==0:
                f.box(l,(arch(l)+5.91)/2,z+side*.09,.114,arch(l)-5.91,.132,PRIMER,tier='join')
    r=f.repeat("lattice",[f.at(0,0,z) for z in range(-12,13,4)])
    r.box(0,6.08,0,24.074,.34,.283,SAWN)
    for s in SIDES:
        r.box(0,6.035,.172*s,23.86,.19,.076,BOARD,tier='join')
        for j in range(9):
            x0,x1=s*11.9*j/9,s*11.9*(j+1)/9
            p=np.array([x0,arch(x0)-.328,0.])
            q=np.array([x1,arch(x1)-.328,0.])
            r.span(p,q,.261,.243,WOOD)
            for k in SIDES:
                r.span((x0,6.12,k*.063),[x1,q[1],k*.063] if k>0 else [x0,p[1],k*.063],.103,.144,BOARD,'join')
                if k<0:r.span((x1,6.12,-.06),[x0,p[1],-.06],.085,.137,SAWN,'join')
            if j%2==1:
                r.box(x0,6.17,0,.34,.526,.371,PRIMER,tier="join")
                bolt(r,x0,6.08,.2,.056)
    # Continuous fire main, bus ducts, hanging task lights above both lines.
    for s in SIDES:
        for x,c in [(4.17,PRIMER),(8.64,CARMINE)]:
            f.tube((x*s,5.832,-12.1),(x*s,5.832,12.13),.082,c,10,"join")
        for z in [-10,-6,-2,2,6,10]:
            f.box(s*5.26,5.87,z,.118,.123,4.14,ZINC,tier='join')
            strip_light(f,s*5.26,5.775,z,2.77,COOL,.215)
        f.lamp(s*4.76,5.14,3*s,2.22,10.,COOL)

def slide(g):
    # +Z faces outside. Four telescoping doors in open pockets, high and
    # low guide rollers and a double rack. The aperture is 15.8 m wide.
    g.box(0,5.715,0,32.28,.523,.416,PRIMER)
    for y in [5.49,5.94]:g.box(0,y,.27,32.17,.085,.29,NICKEL,tier='join')
    for s in SIDES:
        x=15.67*s
        girder(g,x,.0,-.339,5.615,.307,PRIMER)
        g.span((x,4.18,-.34),(s*12.,5.8,-1.03),.181,.239,ZINC,tier='join',caps=True)
        for j in range(2):
            x=(10.17+.836*j)*s
            z=.18-j*.303
            g.box(x,2.75,z,4.46,5.13,.207,IVORY if j else SHEET,tier='shell')
            g.box(x,1.312,z+.113,4.47,.66,.061,ALERT)
            for u in (-2.21,2.21):g.box(x+u,.5*5.47,z,.125,5.32,.305,PRIMER,tier='join')
            for k in (0,1,2):g.box(x,.253+k*2.47,z,.0+4.47,.15,.281,ALLOY,tier='join')
            for a in [-1,1]:
                g.box(x+a*1.893,5.365,z,.456,.291,.275,WIRE,tier='furnish')
                g.tube((x+a*1.893,5.427,z),(x+a*1.893,5.427,z+.212),.127,ZINC,12,'furnish')
            g.box(x-s*2.253,2.72,z,.124,5.167,.25,RUBBER,tier='join')
            if j==0:
                g.collision(x+s*.43,2.68,z-.13,5.364,5.4,.527)
                g.box(x-s*1.807,1.323,z+.179,.21,.76,.14,ZINC,tier='furnish',bev=.044)
        for u in (-1,1):
            g.ribbon([(7.796*s,u*.089),(15.65*s,u*.089)],.07,NICKEL[:6]+'11',.042)
            bollard(g,s*8.288,.0,u*1.186,.94,c=ALERT)
        g.box(s*14.37,5.71,.31,1.316,.522,.56,ALERT,tier='join',bev=.044)
        duct(g,s*14.58,5.749,.609,.67,.263,ALLOY,5)
        g.box(s*12.38,4.02,-.789,.62,.939,.371,IRON,tier='furnish')
    g.sign(0,7.648,-.154,11.44,1.64,"03    /    ТЕХНИЧЕСКИЙ АНГАР",PALE,PRIMER)
    for x in [-4.3,4.3]:flood(g,x,8.666,-.05,1.24)

def engine(g):
    # Air-cooled seven-cylinder trainer spare on a locking cradle.
    g.box(0,.271,0,1.625,.197,1.592,PRIMER,tier='join',bev=.047)
    for x in [-.587,.587]:
        for z in [-.584,.584]:
            g.tube((x-.095,.105,z),(x+.095,.105,z),.135,RUBBER,10,'furnish')
        g.box(x,.829,-.367,.114,1.171,.16,ALERT,tier='join')
        g.span((x,.34,.57),(x,1.254,-.36),.086,.096,ALERT,'furnish')
    g.tube((0,1.32,-.496),(0,1.32,.353),.347,IRON,14,'join')
    g.tube((0,1.32,.322),(0,1.32,.514),.318,ZINC,16,'furnish',r2=.18)
    g.tube((0,1.32,.476),(0,1.32,.737),.114,ALLOY,12,'furnish')
    for j in range(7):
        a=g.at(0,1.32,0,tilt=roll(TAU*j/7))
        a.tube((0,.26,0),(0,.75,0),.166,IRON,8,'join')
        a.box(0,.76,0,.337,.248,.433,NICKEL,tier='furnish',bev=.058)
        a.tube((0,.35,.167),(0,.7,.167),.028,AMBER,6,'furnish')
        for y in [.42,.507,.594]:a.tube((0,y,0),(0,y+.038,0),.191,ZINC,8,'bolt')
        a.band([(.178,.74,0),(.268,.616,-.262),(.179,.48,-.396)],.061,OXIDE,6,'furnish')

def shed(yard):
    f=yard.route('belfast','taxiway',100)
    f.roof(0,0,23.94,25.79,9.33)
    f.pad(0,0,26.07,36.16,2,0.,4.)
    f.paving(0,0,25.51,33.16,'98958b10',.024,2.45)
    f.gate("start",.83,-5.7,7.72,10.)
    ribs(f)
    for s in SIDES:
        slide(f.at(0,0,s*12.816,PI if s<0 else 0))
        side=f.at(12.12*s,0,0,-PI*.5*s)
        side.box(0,1.2,0,24.98,3.54,.291,CEMENT,True)
        side.box(0,5.577,0,24.98,1.572,.272,IVORY)
        side.box(0,.481,.156,24.97,.91,.099,PRIMER)
        for k in range(-12,13,4):
            girder(f,s*11.9,k,-.378,6.32,.421,PRIMER)
            if k!=12:
                shopfront(side,k+2,.013,2.953,3.868,1.855,3,ALLOY)
                side.box(k+2,1.822,.15,3.809,2.174,.096,SHEET,tier="join")
            side.box(k,4.,.089,.188,4.6,.416,PRIMER,tier="join")
        for z in [-10.641,10.641]:
            drain(side,z,.442,.1,6.37)
            grate(side,z,.88,1.264,.632)
        side.box(0,6.195,.272,25.33,.291,.28,ALLOY)
        duct(side,-7.051,2.166,.315,2.236,1.024)
        side.ribbon([(-12.062,-3.83),(12.066,-3.83)],.129,LINE)
        for j in range(11):side.ribbon([(-10.8+j*2,-3.11),(-10.431+j*2,-3.761)],.121,WHITE)
        # Recessed ground equipment at the edge, off the through lane.
        wall=f.at(s*10.15,0,0,PI*s/2.)
        wall.collision(0,1.,0,18.42,2.17,2.208)
        wall.box(0,.149,-.341,18.72,.34,2.583,CEMENT,tier='join')
        for n in [-6.,5.61]:
            rack(wall.at(n,.31,-.74),3.12,.816,2.24,3,PRIMER)
            wall.box(n,.654,.222,3.166,.706,1.064,ALERT if n*s>0 else AZURE,tier="join")
            for j in range(3):wall.box(n,.52+j*.171,.765,3.057,.042,.063,ALLOY,tier="furnish")
            wall.box(n,1.04,.245,3.236,.116,1.146,ZINC,tier='join')
        if s>0:
            engine(wall.at(0,.32,0))
            wheel(wall,2.35,.96,0,.651,.521)
        else:
            wall.box(0,1.426,-.259,5.09,2.226,1.493,PRIMER,tier='join')
            duct(wall,-.83,1.76,.573,2.452,1.226,ALLOY)
            wall.sign(1.626,1.885,.534,1.46,.508,"28 V",PALE,AZURE)
            wall.live("motor",0,1.49,.42)
            pipe(wall,[(-2.,2.46,.252),(-2.,2.822,.251),(-2.732,2.83,-.5),(-2.732,4.,-.737)],.082,ALLOY)
    # Hold before the sequential starter and leave the parallel side
    # clear for a through driver. Lamps can be read from low cockpits.
    rear=f.at(.83,0,9.758,PI)
    rear.box(0,5.63,0,3.957,.17,.28,PRIMER,tier='join')
    for x in (-1.25,1.25):rear.box(x,5.199,0,.096,1.71,.111,ZINC,tier='join')
    rear.box(0,4.626,0,3.94,.979,.339,INK,bev=.067)
    for x in (-.96,0,.96):
        rear.tube((x,4.657,.133),(x,4.657,.267),.356,RUBBER,14,'join')
    rear.live('tree',0,4.657,.298)
    for s in SIDES:
        side=f.at(8.723*s,0,10.688,PI)
        side.box(0,2.788,0,.895,2.792,.271,INK,tier='join',bev=.069)
        side.box(0,1.278,-.258,.157,2.866,.625,NICKEL,tier='join')
        for h in (1.922,2.788,3.654):
            side.tube((0,h,.093),(0,h,.269),.344,RUBBER,12,'join')
        side.live('post',0,2.788,.307)
    rear.sign(4.446,5.13,0,4.39,.848,"0 — 100 — 0",PALE,AZURE)
    rear.box(4.446,5.59,-.116,4.61,.894,.133,PRIMER,tier='join')
    f.ribbon([(-2.988,-10.7),(-2.988,-.691),(4.684,-.691),(4.684,-10.7)],.177,LINE)
    for x in [-2.888,4.586]:f.ribbon([(x,-10.658),(x+(-1 if x>0 else 1)*1.78,-10.658)],.22,WHITE)
    f.arrow(.83,4.964,0,1.04)
    f.track([(.806,-10.),(.867,3.),(.564,16.528),(1.144,37.544)])
    for side in SIDES:
        for d in (50,100,150,200,250,300):
            # Flush disabled-taxiway distance bars, not roadside obstacles.
            a=side*5.33+.838
            f.ribbon([(a,d-5.73),(a+side*2.062,d-5.73)],.19,WHITE,.046)
            for i in range(d//50):
                f.ribbon([(a+side*i*.323,d-6.121),(a+side*i*.323,d-6.851)],.157,LINE,.047)
    yard.path("Taxi",[f.plan(.83,z) for z in [-65,-34,-16,0,17,50,100,150,205,273,310]],8.)

def departures(yard):
    # Keep the existing octagonal flared shaft and cab: the operations
    # rooms belong here, in the blind angle at the foot of the riser.
    f=yard.open('frequency',596.1481,22.0,761.3191)
    f.pad(3,3,28,27,2,0.)
    f.ribbon([(0,-16.),(8,-16.),(10.47,-14.41),(14.,-10.),(17.92,-9.)],.141,WHITE)
    watch(f.at(10.614,0,1.4,-PI*.5),9.37,7.236,4.27,PRIMER)
    f.box(10.5,4.645,1.669,4.56,1.263,6.304,IVORY)
    for z in [-.612,1.62,3.588]:duct(f.at(12.81,0,z,-PI*.5),0,4.853,.0,1.441,.81)
    personnel(f,-3.478,.0,6.865,PRIMER)
    f.sign(1.47,2.,6.908,4.37,.82,"УПРАВЛЕНИЕ",PALE,PRIMER)
    f.box(0,3.787,8.17,12.784,.236,3.371,ALLOY)
    for x in [-5.884,5.884]:
        girder(f,x,9.41,-.09,3.729,.214,PRIMER)
        drain(f,x+.27,9.44,.05,3.89)
    strip_light(f,-2.14,3.67,8.121)
    f.paving(0,12.12,12.4,6.63,PAVING)
    for i in range(-2,3):f.ribbon([(i*1.94,11.06),(i*1.94+.9,13.07)],.298,WHITE)
    i=f.at(0,0,-6.924,PI)
    i.sign(0,2.38,.05,9.34,1.437,"СЕКТОР    /    03    →",PALE,AZURE)
    duct(i,-2.74,.877,.167,4.058,1.)
    # Ground cooling and exterior cable trays terminate in the last riser.
    for y in (5.714,9.15,13.04,16.76,20.36,24.38):
        f.box(-5.306,y,2.07,1.944,.119,2.32,ALLOY,tier='join')
    for z in [1.32,1.971,2.62]:
        pipe(f,[(-6.962,1.477,z),(-7.474,1.477,z),(-7.467,4.861,z),(-6.,5.578,z),(-6.,25.86,z),(-3.15,28.,z)],.136,ZINC)
    f.box(-7.334,1.585,2.,1.24,3.679,3.61,IVORY,True)
    duct(f.at(-8.001,0,1.997,PI/2),0,1.976,0,2.859,2.061)
    for a in range(8):
        t=f.at(a=a*PI*.25)
        t.box(0,39.041,9.247,.461,.431,.461,IRON)
        t.tube((0,39.23,9.247),(0,39.6,9.247),.153,'fb4b2204',8)
        m=t.at(4.,0,0)
        if a%2:
            m.tube((0,41.,0),(0,46.+a*.22,0),.087,ZINC,8)
            m.tube((0,45.71+a*.22,0),(0,46.111+a*.22,0),.094,ALERT,8)
    # Radio feeders under the gallery and trussed stainless braces.
    t=f.repeat("outriggers",[f.at(a=i*PI/4) for i in range(8)])
    t.span((4.91,28.91,0),(8.123,32.98,0),.249,.243,PRIMER,'join',True)
    for x,z in [(7.88,3.175),(7.13,-2.275)]:t.box(x,34.071,z,.072,1.612,.07,ZINC,tier='join')

def dolly(f):
    # Standard clipped-side unit load device on a four-wheel apron tug cart.
    f.box(0,.554,0,1.895,.167,1.764,PRIMER,tier="join")
    for s in SIDES:
        f.box(0,.519,s*.883,1.864,.111,.063,AMBER,tier='join')
        for d in SIDES:
            f.tube((s*.621,.211,d*.6),(s*.976,.211,d*.6),.201,RUBBER,10,'join')
            f.tube((s*.967,.211,d*.6),(s*.994,.211,d*.6),.093,ALLOY,8,'furnish')
            f.box(s*.683,.412,d*.6,.134,.213,.143,NICKEL,tier='join')
        f.span((s*.584,.534,.817),(0,.386,1.364),.074,.095,ALLOY,'furnish',True)
    f.box(-.255,1.42,0,1.263,1.555,1.616,ZINC,tier='join')
    f.box(.625,1.68,0,.546,1.018,1.616,ALLOY,tier='join')
    f.span((.335,.672,0),(.884,1.18,0),1.616,.091,ALLOY,'join',True)
    for s in SIDES:
        f.face([(.34,.693,s*.784),(.879,1.188,s*.784),(.877,1.244,s*.784),(.328,1.22,s*.784)],ALLOY,tier='join')
        for x in [-.81,.281]:
            f.box(x,1.422,s*.832,.052,1.574,.052,IRON,tier='furnish')
        f.box(-.265,1.4,.849*s,.976,1.353,.04,AZURE,tier='join')
        f.box(.597,1.84,.828*s,.412,.322,.03,CREAM,tier='furnish')

def cargo(yard):
    f=yard.open("transit",674.,22.,828.,-1.9023)
    f.pad(1.527,.0,45.,54.,2,0.,4.)
    f.roof(0,0,12.49,28.,6.69)
    f.paving(1.4,0,43.89,51.431,PAVING,.019,3.3)
    # Two distinct sheds flank the secure hall. Truck docking to west,
    # lower airside cart transfer doors below a projecting clerestory.
    for x in [-19.44,-6.,6.,20.88]:
        for z in [-11.66,-6.,0.,6.,11.66]:
            girder(f,x,z,-.11,6.941,.334,PRIMER)
    for s in SIDES:
        x=13.413 if s>0 else -12.715
        w=15.04 if s>0 else 13.591
        g=f.at(x,0,0)
        g.box(0,1.99,0,w,5.328,23.741,IVORY if s<0 else SHEET,True)
        g.box(0,6.,0,w,2.819,23.879,IVORY)
        g.box(0,6.983,0,w+.34,.614,24.21,AZURE)
        g.box(0,.345,0,w+.111,1.391,23.899,CEMENT)
        g.box(0,7.36,0,w+.118,.116,23.764,ALLOY)
        for z in [-8.,-3.,2.,7.]:
            g.box(0,7.419,z,w-.027,.119,.086,ZINC,tier="join")
        g.box(0,7.94,-4.238,5.866,1.03,4.91,TIN)
        pipe(g,[(0,7.41,.7),(0,7.855,.7),(0,7.855,-1.778)],.281,ALLOY)
        for v in [-1,1]:
            end=g.at(0,0,v*11.981,0 if v==1 else PI)
            # South wing insulated delivery doors / opposite wing conveyors.
            for j in [-1,1]:
                door(end,j*3.,.0 if v>0 else 1.025,.027,4.181,4.32 if v>0 else 3.49,PRIMER if s>0 else AZURE)
                end.sign(j*3.,5.413,.134,2.382,.669,("ULD   " if v>0 else "А    ")+("3" if s>0 else "2")+str(2+j),PALE,PRIMER)
                if v<0:
                    for m in (-1,1):end.box(j*3.+m*1.896,.731,.312,.264,.786,.615,RUBBER,True,'join',bev=.046)
                    end.box(j*3.,1.,.307,3.62,.147,.557,NICKEL,tier='join')
                bollard(end,j*5.58,0,.711,1.25,c=ALERT)
                end.ribbon([(j*5.46,1.171),(j*5.46,10.223)],.099,WHITE)
            drain(end,0,.245,.1,7.4)
            end.box(0,5.952,1.366,w+.341,.279,3.386,ZINC)
            for bx in [-5.38,0,5.38]:end.span((bx,4.89,.216),(bx,5.941,3.),.136,.16,PRIMER,'join',True)
            strip_light(end,-2.,5.699,1.79,2.647)
        wall=g.at(s*(w/2+.065),0,0,-PI/2*s)
        personnel(wall,-3.8,0,.029,PRIMER)
        wall.box(.0,4.391,.074,22.93,2.123,.192,PRIMER)
        for z in [-8.85,-3.,3.,8.86]:
            duct(wall,z,4.44,.193,4.915,1.718,ALLOY)
        for z in [-10.226,10.227]:drain(wall,z,.391,.13,7.497)
        for z in [-8.81,2.66,9.76]:
            wall.box(z,1.484,.402,4.484,3.349,1.01,AZURE,True)
            grate(wall,z,1.416,3.721,.651)
            duct(wall,z,1.886,.953,3.824,1.963,ALLOY)
        inside=f.at(s*5.758,0,0,s*PI*.5)
        for a in [-8.714,3.355]:personnel(inside,a,0,.016,PRIMER)
        for a in [-4.3,8.347]:
            inside.box(a,2.35,.17,4.1,2.96,.28,IRON,tier='join')
            duct(inside,a,2.38,.334,3.867,2.64,ALLOY)
        inside.box(0,1.057,.087,23.368,.196,.275,AMBER,tier='join')
        # Open, glazed dispatch bridge.
        bridge=f.at(0,0,5.51*s,0 if s==1 else PI)
        bridge.box(0,7.61,0,14.618,1.412,.327,PRIMER)
        shopfront(bridge,0,.0,8.37,14.602,1.893,8,ZINC)
        bridge.sign(0,7.546,.209,7.78,1.11,"ПЕРРОН   /    A" if s<0 else "ВЫЕЗД    /    ЗАВОД",PALE,AZURE)
        desk(bridge,-3.731,7.647,-1.578)
        bridge.box(0,10.482,0,15.137,.342,.933,ALLOY)
        bridge.box(0,5.743,6.389,12.069,.64,.341,PRIMER)
        bridge.sign(0,5.748,6.596,5.62,.57,"03   ·   РАЗГОН    ↑" if s<0 else "ГРУЗОВОЙ ДВОР    ↑",PALE,PRIMER)
        grate(bridge,0,9.9,10.472,.429)
        strip_light(bridge,0,6.609,1.186,2.818)
        bridge.lamp(0,6.242,1.182,1.768,8.556)
        bridge.box(7.23,8.736,-5.51,.224,3.353,11.274,IVORY)
        f.ribbon([(s*4.74,-20.),(s*4.74,20.)],.149,WHITE)
    for z in [-10.,0.,10.]:
        truss(f,z,-6.,6.,5.99,.181,PRIMER,8,.409)
    f.box(0,6.93,0,12.19,.281,24.032,NICKEL)
    f.box(0,10.691,0,15.437,.151,11.951,TIN)
    f.box(0,8.941,0,.186,3.518,11.234,CEMENT,tier='join')
    f.box(0,7.208,0,14.963,.493,11.113,SILL)
    f.box(-13.,7.86,7.,6.92,.454,.287,ALLOY,tier="join")
    # Rail and back sill hold the cargo side at cart height.
    rackline=f.repeat('carts',[f.at(-16.+3.*i,.0,15.59) for i in range(4)])
    dolly(rackline)
    for i in range(4):f.collision(-16.+3*i,1.095,15.59,1.92,2.169,1.825)
    f.track([(0,-21.04),(-.178,-2.47),(.138,7.4),(.666,18.75)])
    # Exit points use the original coordinates of Grids and Threshold.
    # Painted bends on the sealed ramp, no signs or gates on a live road.
    a=yard.open("apron",674.,22.,828.)
    path=np.array([[623.,738.],[624.,752.6],[629.21,774.],[630.,802.5],[630.,824.],[633.6,833.14],[639.32,836.53],[646.81,837.15],*[
        f.plan(0,z).tolist() for z in (-19,0,19)], [704.,818.52],[715.1,819.],[723.46,821.91],[731.34,828.23],[757.,852.],[806.,897.],[848.,932.],[864.,943.],[880.,949.],[886.74,950.28],[899.25,971.5],[913.,997.],[931.16,1029.48]])
    v=path-a.o[[0,2]]
    # The road and the west hardstand originally stopped three metres
    # apart. Set the tie-in square to the actual heading of the entrance.
    # A two-bay strip of eight cast slabs carries both wheel paths across
    # that strip at the existing level, retaining both soft shoulders.
    tie=a.at(-49.94,0.,-76.81,-.117)
    tie.pad(0.,0.,12.12,11.97,2,None,1.)
    tie.paving(0.,0.,12.,11.80,'89877f10',.024,1.161)
    for z in (-5.883,5.883):
        tie.paving(0.,z,12.,.049,'3b3d3811',.034)
    for s in SIDES:
        tie.paving(s*5.869,0.,.243,11.784,'756e6211',.028)
    tie.track([(-.107,-5.89),(-.142,-.101),(.179,5.89)],1.879)
    # Pavers stop at the west apron. Across the intervening grass it
    # really is a surfaced 12.36 m strip, including the shoulder.
    haul(a,[(x,min(.138,max(.0,a.bed(x,z)*.56)),z) for x,z in v[10:21]],
         12.36,2,3.8,'8f908710',.024)
    for section in (v[1:9],v[10:21]):
        u=np.gradient(section,axis=0)
        normal=u[:,[1,0]]*[1,-1]/np.linalg.norm(u,axis=1)[:,None]
        for s in SIDES:
            a.ribbon(section+normal*4.679*s,.135,WHITE,.046)
        a.ribbon(section,.172,LINE,.047)
        for i in range(1,len(section)-1,3):
            a.arrow(*(section[i]+normal[i]*2.071),math.atan2(-u[i][0],u[i][1]),.863)
    for x,z,angle,caption in [(612.,754.,PI,"03  /  РАЗГОН    →"),(641.,818.,2.83,"←   ГРУЗЫ"),(727.,833.,1.681,"03    ↑")]:
        marker=a.at(x-674.,a.bed(x-674.,z-828.),z-828.,angle)
        for t in [-2.,2.]:girder(marker,t,0,-.17,2.598,.158,ALLOY)
        marker.box(0,2.334,0,5.337,1.464,.243,PRIMER,True)
        marker.sign(0,2.355,.166,5.246,1.328,caption,PALE,AZURE)
    yard.path("Cargo",list(path),7.88)

def build(yard):
    departures(yard)
    cargo(yard)
    shed(yard)
