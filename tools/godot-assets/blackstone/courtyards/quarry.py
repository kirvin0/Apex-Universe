"""The east quarry in five stages. One gravity transfer line, no second pit.
Survey datums use world metres. Keep the two open circles of deepest sand.
"""
from parts import *

ORE='b4976701'
HONEY='d0913407'
FAWN='d6bd8907'
VERMILION='a04d2907'
FOOT='84756201'
CAP='474c4407'
RIM='32373802'
FINE='a5896115'

def drum(f,x,y,z,r,w,c,hood=True):
    f.tube((x-w*.5,y,z),(x+w*.5,y,z),r,c,16,'join')
    for s in SIDES:
        f.tube((x+s*w*.49,y,z),(x+s*(w*.5+.115),y,z),r*1.04,RIM,16,'join')
        f.tube((x+s*w*.5,y,z),(x+s*(w*.5+.27),y,z),r*.368,ZINC,12,'furnish')
        if hood:
            f.box(x+w*s*.563,y-r*.61,z,.454,r*1.314,r*1.32,CAP,tier='join',bev=.066)
            f.box(x+w*s*.563,y-r*1.24,z,.624,.153,r*1.822,VERMILION,tier='join')

def motor(f,x,y,z,r=.41):
    p=f.at(x,y,z)
    p.tube((-.686,0,0),(.573,0,0),r,PLATE,14,'join')
    for v in np.arange(-.412,.316,.145):
        p.tube((v,0,0),(v+.047,0,0),r+.049,PLATE,14,'furnish')
    p.tube((.515,0,0),(.678,0,0),r*.784,NICKEL,14,'join')
    p.tube((.651,0,0),(.695,0,0),r*.641,CAP,14,'furnish')
    p.box(-.07,r+.089,0,.597,.31,.464,CAP,tier='join')
    p.box(-.05,-r-.017,0,1.161,.161,.809,CAP,tier='join')

def stone_base(g,x,z,width,depth,top,c=FOOT):
    # Sink into all four corners, including the downhill side of the bench.
    bottom=min(g.bed(x+t*width*.5,z+s*depth*.5) for s in SIDES for t in SIDES)-.83
    bottom=min(top-.52,bottom)
    g.box(x,(top+bottom)*.5,z,width,top-bottom,depth,c,True,bev=.081)
    g.box(x,top-.116,z,width+.139,.232,depth+.139,CONCRETE,tier='join',bev=.048)

def mast(g,tall,wide=2.037):
    # The conveyor is carried on pairs of splayed, cross-braced trusses.
    # Footings find their own bedrock; bracing begins above safe headroom.
    y=tall-.584
    tops=[]
    for s in SIDES:
        x=wide*s
        bh=max(g.bed(x,-1.28),g.bed(x,1.28))+.311
        bh=min(bh,y-1.715)
        tops.append(bh)
        stone_base(g,x,.0,1.428,3.911,bh)
        for t in SIDES:
            dz=t*1.372
            g.box(x,(y+bh)*.5,dz,.321,y-bh,.364,HONEY,True)
            g.box(x,bh+.579,dz,.414,1.28,.462,STRIPE,tier="join")
            baseplate(g,x,bh,dz,.373,RIM)
        # The close X cage is deliberately solid below the first tie.
        g.collision(x,bh+min(y-bh,3.)*.5,0,.328,min(y-bh,3.),2.87)
        n=math.ceil((y-bh)/4.545)
        for i in range(n):
            a=bh+i*(y-bh)/n
            b=a+(y-bh)/n
            g.span((x,a,-1.371),(x,b,1.371),.164,.144,CAP,'join')
            g.span((x,a,1.371),(x,b,-1.371),.134,.129,HONEY,'join')
            g.box(x,b,0,.318,.188,3.,RIM)
        if n>1:g.box(x,y-.07,0,.372,.472,3.747,ZINC,tier='join')
    top=max(tops)+4.72
    if y-top>1.62:
        for i in range(math.ceil((y-top)/5.106)):
            for s in SIDES:
                a=top+i*5.106
                b=min(y,a+5.106)
                if b-a<.08:continue
                g.box(0,a,s*1.367,wide*2+.187,.192,.191,RIM)
                g.span((-wide,a,s*1.367),(wide,b,s*1.367),.151,.159,HONEY)
                g.span((-wide,b,s*1.367),(wide,a,s*1.367),.164,.154,CAP,'join')
    for s in SIDES:g.box(0,y-.029,s*.772,wide*2+.437,.397,.376,HONEY)
    g.box(0,y-.053,0,wide*1.81,.173,2.658,NICKEL,tier='join')

