"""Re-cut the two original shore sheds. Their guest/repair addresses,
service side and outer collision walls still belong to the shore registry.
Everything is hung from those walls, including the shrouds on the mast."""
from marina import *

KEEL='20505b07'
BALTIC='69857608'
WASH='e1d3af08'
WEB='b7955f0d'
ROLLED='cabfa20d'
SHELTER='8c584108'
SALT='8b968b08'
CHALK='d6d3bd08'

def shell(f):
    # Both original hard envelopes measure 11.82 x 8.65, including the
    # rear elevation. Old 3.48 x 1.22 stoop retained as a slatted landing.
    f.clear(0,0,13.4,11.31)
    f.box(0,-.394,.0,11.85,1.386,8.65,'85807101')
    f.box(0,.271,0,11.971,.202,8.742,BITUMEN)
    f.box(0,.346,0,11.763,.184,8.567,CEDAR)
    f.box(0,-.106,4.896,3.407,.881,1.128,BITUMEN)
    for i in range(7):
        f.box(0,.358-i*.045,4.381+.17*i,3.475,.181,.151,MUTE if i in (0,5) else CEDAR,tier='join')
    f.paving(.0,5.861,3.946,1.366,SOIL,.032,.8)
    for s in SIDES:
        f.box(1.598*s,.72,5.414,.134,1.381,.133,SUN,tier='join')
        f.span((s*1.598,1.388,5.451),(s*1.598,1.578,4.324),.118,.114,OLD,'join',True)
        f.box(s*1.598,1.403,5.411,.151,.057,.161,SPAR,tier='furnish')
        for z in SIDES:
            f.box(s*5.854,2.088,z*4.242,.234,3.771,.241,MUTE)
            f.box(s*5.856,.496,z*4.249,.246,.321,.25,STRAP,tier='join')
    personnel(f,0,.409,4.288,KEEL)
    # Shade cast onto the door, on the same pair of trussed knees.
    for s in SIDES:
        f.span((s*1.526,2.382,4.323),(s*1.526,3.144,5.253),.134,.114,OLD,'join',True)
        f.box(s*1.526,3.149,4.837,.154,.144,1.153,OLD,tier='join')
    f.at(0,3.325,4.984,tilt=pitch(.133)).box(0,0,0,3.628,.134,1.635,TIN)
    f.box(0,3.19,5.771,3.631,.117,.127,FROST,tier='join')
    strip_light(f,0,3.114,4.643,.954,HOT,.204)
    for z in (-3.15,-.174,2.611):
        f.box(0,3.401,z,11.679,.273,.157,OLD,tier='join')
    f.lamp(0,3.172,4.984,.739,4.826,HOT)

def bay(f,x,z,w,sash,base,sill=1.293,panes=4):
    f.box(x,sill*.5+.164,z,w,sill-.314,.176,base)
    height=2.981-sill
    shopfront(f,x,z,sill,w,height,panes,sash)
    f.box(x,3.252,z,w,.555,.244,base)
    for s in SIDES:f.box(x+s*w*.5,1.928,z+.081,.121,3.222,.133,sash,tier='join')

def rack_of_sails(f):
    # Long cloth rolls, narrow blank templates and thread creels.
    f.box(0,.549,0,6.536,.186,1.016,DRAIN_WOOD,tier='join')
    for s in SIDES:
        f.box(2.94*s,1.829,0,.147,3.239,1.,OLD,tier='join')
    for j in range(4):
        y=.644+j*.648
        f.box(.0,y,.0,6.186,.071,.982,SAWN,tier='furnish')
        for i,col in enumerate((FROST,ROLLED,WEB,CERULEAN)[j:j+1]+(SALT,)):
            a=1.316*(1-i*2)
            f.tube((a-1.11,y+.234,.21),(a+1.11,y+.234,.21),.192,col,10,'furnish')
            for k in SIDES:
                x=a+.689*k
                f.tube((x-.069,y+.234,.21),(x+.069,y+.234,.21),.197,STRANDS,10,'bolt',False)

