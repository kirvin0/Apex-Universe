"""03, the wheel-turning end of the old works. The roof retains the
footprint of the corrugated Northlight shed opposite the working garage.
A broken rail spur still runs out to the transfer apron at the back.
"""
from parts import *

STOCK='945a410b'
GLAZE='74909203'
FLINT='6246390b'
COPPER='93604502'
VARNISH='853e2808'
PAINT='38605107'
SKIRT='45565707'
GOLDEN='e5ad5007'
STEEL='73747702'
COLD='6289a907'
BLACK='2c333307'
BLUE='26588407'
THROAT=11.86

def wall(f,s):
    # The street elevation and the truck elevation use the same piers.
    # Columns 6 and 7 were knocked through and now share a big riveted
    # transfer beam. The old cast-iron rosette survives on the other end.
    q=f.at(0,0,13.*s,0 if s==1 else PI)
    centre=THROAT*s
    for i in range(8):
        if i in (5,6):continue
        x=(i-3.5)*5.88*s
        # The lorry lines up with the second loading bay at the rear.
        gate=(s==1 and i in (2,3))
        if gate:
            door(q,x,.0,.144,4.55,4.45 if i==3 else 3.59,PAINT)
            h=4.62 if i==3 else 3.825
            q.box(x,1.523,-.094,5.88,4.42,.373,CLINKER,True)
            for k in SIDES:q.box(x+k*2.568,2.218,.039,.726,5.489,.591,STOCK,True)
            q.box(x,(8.897+h)/2,0,5.88,8.897-h,.523,STOCK,True)
            duct(q,x,6.602,.339,3.187,.978,ZINC,7)
            flood(q,x,5.241,.224)
            continue
        q.box(x,.994,0.,5.88,3.051,.473,STOCK)
        q.box(x,.32,.052,5.838,1.039,.627,FLINT,tier='join')
        h=2.49
        for a in SIDES:q.box(x+a*2.483,5.285,.031,.915,5.655,.521,STOCK)
        q.box(x,8.182,.016,5.88,1.496,.518,STOCK)
        q.collision(x,4.163,.03,5.88,9.534,.667)
        shopfront(q,x,-.016,h,4.011,4.982,4,SKIRT,.084)
        q.box(x,2.472,.188,4.273,.163,.691,LIME,tier='join')
        for k in (3.74,4.976):q.box(x,k,.015,4.044,.071,.149,SKIRT,tier='join')
        q.box(x,7.53,.174,4.364,.247,.568,FLINT,tier='join')
        if s<0 and i in (0,2,4):q.box(x,7.53,.427,.37,.398,.146,LIME,tier='join')
        if s>0 and i==7:personnel(q,x,0,.365,SKIRT)
    for i in range(9):
        x=(i-4.)*s*5.88
        if i==6:continue
        q.box(x,4.363,.1,.765,9.46,.762,CLINKER,tier='join',bev=.044)
        q.box(x,.547,.112,.923,1.41,.844,CEMENT,True,tier='join',bev=.068)
        q.box(x,8.571,.166,.979,.338,.924,SILL,tier='join')
        q.box(x,7.903,.156,.835,.125,.856,STOCK,tier='join')
        if i not in (0,8):q.box(x,4.45,-.293,.367,8.71,.364,PAINT,tier='join')
    q.box(0,8.939,.159,47.942,.208,.993,LIME,True)
    # Continuous sill and header, an actual 10 m passage with bare bricks
    # visible in the jambs. Old sliding leaves collect at the sides.
    q.box(centre,7.486,.044,11.21,2.937,.56,STOCK,True)
    q.box(centre,6.165,.197,11.721,.862,.782,BLACK,True)
    for h in (5.763,6.565):q.box(centre,h,.377,11.978,.105,.744,STEEL,tier='join')
    for k in range(-8,9):
        q.box(centre+k*.686,6.21,.591,.093,.782,.249,STEEL,tier='join')
        for h in (5.882,6.488):bolt(q,centre+k*.686,h,.738)
    for t in SIDES:
        x=centre+5.25*t
        q.box(x,2.746,.164,.364,6.038,.96,SKIRT,True,tier='join')
        q.box(x-.078*t,1.1,.691,.458,2.45,.273,STRIPE,True,tier='join',bev=.044)
        q.box(x,4.727,.654,.222,.456,.256,GLOW,tier='join')
        q.box(x+2.831*t,2.903,-.639,5.226,5.669,.114,REDROOF,True)
        for v in range(6):
            q.box(x+(.262+.98*v)*t,2.887,-.723,.087,5.58,.133,IRON,tier='join')
        q.span((x+.277*t,.215,-.679),(x+5.114*t,5.56,-.679),.116,.152,STEEL,'join')
        for u in (.77,4.85):
            q.tube((x+u*t,5.745,-.719),(x+u*t,5.745,-.891),.157,IRON,10,'furnish')
        flood(q,centre+4.953*t,7.151,.354,1.33)
    q.box(centre,5.891,-.768,22.58,.156,.264,STEEL,tier='join')
    q.sign(centre,7.507,.359,8.853,1.374,'✈   АНГАР    03    ↑' if s<0 else '01   /   СЕРВИС    ↑',PALE,BLUE if s<0 else PAINT)
    # This sign is seen head-on from the workshop on the opposite side.
    # Driving south, a right turn leads WEST to the weighbridge.
    if s<0:
        q.sign(centre,6.158,.733,6.772,.665,'ВЕСОВАЯ   →',INK,GOLDEN,False)
        for x in (5.88,11.76,17.64):
            q.box(x,1.692,.532,.428,.898,.295,IRON,tier='join')
        q.sign(12.102,1.664,.697,14.597,.995,'КОЛЁСНЫЙ     /     03',INK,CREAM)
    else:
        q.box(-1.738,7.942,.511,4.728,.677,.231,SKIRT,tier='join')
        q.sign(-1.738,7.942,.669,4.67,.667,'03   /   ВЫДАЧА',CREAM,PAINT,False)
    # Actual rosette viewed obliquely from Freight.
    if s<0:
        u=q.at(20.567,5.05,.249)
        u.tube((0,0,-.061),(0,0,.077),1.826,PAINT,24,'join')
        u.tube((0,0,.079),(0,0,.161),1.418,CREAM,24,'join')
        u.tube((0,0,.164),(0,0,.223),1.236,PAINT,24,'join')
        for i in range(9):
            a=TAU*i/9
            u.span((.25*sin(a),.25*cos(a),.221),(1.313*sin(a),1.313*cos(a),.221),.124,.129,CREAM,'join')
        u.tube((0,0,.18),(0,0,.297),.397,CREAM,18,'join')
        u.tube((0,0,.301),(0,0,.345),.184,PAINT,12,'furnish')