def flight(yard,key,a,b,pylons,cover=False,moving=False,w=2.763):
    a,b=np.array(a),np.array(b)
    v=b-a
    angle=math.atan2(-v[0],v[2])
    mid=(a+b)*.5
    g=yard.open(key,*mid,angle)
    reach=math.hypot(v[0],v[2])
    start=np.array([0.,-v[1]*.5,-reach*.5])
    end=-start
    # The top chord protects a narrow inspection walkway. Segmented spans
    # follow the same grade all the way to the delivery pulley.
    conveyor(g,start,end,w,HONEY,cover=cover,drive=moving)
    for z in pylons:
        fraction=(z-a[2])/v[2]
        assert 0.<fraction<1.
        y=(fraction-.5)*v[1]
        mast(g.at(0,y,(fraction-.5)*reach),0.)
    offset=w*.5+.439
    g.span(start+[offset,-.223,0],end+[offset,-.223,0],.826,.161,TIN)
    g.span(start+[offset+.382,.792,0],end+[offset+.382,.792,0],.074,.089,HONEY,'join')
    for k in np.linspace(0,1,1+round(reach/2.29)):
        x,y,z=start+k*(end-start)
        g.box(offset+.382,y+.342,z,.052,1.063,.058,HONEY,tier='join')
        g.box(offset-.176,y-.385,z,1.054,.182,.113,CAP,tier='join')
    # Load and discharge hoods mask the turnaround of the live belt.
    for cap,s in [(start,1),(end,-1)]:
        h=g.at(*cap,a=0. if s>0 else PI)
        h.box(0,1.247,.481,w+.33,.182,2.98,HONEY)
        for t in SIDES:
            h.box(t*w*.531,.54,.475,.19,1.31,2.958,VERMILION)
        h.box(0,.485,-.93,w+.214,1.579,.168,HONEY,tier='join')
        h.box(0,.929,1.865,w+.352,.502,.128,RUBBER,tier='join')
    return g

def lip(yard):
    g=yard.open('face',-947.507,83.62,-748.12)
    g.pad(-.491,-3.324,14.73,10.779,3,.0,2.58)
    g.paving(.0,-6.852,11.948,7.694,FINE)
    for s in SIDES:
        stone_base(g,3.522*s,-.133,.944,8.678,1.132)
        for x in [-2.49,2.49]:
            g.ribbon([(x-.459*s,-11.451),(x-.445*s,-4.188)],.42,SCUFF,.052)
        g.box(3.536*s,1.311,.018,1.043,.416,8.791,STRIPE)
        rail(g,(3.543*s,1.527,.0),(3.543*s,1.527,3.81))
        stone_base(g,s*2.174,3.62,1.255,1.468,1.861)
        girder(g,s*2.172,3.612,1.862,3.266,.429,CAP)
        g.box(s*2.261,2.56,.0,.652,3.34,5.897,VERMILION)
        for j in range(6):
            g.box(s*2.498,2.459,-2.588+.989*j,.428,3.991,.174,HONEY,tier='join')
    chute(g,0,0,3.491,1.874,6.51,7.35,1.953,HONEY)
    ballast(6.27,6.964,g.at(0,5.361,0),.992,126,60)
    for x in np.linspace(-2.898,2.898,14):
        g.box(x,5.715,-1.215,.107,.232,4.633,CAP,tier='join')
    # Crushing jaws, flywheel and service access are visible from the bend.
    g.box(0,1.079,0,4.747,2.312,4.599,IRON,True)
    g.box(0,2.856,.045,4.44,2.695,5.543,CAP,True)
    drum(g,0,2.613,-1.053,1.096,5.431,VERMILION)
    for s in SIDES:
        g.tube((s*2.712,2.613,-1.053),(s*2.905,2.613,-1.053),1.242,HONEY,22,'join')
        g.tube((s*2.905,2.613,-1.053),(s*2.948,2.613,-1.053),.963,IRON,24,'join')
        g.tube((s*2.941,2.613,-1.053),(s*3.167,2.613,-1.053),.49,VERMILION,18,'join')
    g.at(a=PI).sign(0,3.029,2.891,4.172,.923,'ДРОБИЛКА   01',PALE,CAP)
    g.box(0,.293,-4.067,6.69,.783,.692,STRIPE,True,bev=.077)
    for x in np.arange(-2.61,2.62,1.286):
        g.at(x,.64,-4.058,tilt=pitch(-.572)).box(0,0,0,.468,.327,1.356,NICKEL,tier='join')
    g.live('screen',-.82,2.759,-2.811)
    # Loader scoops from the loose bench, clear of the summit tour.
    g.pad(16.913,-1.273,13.311,12.199,3,.13,2.245)
    g.prop('Digger',16.714,-.952,1.396)
    g.track([(24.,-8.74),(17.,-6.46),(13.,-4.731),(8.,-3.816)],2.97)
    ballast(4.743,6.211,g.at(6.99,-.036,-2.261),2.19,1451,48)
    g.collision(6.99,.351,-2.261,4.056,1.772,5.393)
    # Fall protection along the vehicle turning side of the tip.
    for x in [9.5,12.64,15.78,18.92,22.06]:
        g.box(x,.558,4.442,3.097,1.01,.653,CONCRETE,True,bev=.087)
        g.box(x,.841,4.442,3.12,.265,.677,STRIPE,tier='join')