DRAIN_WOOD='60544208'

def loft(f):
    shell(f)
    # North light runs across the cutting bench. The tall roof continues
    # behind it over the stacked cloth. Model the inside of the monitor.
    for s in SIDES:
        bay(f,s*3.458,4.218,4.73,WASH,SHELTER)
        f.box(s*.979,1.932,4.218,.277,3.187,.185,MUTE)
        p=f.at(5.812*s,0.,0,-s*PI*.5)
        bay(p,.0,.0,5.578,WASH,SHELTER,1.114,5)
        for t in SIDES:
            p.box(t*3.541,1.953,.0,1.527,3.171,.177,SHELTER)
        # Z+ low skirt, Z- higher roof, north-facing glazed riser.
        # Side cheek boards follow the same cross-section as the cladding.
        for a,b,h1,h2 in [(-4.307,.347,3.497,5.797),(.347,4.307,4.672,3.497)]:
            p.face([(a*s,3.434,-.072),(b*s,3.434,-.072),(b*s,h2,-.072),(a*s,h1,-.072)],SHELTER)
            p.span((a*s,h1-.074,.073),(b*s,h2-.074,.073),.134,.164,WASH,'join',True)
        for x in (-5.146,-1.615,1.615,5.146):
            f.box(x,1.948,4.385*s,.114,3.135,.121,OLD,tier='join')
    f.box(0,1.941,4.182,2.186,3.16,.13,SHELTER)
    for z1,z2,v1,v2 in [(-4.919,.621,3.206,5.939),(.341,4.883,4.669,3.329)]:
        length=math.hypot(z2-z1,v2-v1)
        p=f.at(.0,(v2+v1)*.5,(z1+z2)*.5,tilt=pitch(math.atan2(v1-v2,z2-z1)))
        p.box(0,0,0,12.873,.164,length,'596f6805')
        for i in range(-9,10):p.box(.686*i,.103,.0,.059,.069,length,NICKEL,tier='join')
        for i in [-6,-3,0,3,6]:p.box(i,-.147,.0,.151,.184,length,OLD,tier='join')
    for s in SIDES:
        f.box(0,3.25,4.877*s,12.981,.239,.181,WASH)
    shopfront(f,0,.351,4.671,11.754,1.126,12,WASH)
    for x in (-4.906,-.541,4.731):
        f.box(x,3.114,.221,.159,5.372,.192,OLD)
    p=f.at(0,0,-4.24,PI)
    p.box(.0,1.978,0,11.742,3.197,.168,SHELTER)
    p.sign(-2.919,2.712,.171,4.216,.749,'ПАРУСНАЯ',FROST,KEEL)
    p.sign(-2.919,2.048,.178,4.216,.477,'МАСТЕРСКАЯ • 02',FROST,NAVY)
    duct(p,4.543,2.625,.064,1.197,1.149,SPAR)
    drain(p,5.312,0.,.04,3.304,.622)
    # Sail off the water, hung by its luff for inspection. Three edges are
    # tied to the same horizontal rail. Short battens bow with the fabric.
    p.box(1.827,3.064,.196,3.532,.129,.251,MUTE,tier='join')
    for j in range(10):
        def sweep(i,a):
            return (.265+(.16+.277*i)*a,2.916-.245*i,.318+.103*sin(a*PI)+.066*cos(i*.81))
        for k in range(7):
            a=k/7
            b=(k+1)/7
            p.face([sweep(j,a),sweep(j,b),sweep(j+1,b),sweep(j+1,a)],OCHRE if j in (5,6) else ROLLED,tier='join')
        if j in (0,2,7,9):
            pt=sweep(j,1.)
            p.tube(pt,(pt[0],3.02,.216),.016,STRANDS,6,'furnish',False)
    p=f.at(2.944,.436,2.574,.179)
    p.box(.0,.777,.0,4.993,.139,1.983,'97734908',tier='join')
    for s in SIDES:p.box(1.956*s,.396,.0,.148,.759,1.827,OLD,tier='join')
    p.tube((-1.833,1.005,-.55),(1.834,1.005,-.55),.171,SUN,12,'furnish')
    p.box(0,.881,.28,3.587,.085,1.124,ROLLED,tier='furnish')
    rack_of_sails(f.at(-2.499,.066,-2.841))
    f.sign(0,3.673,5.823,3.728,.693,'ПАРУСНАЯ',FROST,KEEL)
    for s in SIDES:f.box(1.593*s,3.487,5.708,.088,.662,.069,IRON,tier='join')
    strip_light(f,2.852,3.211,2.92,2.612,HOT,.631)
    f.lamp(1.114,3.132,1.882,.93,6.38,HOT)