def envelope(f):
    for s in SIDES:
        wall(f,s)
        side=f.at(23.508*s,0,0,-s*PI/2)
        side.box(0,4.104,-.055,26.171,9.789,.52,STOCK,True)
        side.box(0,.532,.035,26.3,1.346,.626,FLINT,tier='join')
        side.box(0,8.885,.03,26.331,.295,.82,SILL,tier='join')
        for j in range(3):
            z=-13.+26.*j/3
            if j:side.box(-z*s,4.211,.035,.758,9.449,.728,CLINKER,tier='join',bev=.043)
            a=-s*(z+4.333)
            for k in (-1,1):
                duct(side,a+1.474*k,6.275,.237,2.184,1.3,SKIRT)
            side.box(a,3.682,.344,5.928,.138,.482,STOCK,tier='join')
            if s==1 and j==2:
                personnel(side,a,0,.341,PAINT)
                flood(side,a,3.399,.377)
            if s==1 and j==1:
                side.sign(a,2.821,.348,4.187,.906,'КОЛЁСНЫЙ',PALE,SKIRT)
        side.box(0,1.494,.327,25.862,.117,.074,SILL,tier="join")
    # Three steep north lights. Real asymmetric gables viewed from the
    # foundry and the slope. The sheet slopes down south into each gutter.
    gap=26./3
    a=math.atan2(3.018,gap)
    for j in range(3):
        at=-13.+gap*j
        p=f.at(0,0,at)
        q=p.at(a=PI)
        q.box(0,9.174,.041,47.688,.41,.534,SKIRT)
        q.box(0,11.883,.078,47.814,.395,.426,IRON)
        for col in range(8):
            x=(col-3.5)*5.88
            shopfront(q,x,.001,9.29,5.879,2.529,4,SKIRT)
            q.box(x-2.916,10.504,.035,.202,2.594,.355,SKIRT,tier='join')
            q.box(x,9.182,.291,5.9,.05,.419,ZINC,tier='join')
        pitch_frame=p.at(0,10.529,gap*.5,tilt=pitch(-a))
        span=gap/cos(a)
        pitch_frame.box(0,0,0,47.947,.191,span+.174,REDROOF)
        for k in range(-10,11):
            pitch_frame.box(2.303*k,.094,0,.089,.092,span+.153,dark(REDROOF,.86),tier="join")
        for t in SIDES:
            # Solid spandrel. Reverse the winding of the opposite gable.
            x=23.678*t
            verts=[(x,8.931,0),(x,11.997,0),(x,9.091,gap),(x,8.931,gap)]
            p.face(verts if t>0 else verts[::-1],STOCK)
            pitch_frame.box(23.821*t,.004,0,.286,.404,span+.341,LIME,tier='join')
            p.box(x,10.418,0,.38,3.17,.476,STOCK,tier='join')
            side=p.at(x,0,gap,-t*PI/2)
            drain(side,.11*t,.312,.08,9.123,.54)
            side.box(0,9.153,.372,.665,.298,.961,ZINC,tier='join')
        p.box(0,9.026,gap+.088,48.784,.19,.272,ZINC,tier='join')
        p.box(0,8.927,gap,47.317,.25,.303,IRON,tier='join')
        for z in (2.12,4.33,6.49):
            pitch_frame.box(0,-.167,(z-gap*.5)/cos(a),47.14,.186,.155,SKIRT,tier='join')
        for x in (-17.64,-11.76,-5.88,0,5.88,17.64):
            p.span((x,8.898,0),(x,11.87,0),.237,.19,SKIRT,'join')
            p.span((x,8.852,0),(x,8.852,gap),.199,.178,SKIRT,'join')
            p.span((x,11.898,0),(x,8.869,gap),.239,.226,SKIRT,'join')
            for z in (2.174,4.333,6.492):
                p.span((x,8.856,z-2.147),(x,11.85-z*.345,z),.099,.088,SKIRT,'join')
                p.box(x,10.363-z*.171,z,.111,(11.872-z*.344)-8.867,.109,IRON,tier='join')
    # Steel lattice cross-ties span the car lane. No floor-to-roof prop
    # in the driver's path, even when approaching from the opposite end.
    link=f.repeat("tie",[f.at(dx,0,dz) for dz in (-13./3.,13./3.) for dx in (-11.739,11.739)])
    truss(link,.0,-11.796,11.796,7.489,.022,SKIRT,10,1.164)
    for z in (-13./3.,13./3.):
        girder(f,0,z,0,8.78,.417,PAINT)
        for x in (-11.6,11.84):
            strip_light(f,x,7.478,z,3.313,HOT,.546)
            f.lamp(x,6.791,z,3.413,11.633,HOT)
    f.roof(0,0,46.84,26.25,9.62)
    f.pad(0,0,48.06,26.71,2,0.,1.24)
    f.clear(0,0,49.,28.)