def sorting(yard):
    g=yard.open('screen',-947.507,69.63,-587.36)
    # The covered bin straddles the original rack on shelf 205. The two
    # size fractions feed different drums but share a covered carriageway.
    for s in SIDES:
        z=s*11.367
        for t in SIDES:
            x=t*3.438
            k=g.bed(x,z)
            stone_base(g,x,z,1.52,1.836,k+.739)
            girder(g,x,z,k+.745,10.761,.523,HONEY)
            g.box(x,1.354+k,z,.626,1.697,.635,STRIPE,tier="join")
            g.span((x,4.823,z),(x,8.29,z-s*3.486),.414,.406,CAP)
            # Diagonals and gate reveal remain above 6 m over the road.
            f=g.at(x,0,0,t*PI*.5)
            if s<0:
                g.box(x,8.413,.0,.346,.37,23.69,VERMILION)
                g.box(x,10.393,.0,.38,.38,23.89,HONEY)
                for j in range(12):
                    start=-11.367+1.8945*j
                    f.span((start,8.462 if j%2 else 10.316,0.),
                           (start+1.8945,10.316 if j%2 else 8.462,0.),.222,.219,HONEY)
                    f.box(start,9.403,0,.146,2.073,.184,CAP,tier="join")
                    bolt(f,start,10.438,-.185)
                f.box(0,8.403,-.213,18.,.233,.392,RIM)
                f.box(0,8.107,-.216,11.878,1.178,.207,INK)
                f.at(a=PI).sign(0,8.107,.351,11.711,1.063,'02    /    СОРТИРОВКА',PALE,INK)
                f.box(0,7.452,-.226,12.473,.185,.366,STRIPE,tier='join')
        g.box(0,7.942,z,7.296,.51,.451,ZINC)
        g.box(0,10.361,z,7.691,.39,.513,HONEY)
        g.box(0,5.641,z,7.051,.299,.283,IRON)
        g.span((-3.479,1.158,z),(3.452,5.681,z),.204,.232,CAP)
        g.span((-3.479,5.681,z),(3.452,1.158,z),.183,.219,HONEY)
        g.collision(0,2.16,z,6.99,7.233,.243)
        tap=g.at(0,0,s*3.725)
        chute(tap,0,0,6.957,3.051,6.582,6.856,1.049,HONEY)
        tap.box(0,10.263,.0,6.609,.721,6.916,VERMILION)
        tap.box(0,6.381,.0,2.428,.412,2.362,CAP,tier='join')
        for side in SIDES:
            tap.box(1.321*side,6.303,0,.343,.414,2.566,ZINC,tier='join')
            tap.box(3.12*side,10.182,0,.632,.151,6.75,CAP,tier='join')
            tap.tube((1.24*side,6.414,1.34),(1.24*side,6.414,2.312),.139,IRON,10,'join')
        for x in [-2.836,2.836]:
            strip_light(g,x,7.901,3.511*s,1.095,HOT,.429)
        g.lamp(0,6.21,s*4.162,2.33,9.4,HOT)
        for t in np.linspace(-3.3,3.3,9):
            tap.box(0,10.958,t,6.726,.124,.172,IRON,tier='join')
    # Sliding deck over the perforated grading baskets. Eight isolation
    # springs support the inclined frame, flywheel outboard of the walk.
    g.box(0,11.508,-.46,5.236,.473,16.26,IRON)
    k=g.at(0,12.476,-.381,tilt=pitch(.085))
    for j in range(18):
        z=-7.19+.83*j
        k.tube((-2.34,0,z),(2.34,0,z),.235,NICKEL,8,'join')
    for s in SIDES:
        k.box(2.584*s,.0,0,.297,1.886,15.77,HONEY)
        k.box(2.79*s,.778,0,.186,.33,15.956,HONEY)
        k.box(2.793*s,-.744,0,.242,.195,15.951,VERMILION)
        for z in np.linspace(-6.97,6.97,6):
            k.box(2.748*s,.0,z,.28,1.687,.159,CAP,tier='join')
            k.tube((2.771*s,.02,z),(3.04*s,.02,z),.241,FOOT,10,'furnish')
        for j in [-5.95,-3.78,1.531,4.931]:
            for h in range(6):
                g.tube((2.62*s,10.682+h*.124,j),(2.62*s,10.745+h*.124,j),.284,AMBER,10,'furnish')
        g.box(3.387*s,10.579,-.437,1.521,.12,23.257,IRON)
        rail(g,(4.09*s,10.636,-11.762),(4.09*s,10.636,11.014))
        g.box(2.632*s,13.644,-.223,.247,.519,15.394,CAP,tier='join')
    drum(k,0,.14,-3.2,.768,6.378,VERMILION)
    motor(g,-3.371,11.313,-5.611)
    # Dust hoods are shorter than the screen; the rollers remain visible.
    for i in range(6):k.box(0,1.266,-5.223+1.939*i,5.744,.198,1.928,SHEET)
    for i in range(7):k.box(0,1.392,-6.183+1.939*i,5.911,.109,.131,TINEDGE,tier='join')
    g.box(0,13.539,-9.285,4.777,3.246,3.977,VERMILION)
    g.box(0,15.251,-9.285,4.962,.226,4.203,CAP)
    g.box(0,11.082,9.332,4.214,2.714,3.357,VERMILION)
    g.box(0,12.534,9.332,4.395,.204,3.674,IRON)
    for s in SIDES:
        ladder(g,3.399*s,g.bed(3.399*s,11.854),11.691,11.438,ZINC,True)
        g.span((3.45*s,10.593,-11.101),(2.489*s,14.686,-10.387),.292,.296,HONEY)
    g.box(0,12.167,-9.625,6.948,.465,.33,CAP)
    g.box(.0,9.445,10.179,3.201,1.629,3.521,CAP)
    g.live('screen',.0,11.733,-3.521)
    g.roof(0,0,7.331,18.096,8.39)