def jackets(f):
    # Buoyant waistcoats hung through their collars on a drying rail.
    f.tube((-1.742,2.214,.0),(1.742,2.214,.0),.043,ZINC,8,'join')
    for s in SIDES:
        f.box(1.624*s,1.303,.0,.091,1.878,.102,WASH,tier='join')
        f.box(1.624*s,.461,.0,.313,.094,.711,MUTE,tier='join')
    for j in range(5):
        h=f.at(j*.636-1.276,1.978,.0,-.071+j*.066)
        h.tube((0,0,.0),(0,.262,.0),.029,SPAR,6,'furnish')
        h.box(.0,-.333,-.068,.461,.667,.144,OCHRE,tier='furnish',bev=.044)
        for t in SIDES:
            h.box(.14*t,-.297,.071,.213,.641,.168,RING if j%2 else POPPY,tier='furnish',bev=.049)
            h.box(.14*t,-.118,.163,.116,.111,.023,FROST,tier='bolt')
        for y in (-.356,-.568):h.box(0,y,.147,.513,.059,.044,STRANDS,tier='furnish')

def keep(f):
    shell(f)
    # A low board base and white upper rails. The third, elevated band
    # sits solely on the west half, with the compass rose looking down
    # on the T pier. The lee side wall carries the retired oars and nets.
    for s in SIDES:
        bay(f,s*3.419,4.226,4.817,WASH,KEEL,1.413,4)
        g=f.at(5.828*s,.0,.0,-s*PI*.5)
        g.box(0,1.92,.0,8.448,3.221,.161,BALTIC)
        for j in range(7):
            g.box(.0,.744+.347*j,.097,8.418,.049,.048,MUTE,tier='furnish')
        for i in (-3.937,.0,3.937):g.box(i,1.918,.116,.138,3.235,.123,WASH,tier='join')
        if s>0:
            # Folded oars, offset so blades clear the transverse straps.
            for i in range(4):
                p=g.at(.0,.931+.475*i,.246)
                p.tube((-2.649,0,.0),(2.817,0,.0),.055,SUN,10,'join')
                p.box(-2.622,0,0,1.313,.291,.097,[OCHRE,WASH,KEEL,SUN][i],tier='join',bev=.037)
                p.box(-3.001,0,0,.149,.301,.104,POPPY,tier='furnish')
                p.tube((2.519,.0,0),(2.889,.0,0),.064,BITUMEN,8,'furnish')
            for x in (-1.786,1.786):
                g.box(x,1.66,.301,.107,2.29,.129,SPAR,tier='join')
                for i in range(4):g.box(x,.864+.475*i,.204,.107,.095,.331,SPAR,tier='furnish')
        else:
            lifering(g,.0,1.891,.227)
            drain(g,-3.647,.122,.066,3.64,.433)
        f.box(s*3.433,1.02,4.326,4.916,.148,.157,WASH,tier='join')
    p=f.at(0,0,-4.233,PI)
    p.box(.0,1.942,0,11.727,3.217,.164,BALTIC)
    for i in (-5.783,-2.131,2.131,5.783):
        p.box(i,1.911,.109,.146,3.49,.145,MUTE,tier='join')
    for i in range(5):
        a=i*.343-.657
        p.box(a,1.941,.16,.236,1.571,.222,KEEL,tier='join')
    # Stored dinghy numbers over the dry line, from the shore path.
    p.sign(.0,2.99,.179,3.7,.649,'ПРИСТАНЬ  /  01',FROST,NAVY)
    p.tube((-4.918,2.212,.261),(-2.636,2.212,.261),.083,IRON,8)
    for a in range(7):
        x=-4.741+.307*a
        p.tube((x,2.21,.261),(x,.667+.062*sin(a),.289),.036,STRANDS,6,'furnish')
        p.tube((x,.772,.303),(x,1.021,.308),.124,RING if a%2 else FROST,8,'furnish')
    for x in (-.811,.811):f.box(x,2.074,4.216,.431,2.987,.162,KEEL)
    f.box(0,2.985,4.209,1.513,1.127,.162,KEEL)
    f.box(.0,3.51,.0,13.139,.364,9.743,OLD)
    f.box(.0,3.775,.0,13.197,.209,9.869,'a5a49105')
    for i in (-1,1):
        f.box(0,3.734,4.961*i,13.16,.299,.136,WASH,tier='join')
        f.box(i*6.574,3.73,.0,.133,.281,9.846,WASH,tier='join')
    f.sign(3.355,3.432,5.032,4.477,.599,'СПАСЖИЛЕТЫ',FROST,KEEL)
    f.sign(-3.434,3.441,5.022,4.408,.612,'ПРИСТАНЬ   /   01',FROST,KEEL)
    mast=f.at(-3.318,3.873,-.432)
    mast.box(0,.723,0,3.478,1.448,3.418,BALTIC)
    mast.box(0,1.456,0,3.922,.213,3.888,'84736405')
    # Mariner's compass rose and wind vane. Wing points down the beach.
    mast.box(.0,.741,1.721,3.509,1.543,.168,NAVY)
    mast.tube((0,.749,1.835),(0,.749,1.917),.689,FROST,24,'join')
    mast.tube((0,.749,1.894),(0,.749,1.959),.592,KEEL,24,'join')
    for i in range(8):
        a=i*PI/4
        g=mast.at(.0,.751,1.959,tilt=roll(a))
        g.face([(-.066,.096,0.),(.0,.042,.022),(.065,.092,.0),(.0,.552 if not i%2 else .317,.0)],OCHRE if i==0 else FROST,tier='join')
    mast.tube((0.,1.489,0),(0.,5.828,.0),.087,WASH,12,'join')
    mast.tube((0.,5.857,0),(0.,5.987,.0),.134,OCHRE,10,'join')
    mast.tube((-1.541,4.879,.0),(1.541,4.879,0),.048,WASH,8,'join')
    for s in SIDES:
        mast.tube((s*1.287,.157,-s*1.401),(.0,4.321,.0),.026,STRANDS,6,'furnish')
    mast.face([(.068,5.851,0),(.073,5.233,0),(1.127,5.452,-.121),(1.44,5.503,-.27)],OCHRE,tier='join')
    desk(f,-3.489,.408,2.794)
    jackets(f.at(3.424,.0,3.399))
    for k in range(4):f.box(0,1.05+k*.502,-3.138,9.327,.121,1.13,CEDAR,tier='join')
    for x in (-4.362,.0,4.362):f.box(x,1.574,-3.143,.127,2.589,1.091,SPAR,tier='join')
    for x in (-3.014,3.181):
        strip_light(f,x,3.014,1.842,2.028,HOT,.327)
    f.lamp(1.754,2.898,2.327,.879,5.392,HOT)

def build(yard):
    a=yard.reuse('sails','Shack',9)
    b=yard.reuse('station','Shack',10)
    loft(a)
    keep(b)
    # The two unpaved paths join the shore lane, leaving a broad clear
    # turning head for the boat trailer on the other side of the road.
    for v in (a,b):
        v.ribbon([(.0,5.467),(.126,6.593),(.436,8.247),(.937,10.384)],2.982,'8e735a15',.034)
        v.ribbon([(-3.068,-4.481),(-1.912,-6.438),(.431,-7.539),(1.932,-9.873)],2.043,'a7896715',.045)