def rail_axle(q):
    # Lathe-pattern flanges with a recessed web and polished running band.
    q.tube((0,0,-1.23),(0,0,1.23),.133,STEEL,12,'furnish')
    for s in SIDES:
        p=q.at(0,0,.78*s,0 if s==1 else PI)
        p.tube((0,0,-.14),(0,0,-.082),.589,IRON,20,'furnish')
        p.tube((0,0,-.084),(0,0,.086),.529,STEEL,20,'furnish',True,.508)
        p.tube((0,0,.091),(0,0,.094),.432,BLACK,20,'furnish')
        p.tube((0,0,.092),(0,0,.114),.352,COPPER,16,'furnish',True,.318)
        p.tube((0,0,.11),(0,0,.237),.204,IRON,12,'furnish')
        for j in range(5):
            phi=TAU*j/5
            bolt(p,.265*sin(phi),.265*cos(phi),.116,.029)
        p.tube((0,0,.226),(0,0,.324),.159,NICKEL,12,'furnish')
        p.tube((0,0,.321),(0,0,.453),.121,STEEL,10,'furnish')

def railway(f):
    # Embedded rails go past the wheel lathe. Insulated end stops mark
    # where the siding was cut for the new repair apron.
    for s in SIDES:
        f.box(-9.115,.031,s*.771,25.77,.059,.139,NICKEL,tier='join')
        f.box(-9.115,.062,s*.771,25.77,.026,.067,STEEL,tier='join')
        f.box(-9.115,.044,s*.64,25.77,.033,.126,IRON,tier='join')
        for x in (-21.315,3.19):
            f.box(x,.314,s*.771,.33,.514,.261,OXIDE,True,tier='join')
            f.span((x,.543,s*.771),(x-.644*(1 if x>0 else -1),.01,s*.771),.164,.152,OXIDE,'join')
    # One low shunting truck with visible leaf springs and stub axles.
    v=f.at(-3.319,.621,0.)
    v.collision(0,.791,0,5.366,2.802,2.701)
    v.box(.0,.717,0,4.468,.266,1.729,IRON)
    for s in SIDES:
        v.box(.0,.54,s*1.075,4.753,.318,.316,PAINT,bev=.058)
        v.box(0,.766,s*1.075,4.786,.076,.429,IRON,tier='join')
        v.box(s*2.176,.621,0,.342,.622,2.71,OXIDE,tier='join',bev=.066)
        for t in SIDES:
            v.box(t*1.412,.027,s*1.142,.573,.487,.361,GREASE,tier='join',bev=.044)
            v.tube((t*1.412,0,s*1.318),(t*1.412,.0,s*1.462),.158,IRON,10,'furnish')
            for j in range(3):
                v.span((t*1.412,.214+.054*j,s*1.224),(t*(1.412+(.748-.089*j)),.331+.051*j,s*1.224),.104,.035,STEEL,'furnish')
            v.tube((s*2.326,.62,t*.75),(s*2.657,.62,t*.75),.101,STEEL,8,'furnish')
            v.tube((s*2.622,.62,t*.75),(s*2.769,.62,t*.75),.263,RUBBER,12,'furnish')
    for x in range(-4,5):v.box(.48*x,.873,0,.468,.165,2.294,BOARD,tier='join')
    poses=[v.at(s*1.412,0,0) for s in SIDES]
    poses+=[f.at(-4.979,2.121,0.),f.at(-1.669,2.121,0.)]
    for x in (-4.979,-1.669):
        for s in SIDES:
            f.box(x,1.631,s*.766,1.045,.111,.392,SAWN,tier='join')
            for k in SIDES:f.box(x+k*.431,1.745,s*.766,.197,.26,.379,BOARD,tier='furnish')
    poses+=[f.at(4.09,.567,4.281,PI/2),f.at(4.09,.567,5.552,PI/2)]
    rail_axle(f.repeat('wheelsets',poses))
    f.collision(4.09,.564,4.91,2.512,1.158,2.391)