def terrace(yard):
    # Offset step at the transition from the steep downhaul to the
    # over-road span. A service landing looks out onto the haul road.
    g=yard.open('carriage',-970.25,34.09,-461.784)
    for s in SIDES:
        for t in SIDES:
            x,z=s*2.995,t*2.716
            k=g.bed(x,z)
            stone_base(g,x,z,1.658,1.579,k+.393)
            girder(g,x,z,k+.415,15.31,.397,CAP)
            for i in range(3):
                g.span((x,2.516+i*3.695,z),(x,6.212+i*3.695,-z),.192,.229,HONEY)
            g.box(x,9.743,0,.264,.337,5.783,VERMILION)
        g.box(0,13.544,s*2.721,7.993,.456,.343,IRON)
        g.box(0,6.816,s*2.721,6.212,.296,.345,IRON)
        g.span((s*2.981,.962,2.714),(0,6.791,2.714),.187,.258,HONEY)
        g.span((s*2.981,6.963,-2.712),(0,12.792,-2.712),.172,.237,HONEY)
        g.box(0,13.854,s*2.738,8.029,.146,1.12,NICKEL,tier='join')
        rail(g,(-3.922,13.951,s*3.194),(3.928,13.951,s*3.194))
        g.box(3.528*s,13.854,0,1.14,.146,5.238,NICKEL,tier='join')
        rail(g,(3.994*s,13.951,-3.215),(3.994*s,13.951,3.216))
        g.box(0,17.356,s*2.363,5.972,3.43,.272,REDROOF)
        g.box(2.976*s,16.354,0,.213,5.776,4.933,TIN)
        q=g.at(2.972*s,0,0,-s*PI/2)
        duct(q,0,16.156,.128,3.169,1.33,CAP)
    g.box(0,19.401,0,6.765,.366,5.872,IRON)
    g.box(.0,15.135,.0,4.256,2.666,4.375,CAP)
    g.box(0,13.678,0.,4.054,1.321,3.975,VERMILION)
    g.sign(0,17.234,2.57,5.28,1.882,'БД   /   03',INK,HONEY)
    g.collision(.0,2.431,2.722,5.81,7.431,.297)
    ladder(g,3.413,-.247,3.12,15.306,ZINC,True)
    g.live('motor',.0,13.945,.214)
    # Steel downfeed towards the load-out across the lower work road.
    # This span ends beyond the edge on the south side. It has no piers
    # or transverse bracing in the wheel paths of the "rut" event.


def bin_set(g):
    # Coarse and fine bunkers with fluted, welded skirt. A cross head
    # redirects the 03 descent into an uncovered ascending delivery apron.
    for s in SIDES:
        f=g.at(4.913*s,0,0)
        stone_base(f,0,0,9.441,10.691,.533)
        for x in [-3.737,3.737]:
            for z in [-3.736,3.736]:
                girder(f,x,z,.514,13.073,.448,VERMILION)
                f.box(x,1.169,z,.619,1.502,.637,STRIPE,tier="join")
            f.span((x,.836,-3.741),(x,6.461,3.741),.22,.25,CAP)
            f.span((x,.836,3.741),(x,6.461,-3.741),.22,.25,CAP)
            f.collision(x,2.117,0,.353,4.78,7.618)
            f.box(x,6.812,0,.361,.435,8.874,CAP)
            f.box(0,6.734,x,8.554,.412,.311,HONEY)
        chute(f,0,0,4.933,2.361,8.285,8.156,1.591,HONEY)
        f.box(0,9.248,0,8.312,3.973,8.166,REDROOF)
        for j in range(4):
            q=f.at(a=j*PI*.5)
            q.box(0,11.347,4.158,8.486,.329,.279,FAWN)
            for x in np.linspace(-4.056,4.056,8):
                q.box(x,9.271,4.14,.167,4.19,.297,RIM,tier='join')
        ballast(8.234,8.103,f.at(0,11.266,0),1.645,62+s,55)
        f.box(0,9.327,4.382,5.75,1.754,.123,INK,tier='join')
        f.sign(0,9.319,4.48,5.531,1.529,'Щ  05—20' if s<0 else 'Щ  20—40',PALE,INK)
        f.box(0,4.368,0,3.34,.631,3.373,IRON)
        for x in [-1.47,1.47]:
            f.tube((x,4.359,-1.453),(x,4.359,2.743),.148,ZINC,8,'join')
            f.box(x,4.301,2.586,.623,.648,.894,CAP,tier='join')
        f.collision(0,4.651,0,3.262,1.39,3.177)
        rail(g,(4.9*s-4.659,13.126,-3.996),(4.9*s+4.659,13.126,-3.996))
        g.box(4.917*s,13.052,-3.057,9.854,.174,2.003,IRON)
        g.box(s*9.234,12.973,.042,.974,.271,8.364,IRON)
        rail(g,(s*9.576,13.12,-4.031),(s*9.576,13.12,4.229))
        g.span((0,14.427,-.239),(s*5.623,12.893,-.239),1.541,1.356,VERMILION)
        g.span((0,10.991,4.733),(s*3.556,7.896,2.046),.627,.283,AMBER,'join')
    ladder(g,-9.244,.529,4.036,13.59,AMBER,True)
    g.box(0,14.861,0,4.756,4.546,5.236,CAP)
    g.box(0,17.386,0,4.983,.528,5.545,IRON)
    g.box(0,12.239,3.23,3.258,4.16,4.521,VERMILION)
    for s in SIDES:
        g.box(1.926*s,11.649,3.749,.38,4.48,3.624,HONEY)
        g.box(1.926*s,8.821,3.712,.38,4.1,.343,HONEY)
    g.box(0,10.568,3.189,3.298,.313,5.761,CAP)
    g.live('motor',.0,12.11,.53)