def tools(f):
    # Wheel press, moving crosshead and cast-in floor with reservoirs at
    # either end of the bed. The shuttle stays on the far side of the kerb.
    press=f.at(2.036,0,-6.79,-PI/2)
    press.box(0,.202,0,6.689,.557,3.519,CEMENT,True,bev=.173)
    press.box(0,.817,0,6.161,.783,2.857,PAINT,True,tier='join',bev=.174)
    for s in SIDES:
        x=2.49*s
        press.box(x,2.429,0,1.017,3.889,1.867,PAINT,True,bev=.132)
        press.box(0,1.29,.946*s,6.207,.157,.266,STEEL,tier='join')
        press.tube((x+.873*s,2.43,0),(x-.812*s,2.43,0),.755,SKIRT,12,'join')
        press.tube((x-.834*s,2.43,0),(x-1.355*s,2.43,0),.321,NICKEL,12,'furnish')
        press.box(x*.452,1.598,0,.372,.563,1.925,AMBER,tier='join')
        for h in (1.733,3.155):
            for t in SIDES:bolt(press,x+t*.359,h,.947,.069)
    press.box(0,4.301,.786,5.71,.092,.11,NICKEL,tier="join")
    press.box(0,4.033,0,5.92,.574,1.594,PAINT,tier='join')
    press.sign(0,4.061,.879,2.443,.374,'160  т',INK,GOLDEN,False)
    press.box(1.891,2.177,1.2,.725,.913,.499,STEEL,tier='furnish',bev=.066)
    for i,c in enumerate((GLOW,RUBBER,CARMINE)):
        press.tube((1.693+.195*i,2.113,1.438),(1.693+.195*i,2.113,1.484),.062,c,10,"bolt")
    press.box(1.881,2.406,1.453,.537,.132,.026,INK,tier='furnish')
    pipe(press,[(2.428,3.68,-.215),(2.368,4.874,-.214),(-2.486,4.874,-.217),(-2.483,2.62,-.217)],.078,STEEL)
    # A narrow inspector's office looks across the left-hand row. Window
    # rails and low partitions let the clerestory read from the driver's seat.
    q=f.at(-16.861,0,6.985,-PI/2)
    watch(q,7.83,6.96,4.15,PAINT)
    q.sign(0,3.556,3.694,4.328,.608,'ПРИЁМКА    /    03',INK,CREAM)
    ladder(q,-4.239,.242,-.633,4.181,STEEL)
    rail(q,(-3.768,4.24,-3.266),(-3.768,4.24,3.13),STEEL)
    rail(q,(-3.768,4.24,3.13),(3.768,4.24,3.13),STEEL)
    for z in (-8.683,-5.529):
        q=f.at(-13.182,0,z,PI/2)
        rack(q,4.921,1.254,2.59,4,SKIRT)
        q.collision(0,1.301,0,4.898,2.614,1.31)
    f.box(21.731,.41,-1.394,2.553,1.011,18.085,CEMENT,True)
    bench=f.at(21.735,.924,-3.589,PI/2)
    bench.box(-.665,.114,.245,10.156,.264,1.402,IRON,True)
    bench.box(-.656,.33,.239,9.951,.272,1.64,PAINT,True)
    for i in range(-4,5):
        h=.241+.047*((i+17)%3)
        bench.tube((i,.418,.364),(i,.651+h,.364),.446,STEEL,12,'furnish')
        bench.tube((i,.618+h,.364),(i,.753+h,.364),.23,COPPER,10,'furnish')
    for s in SIDES:
        rail(bench,(s*4.872,0,1.273),(s*4.872,.0,-.565),AMBER)
    bench.collision(.0,.719,.375,9.986,1.433,1.464)
    bench.sign(0,2.76,-1.358,5.246,.689,'ПРОВЕРКА  ПАР',CREAM,PAINT)
    for i in range(3):bench.box(5.73+.376*i,-.168-.156*i,.187,.412,1.046,1.809,IRON,True)
    # West and east rails stay outside the ten-metre opening.
    for x in (4.883,18.997):
        f.paving(x,0,.171,24.616,LINE,.056)
        for z in (-8.745,0.,8.756):
            f.box(x,.146,z,.326,.299,6.715,CEMENT,True,tier='join',bev=.045)
            for a in range(-2,3):f.box(x,.299,z+1.251*a,.292,.042,.65,AMBER,tier='furnish')
    rail(f,(4.857,.286,-11.78),(4.857,.286,-3.759),GOLDEN)
    rail(f,(18.979,.286,-10.51),(18.979,.286,1.7),GOLDEN)
    # Roving overhead chain block parked over the grounded wagon.
    for z in (-2.506,2.508):
        f.box(-11.677,5.886,z,22.966,.611,.342,OXIDE)
        for s in SIDES:f.box(-11.672,5.89+s*.303,z,23.294,.096,.618,STEEL,tier='join')
        for x in (-22.698,-.681):f.span((x,5.864,z),(x,6.251,z*1.691),.379,.492,STEEL,'join')
    f.box(-3.429,6.297,0,1.878,.24,5.804,BLACK,tier='join')
    f.box(-3.429,5.947,0,1.337,.83,2.076,AMBER,tier='join')
    f.tube((-3.429,5.392,-.757),(-3.429,5.392,.757),.343,IRON,14,'furnish')
    for s in SIDES:f.tube((-3.429+s*.304,5.391,0),(-3.429+s*.213,4.019,0),.038,WIRE,6,'join')
    f.box(-3.429,4.108,0,.593,.382,.338,GOLDEN,tier='join',bev=.05)
    f.band([(-3.429,4.,0),(-3.429,3.816,0),(-3.429,3.756,.16),(-3.429,3.543,.236),(-3.429,3.411,.05),(-3.429,3.462,-.115),(-3.429,3.64,-.176)],.072,STEEL,6,'furnish')

def traverser(yard,f):
    # A working yard backs onto the parts store. The rails run from a
    # stone buffer to the warehouse. Clear vehicle height under the beam
    # is 6.29 m. A cut-in at the south end takes the place of the old fork.
    for s in SIDES:
        f.box(-3.474,.018,s*.761,35.446,.065,.17,IRON,tier='join')
        f.box(-3.474,.052,s*.761,35.446,.033,.068,NICKEL,tier='join')
        f.box(-20.79,.366,s*.773,1.446,.818,.603,STEEL,True,bev=.17)
        f.box(-20.144,.779,s*.774,.193,.342,.669,OXIDE,tier='join')
    f.box(-20.194,.719,0,.226,.568,2.746,STRIPE,True,tier='join')
    for x in (-11.,7.933):
        for z in (-14.,14.):
            f.box(x,.257,z,.868,.588,1.824,STEEL,True,bev=.08)
            f.box(x,.547,z,.912,.158,.428,STRIPE,tier="join")
        f.box(x,.022,0,.511,.054,29.476,CEMENT,tier='join')
        f.box(x,.068,0,.194,.053,29.332,NICKEL,tier='join')
        for t in SIDES:f.box(x,.132,12.137*t,.697,.23,.812,CARMINE,True,tier='join')
    f.pad(-4.,0,33.,35.,2,0.)
    # Riveted A legs lean in toward the old spreader. Cage is to the
    # warehouse side, with the drum and hook visible through the uprights.
    for k,x in enumerate((-11.,7.933)):
        f.box(x,.749,0,1.06,1.174,7.11,OXIDE,True,bev=.147)
        f.box(x,.32,0,1.177,.273,7.223,IRON,tier='join')
        f.box(x,1.286,0,1.147,.247,7.479,STRIPE,tier='join')
        for s in SIDES:
            f.span((x,.824,3.02*s),(x,6.914,1.01*s),.62,.814,OXIDE,'shell',True)
            f.span((x,.807,1.106*s),(x,4.123,1.859*s),.308,.291,STEEL,'join')
            f.span((x,4.15,1.85*s),(x,5.864,.0),.322,.36,OXIDE,'join')
            f.collision(x,4.34,1.754*s,.699,6.018,2.313)
            for j in SIDES:
                f.tube((x+.48*j,.454,s*2.675),(x+.689*j,.454,s*2.675),.425,IRON,14,'furnish')
                f.tube((x+.623*j,.454,s*2.675),(x+.734*j,.454,s*2.675),.205,NICKEL,12,'furnish')
        f.box(x,5.77,0,.809,.35,3.389,OXIDE,tier="join")
        if k:
            deck=f.at(x,5.759,-2.523,PI)
            deck.box(0,-.087,0,2.628,.209,2.327,STEEL,True)
            deck.box(0,.388,0,2.256,.796,2.033,SKIRT)
            deck.box(0,2.227,.111,2.543,.176,2.64,STEEL)
            deck.box(0,1.432,-.966,2.258,1.474,.126,SKIRT,tier='join')
            deck.box(0,1.393,.997,2.382,1.414,.108,IRON,tier='join',skip='FB')
            shopfront(deck,0,1.018,.748,2.196,1.389,3)
            for s in SIDES:
                shopfront(deck.at(s*1.089,0,.027,-s*PI/2),0,0,.773,1.926,1.384,2)
            desk(deck,0,.177,.316,1.59)
            ladder(f,x+.55,1.172,-2.355,4.555,NICKEL,True)
        f.box(x,6.641,0,1.142,.798,4.026,OXIDE,True)
    for s in SIDES:
        f.box(-1.51,7.1,s*1.173,23.84,.962,.482,OXIDE,True)
        f.box(-1.51,7.604,s*1.173,23.931,.184,.782,STEEL,tier='join')
        f.box(-1.51,6.611,s*1.173,23.863,.133,.646,STEEL,tier='join')
        f.at(0,0,s*1.529,0 if s==1 else PI).sign(0,7.133,0,8.448,.962,
            'СЕРВИС    ↑' if s==1 else 'АНГАР    03    ↑',INK,GOLDEN,False)
        for x in range(-12,10,2):
            f.box(x,7.129,s*1.437,.086,.937,.117,dark(OXIDE,.94),tier='join')
        f.box(-1.563,7.395,1.959*s,23.62,.113,1.254,STEEL,tier='join')
        rail(f,(-13.11,7.49,2.416*s),(10.,7.49,2.416*s),GOLDEN,.054,2.197,'furnish')
        strip_light(f,.0,6.429,s*1.311,2.83)
    f.box(-8.118,7.912,0,3.365,.415,3.543,BLACK,tier='join')
    f.tube((-8.118,8.167,-1.356),(-8.118,8.167,1.356),.483,IRON,14,'join')
    for s in SIDES:
        f.tube((-8.118+.322*s,8.19,-.103),(-8.118+.168*s,3.442,-.103),.043,WIRE,6,'join')
        f.tube((-8.118+.344*s,8.19,.176),(-8.118+.185*s,3.432,.176),.039,WIRE,6,'join')
    f.box(-8.118,3.478,.0,.652,.693,.423,GOLDEN,tier="join",bev=.049)
    f.tube((-8.118,3.278,0.),(-8.118,2.949,0),.158,IRON,10,'join')
    f.box(-8.118,2.902,0,2.067,.257,2.331,AMBER,True)
    f.box(-8.118,1.359,0,2.561,2.767,2.946,'97746108',True,bev=.133)
    for s in SIDES:
        f.box(-8.118,1.401,s*1.48,1.849,1.766,.132,STEEL,tier='join')
        for k in SIDES:f.box(-8.118+.829*k,1.389,s*1.51,.151,2.768,.146,IRON,tier='join')
    for z in (-5.146,5.146):bollard(f,-7.134,0,z,1.346,True,AMBER)