def transfer(yard):
    g=yard.open('bunker',-992.24,14.147,-287.071)
    bin_set(g)
    g.pad(0,0,19.098,11.767,3,0.,4.131)
    g.paving(0,0,19.23,11.621,FINE)
    for j in [-1,1]:
        g.track([(-4.88*j,3.68),(-4.93*j,10.561),(-5.422*j,17.99),(-6.878*j,22.64)],2.897)
        g.ribbon([(-4.983*j,2.74),(-5.42*j,12.218)],.376,SCUFF)
    # Settling tray and transfer encased in a steel enclosure. The
    # adjacent survey cabin and the active dump truck stay in their lots.
    f=g.at(10.24,-1.126,42.071)
    for s in SIDES:
        for t in SIDES:
            x,z=s*2.821,t*2.884
            k=f.bed(x,z)
            stone_base(f,x,z,1.19,1.386,k+.517)
            girder(f,x,z,k+.508,14.816,.428,CAP)
            f.span((x,5.776,z),(x,10.574,-z),.235,.243,HONEY)
        f.box(s*2.821,11.264,0,.342,.417,6.518,CAP)
        f.box(0,11.273,s*2.887,6.192,.382,.43,CAP)
        rail(f,(-3.597,11.61,3.418*s),(3.597,11.61,3.418*s))
        f.box(0,11.517,s*2.967,7.314,.192,1.056,IRON)
        f.box(s*3.136,11.513,0,.981,.176,5.107,IRON)
        rail(f,(s*3.528,11.61,-2.631),(s*3.528,11.61,2.631))
    f.box(0,13.952,0,5.643,4.878,5.397,REDROOF)
    f.box(0,16.573,0,6.174,.489,5.727,CAP)
    f.box(0,13.783,2.713,5.551,.617,.13,HONEY,tier='join')
    duct(f,-.829,15.175,2.71,2.756,1.197,IRON)
    ladder(f,-2.934,-.041,3.46,12.602,ZINC,True)
    # The moving line is supported over the inner curve, then the open
    # dump clearance is framed at the old canopy on the valley floor.
    g=yard.open('gantry',-946.8,15.051,-213.35,-1.8944)
    for u in [-10.07,10.07]:
        g.box(u,7.192,0,8.134,.665,3.662,VERMILION)
        g.box(u,6.889,0,3.332,.332,4.264,CAP)
        for z in [-1.901,1.901]:
            g.box(u,7.691,z,8.212,.188,.21,AMBER)
            for x in [-1.254,1.254]:
                v=u+x
                k=g.bed(v,z)
                stone_base(g,v,z,1.264,1.28,k+.477)
                girder(g,v,z,k+.452,7.218,.42,RIM)
                g.box(v,k+1.162,z,.611,1.569,.627,STRIPE,tier="join")
        g.box(u,7.421,.0,7.545,.218,3.321,IRON)
    g.box(.0,7.211,0.,17.397,.709,3.998,RIM)
    g.box(.0,8.347,0,9.357,2.246,3.982,REDROOF)
    g.box(-1.164,9.741,0,8.939,.708,4.159,CAP)
    for s in SIDES:
        z=s*1.873
        g.box(0,10.271,z,27.28,.197,.224,HONEY)
        g.box(0,10.578,z,27.644,.21,.705,CAP)
        for k in range(16):
            p=-13.365+1.67*k
            g.span((p,7.613 if k%2 else 10.376,z),(p+1.67,10.376 if k%2 else 7.613,z),.211,.209,HONEY)
            g.box(p,8.912,z,.138,3.15,.184,HONEY,tier='join')
        rail(g,(-13.627,7.552,z+s*.768),(13.627,7.552,z+s*.768))
        g.box(0,7.419,z+s*.354,27.193,.189,.974,IRON)
        g.box(0,7.142,s*1.737,12.143,.677,.286,CAP)
    for x in [-3.214,3.214]:
        g.box(x,5.994,0,2.113,.391,2.159,CAP)
        chute(g.at(x,0,0),0,0,6.462,1.562,4.457,3.294,.945,HONEY)
        strip_light(g,x,6.571,-1.81,2.161,COOL,.388)
    g.roof(0,0,26.341,5.367,6.886)
    g.lamp(0,6.294,0,2.21,9.988,HOT)
    for s in SIDES:
        side=g.at(0,0,0,PI*s*.5)
        side.box(.0,8.417,-13.751,5.286,1.735,.363,INK)
        side.at(a=PI).sign(.0,8.411,13.984,5.141,1.618,'ОТГРУЗКА',PALE,INK)
        q=g.at(0,0,0,PI if s<0 else 0.)
        for u in [-4.831,0.,4.831]:
            q.box(u,8.652,2.877,.155,1.297,.257,TINEDGE,tier='join')
            q.span((u,7.372,2.53),(u,8.139,2.978),.171,.161,RIM,'join')
        q.box(.0,8.753,3.073,11.929,1.498,.159,CAP)
        q.sign(.0,8.749,3.175,11.712,1.367,'КАРЬЕР   /   ЩЕБЕНЬ',PALE,CAP)
    g.live('motor',-4.264,8.168,-1.082)