def works_yard(f):
    # The same store that faces the end of the traverser was already on
    # the site. Its former loading gate aligns with the embedded rails.
    rackline=f.at(2.799,.0,61.732,-PI/2)
    for s in SIDES:
        stock=rackline.at(9.318*s,0,0.)
        rack(stock,9.43,2.788,2.872,3,SKIRT)
        stock.collision(0,1.42,0,9.42,2.887,2.832)
        for k in (-1,0,1):
            stock.tube((k*3.,2.542,0),(k*3.,3.018,0),1.177,IRON,14,'furnish')
            stock.tube((k*3.,3.02,0),(k*3.,3.17,0),.923,STEEL,14,'furnish')
            stock.tube((k*3.,3.16,0),(k*3.,3.398,0),.225,COPPER,10,'furnish')
        stock.sign(0,1.989,1.449,4.637,.614,'ОБОДЬЯ' if s>0 else 'СТУПИЦЫ',CREAM,PAINT)
    # Loading lip matches the existing semi-trailer behind the shop.
    lip=f.at(-5.12,.0,15.21)
    lip.box(0,.594,0,14.265,1.27,3.349,STEEL,True,bev=.067)
    lip.box(0,1.254,.025,14.387,.224,3.373,IRON,tier='join')
    for s in SIDES:
        lip.box(6.999*s,.806,1.687,.259,1.128,.09,STRIPE,tier='join')
        for x in (-5.146,1.016,6.41):
            lip.box(x+s*.511,1.056,1.719,.428,.52,.112,RUBBER,tier='furnish')
        girder(lip,6.933*s,1.339,1.172,5.714,.217,PAINT,False)
        lip.span((6.933*s,5.687,1.371),(6.933*s,6.38,-1.868),.174,.207,IRON,'join')
    lip.at(0,6.099,.071,tilt=pitch(-.19)).box(0,0,0,14.624,.167,4.156,TIN)
    lip.box(0,5.636,1.882,14.691,.358,.232,PAINT)
    lip.sign(0,5.642,2.014,6.392,.349,'ЗОНА   ВЫДАЧИ',CREAM,PAINT,False)
    for i in range(6):lip.box(-7.205-i*.342,.087,0,.37,2.537-.33*i,1.677,CEMENT,True,tier='join')
    rail(lip,(-7.336,1.295,.898),(-9.01,.332,.898))
    f.pad(8.556,56.216,46.6,42.71,2)
    f.paving(8.492,57.22,46.038,40.571,'877f7310',.016,2.62)
    f.paving(-5.18,26.171,22.17,21.396,'8e8d8310',.019)
    f.track([(-12.,20.5),(-12.2,25.),(-10.7,30.812),(-6.31,34.67),(7.22,37.14),(12.614,40.38),(16.883,47.51)],2.224)
    for i in range(3):
        x=-2.217-4.338*i
        f.paving(x,45.,.119,8.064,'c2ab7b11',.042)
        f.paving(x-1.841,41.,3.141,.119,'c2ab7b11',.042)
    f.box(44.2,.186,93.226,9.731,.482,1.103,CEMENT,True,tier='join',bev=.147)
    for i in range(3):
        f.box(41.211+3*i,.714,93.12,.232,.736,1.884,SKIRT,tier='join')
        f.box(41.211+3*i,1.007,93.12,.305,.213,2.231,AMBER,tier='join')
    # Abandoned short branch. The worn ties stop at cut rails, with a
    # maintenance pocket on the inside of the bend, clear of the through lane.
    for s in SIDES:
        f.box(-22.609+s*.791,.102,52.623,.119,.162,38.73,IRON,tier='join')
    for i in range(31):
        f.box(-22.608,.067,33.51+i*1.263,2.879,.14,.351,BOARD,tier='join')
    f.box(-22.612,.446,72.276,2.437,.858,1.137,CEMENT,True)
    f.box(-22.612,.788,72.303,2.386,.295,1.178,STRIPE,tier='join')
    f.paving(-22.653,52.783,3.554,41.527,'60504110',.012)
    f.pad(-22.63,52.79,4.,42.,3)
    # The railbed itself stays traversable. Only its end buffer is hard.

    # New southwest exit chevrons. Keep the centre line broken at the door.
    cue=f.at(25.17,0,112.14,PI-.134)
    for t in SIDES:
        girder(cue,2.714*t,-.124,-.301,2.988,.139,ZINC)
        cue.box(2.714*t,1.259,-.122,.194,.317,.203,STRIPE,tier='furnish')
    cue.sign(0,2.542,.025,7.964,1.235,'←    АЭРОДРОМ',CREAM,BLUE)