def layup(yard):
    # The existing 9 m tipper parks under a high-end repair jib. The wash
    # trench drains to a separate settlement well, outside its turning arc.
    g=yard.open('undercarriage',-1065.78,13.029,-253.122,.013)
    g.pad(2.449,-1.371,32.175,20.233,2,.0,2.669)
    g.paving(2.518,-1.551,32.121,19.571,'9c886e10',.027)
    g.roof(1.194,-.952,19.138,16.664,8.617)
    for s in SIDES:
        side=s*6.002
        for z in [-9.181,-4.422,.643,5.996]:
            girder(g,side,z,-.11,8.974,.451,CAP)
            g.box(side,.784,z,.626,1.596,.657,STRIPE,tier="join")
            g.span((side,6.586,z),(side-s*2.35,8.607,z),.294,.346,RIM,'join')
            if s<0:truss(g,z,-6.196,11.947,8.655,.484,VERMILION,9,.77)
        g.box(side,8.837,-1.7,.382,.362,16.057,CAP)
        g.box(side,5.856,-1.566,.277,.294,16.116,CAP)
        g.box(side,6.915,-2.682,.177,2.032,13.231,REDROOF)
        for z in [4.176,-3.681]:
            strip_light(g,side-s*1.196,7.856,z,3.126,HOT,.836)
            g.box(side-s*1.196,8.664,z,3.421,.092,.128,CAP,tier='join')
        g.box(side,2.044,5.886,.872,1.016,.826,HONEY,tier='join')
        g.ribbon([(4.261*s,-7.2),(4.261*s,7.082)],.164,LINE)
        g.ribbon([(7.19*s,5.968),(7.19*s,8.728)],.289,SCUFF)
    g.box(-6.07,1.207,-2.852,.335,2.528,13.112,FOOT,True)
    g.box(-6.068,3.984,-5.24,.19,3.001,8.592,TIN,True)
    g.box(3.065,1.912,-9.434,18.963,4.118,.511,FOOT,True)
    g.box(3.058,6.473,-9.44,18.961,5.634,.247,SHEET)
    for z in [-9.45,-1.69,5.993]:girder(g,11.834,z,-.14,8.986,.433,CAP)
    g.box(11.869,4.194,-3.866,.365,8.829,11.327,REDROOF,True)
    # Maintenance hoist on two runways, travelling chain block and yellow
    # trolley beam. The hook remains outboard of the parked equipment.
    for x in [-4.842,4.842]:
        g.box(x,7.071,-1.519,.453,.451,16.778,IRON)
        for z in [-9.181,-4.422,.643,5.996]:
            g.box(x*1.093,6.78,z,1.689,.294,.311,IRON,tier='join')
    g.box(0,7.454,1.364,10.44,.523,.641,HONEY)
    g.box(3.892,7.178,1.368,1.297,.858,1.212,VERMILION,tier='join',bev=.06)
    g.sign(-1.266,7.444,1.72,2.485,.412,'5 т   /    06',INK,HONEY,False)
    for x in [3.724,4.014]:g.tube((x,6.834,1.371),(x,4.926,1.371),.029,WIRE,6,'join')
    drum(g,3.871,4.871,1.371,.243,.279,HONEY,False)
    g.band([(3.871,4.756,1.374),(3.871,4.415,1.374),(3.914,4.314,1.374),
            (4.064,4.297,1.374),(4.141,4.447,1.374)],.049,CAP,8,'furnish')
    f=g.at(2.97,9.842,-1.436,tilt=pitch(-.062))
    f.box(0,0,0,20.741,.244,17.177,REDROOF)
    for x in np.linspace(-10.031,10.031,24):
        f.box(x,.132,0,.098,.093,17.234,VERMILION,tier='join')
    for s in SIDES:f.box(0,-.179,s*8.599,20.962,.627,.277,CAP)
    g.box(3.,8.882,6.33,19.129,.771,.312,RIM)
    g.box(6.798,8.39,6.624,10.051,1.392,.134,CAP)
    g.sign(6.76,8.39,6.754,9.855,1.207,'РЕМОНТ   /   САМОСВАЛЫ',PALE,CAP)
    g.lamp(-.13,7.74,.841,2.69,11.273,HOT)
    for i in range(3):
        q=g.at(7.633+1.619*i,0,-6.836)
        q.tube((-.59,1.255,0),(.59,1.255,0),1.221,RUBBER,20,'join',False)
        q.tube((-.611,1.255,0),(.611,1.255,0),.551,WIRE,20,'join',False)
        for s in SIDES:
            q.tube((s*.582,1.255,0),(s*.637,1.255,0),1.22,RUBBER,20,'join',False,1.09)
            q.tube((s*.637,1.255,0),(s*.655,1.255,0),1.09,'34333206',20,'join',False,.712)
            q.tube((s*.655,1.255,0),(s*.595,1.255,0),.712,RUBBER,20,'join',False,.538)
        for k in range(24):
            b=q.at(0,1.255,0,tilt=pitch(k*TAU/24))
            b.box(.0,1.208,0,1.216,.153,.151,'36302b06',tier='furnish',bev=.029)
    g.collision(9.244,1.211,-6.835,5.13,2.489,2.527)
    rack(g.at(10.871,0,-2.715,-PI*.5),3.24,.847,2.384)
    g.collision(10.871,1.177,-2.715,.847,2.359,3.241)
    grate(g,.0,6.865,10.451,.581)
    pipe(g,[(-6.699,9.287,-8.351),(-6.79,1.694,-8.351),
            (-7.149,.456,-8.342),(-7.519,.379,-8.34)],.117,IRON)
    g.tube((-8.644,.043,-8.349),(-8.644,.294,-8.349),1.026,CAP,16,'join')
    g.tube((-8.644,.188,-8.349),(-8.644,.309,-8.349),.861,ZINC,16,'join')
    for x in [-10.06,-7.073]:bollard(g,x,.0,-7.448,1.153)
    # The southern apron opens onto the original loop at either end. The
    # two-leg track avoids the other parked tipper and the assay cabin.
    pts=[(-1122.,-238.031),(-1115.7,-237.818),(-1109.,-238.271),(-1099.,-240.121),
         (-1084.,-238.146),(-1063.,-236.875),(-1047.,-237.032),
         (-1034.,-240.106),(-1024.,-241.147),(-1016.,-237.87),
         (-1012.4,-232.734),(-1011.4,-222.784),(-1008.663,-212.271),(-1002.08,-205.228)]
    p=[(x+1065.78,y-13.029,z+253.122) for (x,z),y in zip(pts,[13.01]*10+[13.04,13.18,13.406,13.577])]
    haul(g,p,8.558,3,3.874,'af8f6315',.016)
    g.ribbon([(-4.178,6.),(-5.264,11.623),(-7.371,15.284),(-12.172,18.)],.612,SCUFF)
    g.track([(0.,4.747),(-1.439,10.17),(-4.711,13.412),(-11.67,16.145)],2.934)
    yard.path("Tipper",[*ROADS['shelf'][:3],*[g.plan(x,z) for x,y,z in p],*ROADS['shelf'][16:19]],8.932)

def inspect_load(yard):
    # Reuse the old scales turnaround on the next ledge for aggregate
    # samples and a chain link walkway overlooking the valley floor.
    g=yard.open('assay',-1117,34.586,-427)
    g.pad(0,1.3,25.17,10.918,3,0.,1.915)
    g.paving(0,1.112,24.857,10.421,FINE)
    for u in [-5.142,5.142]:
        for t in [-3.411,3.411]:girder(g,u,t,-.2,5.103,.269,VERMILION)
        g.box(u,5.041,0,.273,.382,7.717,RIM)
        g.box(.0,5.033,u*.671,11.438,.294,.313,RIM)
    g.box(0,5.264,0,12.631,.221,8.117,TIN)
    g.at(a=PI).sign(.0,4.771,3.71,7.29,1.034,'КОНТРОЛЬ   /   ПРОБЫ',INK,FAWN)
    strip_light(g,.0,4.711,.0,3.213,HOT,.62)
    watch(g.at(8.692,0,1.711,PI*.5),6.668,4.326,3.249,VERMILION,1.103)
    g.track([(-17.841,-8.679),(-12.573,-3.05),(-8.447,-.123),(-1.,-.092),(1.2,.0),
             (5.074,-1.545),(8.291,-4.11),(14.334,-10.07)],3.013)
    g.box(.0,.214,5.724,25.829,.639,.477,CONCRETE,True)
    rail(g,(-12.89,.52,5.724),(12.861,.52,5.724),HONEY)
    for i in range(3):
        x=-10.328+i*2.091
        g.box(x,.491,3.733,1.912,1.162,2.213,VERMILION,True)
        ballast(1.784,2.104,g.at(x,1.042,3.734),.425,61+i,16)
    for u in [-10.56,-8.52,-6.38]:
        g.at(a=PI).sign(-u,.615,-2.571,1.379,.503,'Щ   /   17',PALE,CAP)
    g.roof(0,0,11.461,8.112,4.925)
    # Control at the bottom, facing loaded vehicles before the turn up to
    # the industry road. The small side apron is never a mandatory stop.
    f=yard.open('weighout',-1115.041,13.012,-252.63,.442)
    f.pad(1.767,.117,17.914,7.194,3,.0,1.)
    f.track([(-12.883,7.638),(-6.421,6.37),(2.47,6.381),(13.414,8.829)],2.896)
    f.ribbon([(-6.848,3.831),(-3.467,3.641),(3.497,3.641),(8.252,3.887)],.204,WHITE)
    f.at(-1.831,0.,-2.474,PI).sign(.0,2.006,.0,4.213,.863,'ТЕХКОНТРОЛЬ',PALE,CAP)
    f.box(-3.632,.439,-3.027,3.112,1.069,1.,TIN,True,tier='join')
    duct(f.at(-3.632,0,-3.559,PI),0,.543,0,2.921,.80,IRON,6)
    pipe(f,[(-5.131,.623,-3.05),(-5.841,.622,-3.05),(-5.859,3.219,-3.043),(-5.879,3.516,-.456)],.122,ZINC)
    f.box(-1.904,3.681,-.591,6.841,.316,3.672,REDROOF)
    f.paving(1.552,.0,17.073,6.939,FINE)
    watch(f.at(-1.885,0,-.624),6.614,3.493,3.174,CAP,1.066)
    f.sign(-1.956,2.994,1.293,6.51,.693,'ВЫЕЗД   /   ПРОВЕРКА',PALE,CAP)
    f.box(.0,3.539,1.394,13.722,.174,4.773,HONEY)
    for x in [-5.342,5.781]:
        girder(f,x,1.592,-.129,3.494,.178,CAP)
        bollard(f,x,0,2.388,1.161)
    strip_light(f,-1.794,3.215,2.712,3.354,COOL,.24)
    f.arrow(-7.109,6.868,1.479,.808)
    f.arrow(5.021,6.817,1.539,.817)
    f.box(7.161,.469,-.383,2.199,1.136,1.185,VERMILION,True,bev=.1)
    f.box(7.133,1.078,-.386,2.272,.084,1.189,TIN,tier='join')
    pipe(f,[(5.786,2.827,1.462),(6.361,2.877,1.518),(6.454,1.181,.065)],.048,WIRE)