def build(yard):
    f=yard.reuse('wheel-shop','Northlight',3).at(a=-PI/2)
    assert np.linalg.norm(f.plan(0,0)-[-794.7387,454.7742])<.1
    yard.cut('northlight',-794.739,454.774,.42,.42)
    envelope(f)
    railway(f)
    tools(f)
    q=yard.open('old-yard',*f.o)
    works_yard(q)
    traverser(yard,q.at(19.177,0,61.644))
    path=[[-31.242,-26.65],[-12.67,-26.71],[-5.112,-26.413],[1.317,-25.118],
          [6.476,-22.28],[9.86,-18.244],[11.523,-13.764],[11.94,-8.512],[11.85,1.358],[11.885,11.842],
          [12.293,18.99],[14.84,28.944],[18.993,40.777],[19.631,51.186],
          [19.833,65.34],[20.54,77.97],[23.74,86.946],[28.221,94.232],[34.379,99.69],
          [42.874,103.53],[57.999,109.28],[78.36,115.68],[91.682,119.877],[99.45,123.825],
          [104.387,128.44],[107.8,134.637],[108.12,141.52],[106.29,149.02]]
    v=np.asarray(path)
    haul(q,[(x,0.,z) for x,z in v[4:-3]],10.727,2,1.574,None,.0)
    # Slab apron up to the loading bay. Hold the rail crossing flush.
    q.paving(THROAT,0,17.886,27.113,'8a867c10',.021,1.76)
    q.paving(15.324,26.162,18.242,25.611,PAVING,.024,1.841)
    q.paving(11.964,-18.121,16.889,11.877,PAVING,.027,1.604)
    q.ribbon(v[12:-1],10.12,'8f897d10',.029,1.983)
    q.track(v[1:12])
    direction=np.gradient(v,axis=0)
    normal=direction[:,[1,0]]*[1,-1]/np.linalg.norm(direction,axis=1)[:,None]
    for s in SIDES:
        q.ribbon((v+normal*4.011*s)[4:-2],.171,LINE,.047)
    for z in (-12.48,12.41):grate(q,THROAT,z,9.386,.358)
    for x,z,r in [(11.84,-7.,0.),(15.7,31.9,-.294),(20.178,70.,-.053),(32.1,97.338,-.791),
                   (75.44,114.678,-1.272),(104.219,128.567,-.679)]:
        q.arrow(x-1.72*cos(r),z-1.72*sin(r),r,.91)
        q.arrow(x+1.72*cos(r),z+1.72*sin(r),r+PI,.898)
    for x,z in ((15.177,85.544),(65.66,119.81),(82.87,110.574)):
        q.box(x,.674,z,.667,1.621,.751,CEMENT,True,tier="join",bev=.114)
        q.box(x,1.338,z,.713,.199,.809,STRIPE,tier="join")
    # Shared control coordinates at both forks on Freight and Haul.
    entry=list(ROADS['freight'][46:50])
    exit_road=list(ROADS['haul'][70:72])
    yard.path('Wheelshop',entry+[f.plan(x,z) for x,z in path]+exit_road,7.21)
    yard.path('WheelStreet',list(ROADS['freight'][46:65])+[(-677.11,429.39),(-671.34,432.72),(-668.65,437.972)]+list(ROADS['haul'][52:72]),13.5)