def build(yard):
    lip(yard)
    flight(yard,'feed',(-947.507,86.484,-744.93),(-947.507,84.176,-596.776),
           [-731.26,-702.321,-676.735,-648.815,-617.117],False,True)
    sorting(yard)
    flight(yard,'down',(-947.507,79.849,-577.331),(-970.25,50.419,-461.784),
           [-555.955,-528.698,-503.242,-480.592],True)
    terrace(yard)
    flight(yard,'low',(-970.25,47.631,-461.784),(-992.24,29.551,-287.071),
           [-449.597,-416.018,-388.436,-357.275,-328.816,-305.212],False,True)
    transfer(yard)
    flight(yard,'raise',(-992.24,25.734,-283.245),(-982.,27.284,-245.),
           [-265.232],False,True,2.911)
    flight(yard,'send',(-982.,25.564,-245.),(-946.8,24.462,-213.35),[],True)
    layup(yard)
    inspect_load(yard)
    # Lay the merged road through the loading bay on the grade of the
    # original quarry loop. Keep the loose material either side intact.
    yard.fair([(-1017.,13.305,-204.),(-1007.,13.501,-203.706),
               (-1002.,13.594,-203.81),(-995.,13.733,-203.94),
               (-986.,13.919,-204.68)],6.55,3.575)
    # A shallow rut in the original shelf crossed the sampling apron.
    # Feather only the approach. Sand still accepts wheel displacement.
    yard.fair([(-1158.,35.32,-439.721),(-1167.,35.249,-438.96),
               (-1173.,35.168,-438.34),(-1177.,35.146,-437.94),
               (-1182.,35.153,-437.31),(-1186.,35.181,-436.8),
               (-1194.,35.327,-435.72)],5.015,2.786)
    p=ROADS['shelf']
    for name,i,j in [('Load',8,30),('LowerBelt',43,62),('Sampling',63,79),('Screen',196,213),('Bench',279,296)]:
        yard.path(name,p[i:j],10.986)
