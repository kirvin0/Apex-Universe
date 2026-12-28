"""Southern portal. The original roadside snow cabinet remains visible.
The station occupies the outside of the bend, behind the existing rail.
A lane from the spire leads to the wing wall. The upper return gives
a driver an overlook with the road visible through the bottom of the glass.
"""
from parts import *

SLATE='645e5801'
PINE='304e4d07'
ROOF='373e4102'
BLUSH='a14d3207'
DULL='4b515307'
FAN='76858802'
RUST='9f553b02'
QUARTZ='aaa19301'

def blade_housing(f,x,y,z,r):
    # Recessed, double annulus. Pitched vanes in the shadow of a galvanized
    # louvre, central bearing, plenum bell and mounting tabs.
    q=f.at(x,y,z)
    q.box(0,0,-.214,2.24*r,2.238*r,.39,PINE,tier='join',bev=.066)
    q.tube((0,0,-.144),(0,0,.056),1.054*r,CAP_COLOUR,28,'join')
    q.tube((0,0,.042),(0,0,.068),.975*r,INK,28,'join')
    q.tube((0,0,.05),(0,0,.281),.969*r,FAN,32,'join',False)
    q.tube((0,0,.265),(0,0,.307),.97*r,IRON,32,'join',False,1.016*r)
    q.tube((0,0,.302),(0,0,-.042),1.021*r,CAP_COLOUR,32,'join',False,1.064*r)
    q.tube((0,0,.041),(0,0,.268),.179*r,RUST,16,'join')
    q.tube((0,0,.257),(0,0,.285),.116*r,IRON,12,'furnish')
    for i in range(10):
        b=q.at(tilt=roll(TAU*i/10.))
        pts=[(-.063,.17,.174),(.068,.176,.107),(.32,.865,.106),(-.019,.927,.262)]
        b.face([(a*r,h*r,u) for a,h,u in pts],FAN,tier='join')
        bolt(b,0,1.04*r,.19,.037)
    for k in range(-5,6):
        a=k*.137*r
        b=math.sqrt(r*r*.916-a*a)
        q.box(a,0,.34,.018,b*2,.022,IRON,tier='furnish')
        q.box(0,a,.34,b*2,.018,.022,IRON,tier='furnish')
    for u in SIDES:
        v=q.at(tilt=roll(PI*.251*u))
        v.box(0,0,.348,.056,1.987*r,.047,ZINC,tier='join')

CAP_COLOUR='424b4d02'

def pressure(f):
    # Air handling in the short end wall nearest the tunnel. Return ducts
    # run along the slope and enter behind the original portal headwall.
    g=f.at(28.973,-.689,-10.567,PI*.5)
    g.box(.0,2.591,-2.638,8.925,5.958,5.722,SLATE,True)
    g.box(.0,5.633,-2.643,9.264,.413,6.042,QUARTZ)
    for s in SIDES:
        blade_housing(g,s*2.087,3.349,.365,1.629)
        g.box(s*4.196,2.47,.412,.448,5.497,.723,CEMENT)
        g.box(s*2.153,.793,.501,3.863,1.569,.489,DULL,tier='join')
        duct(g,s*2.149,.81,.751,3.314,.977,IRON,6)
        g.box(s*4.468,2.773,-2.327,.13,4.683,5.158,QUARTZ,tier='join')
    g.sign(.0,5.633,.435,8.286,.427,'Т  01      /      ВЕНТИЛЯЦИЯ',PALE,PINE)
    g.live('motor',.0,2.783,1.16)
    for i in range(2):
        x=30.41+i*2.341
        y=2.697+i*1.378
        z=-3.648-i*1.394
        pipe(f,[(x,y,-7.047),(x,y,z),(11.763,y,z),(10.13,y,-1.84),(9.573,y,1.261)],.574,FAN,16)
        for t in (12.887,16.523,20.33,24.152,27.761):
            f.tube((t-.05,y,z),(t+.051,y,z),.617,ROOF,16,'join')
            if i==0:
                fy=f.bed(t,z)
                f.box(t,(fy+3.558)*.5-.226,z-1.812,.246,3.962-fy,.288,IRON,True)
                f.box(t,y-.774,z-.766,.289,.326,2.782,IRON,tier='join')
                f.span((t,y-1.872,z-1.822),(t,y-.744,z+.224),.172,.138,IRON,'join')
                f.box(t,3.343,z-1.478,.347,.247,1.275,IRON,tier='join')
    # Catchment chute beneath the pipe rack; water runs down to the road
    # gully, not over the entrance. The dark runout follows natural grade.
    f.ribbon([(28.056,-5.514),(19.13,-6.663),(10.453,-6.665),(9.671,-12.289),
              (9.312,-24.19),(8.941,-32.842)],.814,DRAIN,.065)
    for x in np.linspace(13.13,27.59,6):
        grate(f,x,-6.058,2.379,.631)
    for z in np.linspace(-29,-9.6,6):
        q=f.at(9.647,0,z,PI*.5)
        grate(q,.0,0.,2.746,.731)
    for s in SIDES:
        g.box(3.21*s,.238,1.323,.236,.617,1.146,QUARTZ,True,bev=.054)
    rail(g,(-3.251,.47,1.681),(3.251,.47,1.681),ZINC)
    g.collision(0,.881,1.648,6.49,1.31,.153)

def gallery(f):
    # Back wall and stepped granite wing walls. The air plant and road
    # service share a headbeam and a clear, uphill-facing working roof.
    g=f.at(36.046,-1.18,-26.134,PI*.5)
    g.pad(0,1.831,21.98,12.479,2,0.,1.761)
    g.paving(0,3.06,22.017,10.223,PATCH,.036)
    g.box(0,3.309,-4.131,22.231,8.498,.693,SLATE,True)
    for s in SIDES:
        g.box(s*10.926,2.992,.442,.699,7.218,9.573,SLATE,True)
        g.box(s*10.911,6.599,1.029,.891,.318,10.612,QUARTZ)
        for t in range(4):
            q=g.at(10.855*s,0,1.475*t+4.239)
            h=6.131-t*1.226
            q.box(0,h*.5-.439,0,.826,h+.88,1.501,CEMENT,True)
            q.box(0,h,0,.937,.232,1.507,QUARTZ)
            q.box(-.416*s,.619,0,.161,.143,.281,IRON,tier='join')
        g.box(0,6.481,s*4.401,22.762,.286,.35,SLATE)
        for t in (-8.423,-3.924,.674,5.168,9.618):
            g.box(t,3.017,-3.651,.436,6.394,.377,CEMENT,tier='join')
    # A thin copper edge over an in-situ concrete slab steps out over
    # two deep individual reveals. Equipment is visible through the first.
    g.box(0,6.308,-.03,22.674,.426,9.477,QUARTZ)
    g.box(0,6.384,5.19,22.693,.329,1.553,CEMENT)
    g.box(0,6.429,5.989,22.761,.386,.216,RUST)
    for i in [-10.65,-4.816,1.699,10.529]:
        g.box(i,3.011,4.084,.716,6.341,.819,CEMENT,True,bev=.074)
        g.span((i,3.614,4.072),(i,6.232,5.816),.254,.344,CAP_COLOUR,'join')
        g.box(i,1.09,4.439,.771,1.829,.19,STRIPE,tier="join")
        g.box(i,5.992,.2,.381,.443,8.461,CEMENT,tier='join')
    for t in np.linspace(-10.2,10.2,9):
        g.box(t,6.614,.372,.113,.139,9.644,SLATE,tier='join')
    g.box(0,6.678,-.31,21.817,.138,8.48,PATCH[:6]+'01')
    g.box(0,6.783,4.134,22.343,.384,.273,CEMENT)
    for s in SIDES:
        g.box(10.996*s,6.85,-.173,.358,.318,8.737,CEMENT)
        drain(g,10.191*s,4.612,.29,6.47)
    # First bay closed, behind the tracks. The foreman's side has a real
    # glass corner. The plough is parked behind a striped service stop.
    g.box(-7.661,2.561,3.984,5.333,5.393,.286,PINE,True)
    door(g,-7.662,.017,4.172,4.748,4.561,PINE)
    g.box(-4.77,3.017,-.153,.223,6.115,8.663,SLATE,True)
    g.box(-1.643,5.7,4.103,16.954,1.042,.415,PINE)
    g.box(5.656,3.071,2.317,9.205,6.353,.374,SLATE)
    g.box(6.221,.564,3.506,7.998,1.313,1.468,CEMENT,True)
    shopfront(g,6.136,4.153,1.196,8.085,3.415,6,DULL)
    g.collision(6.144,3.44,4.125,8.282,4.41,.236)
    desk(g,4.627,.272,3.11,3.247)
    duct(g,8.521,2.653,2.518,2.627,1.158,IRON)
    g.sign(-1.344,5.667,4.384,11.419,.897,'СЛУЖБА   ПЕРЕВАЛА',PALE,PINE)
    for s in [-7.664,-1.548,5.816]:
        strip_light(g,s,5.868,5.051,2.976,HOT,.351)
    strip_light(g,-1.493,5.417,-1.016,3.158,HOT,.731)
    g.lamp(-1.437,5.121,1.131,1.802,7.94,HOT)
    # Convertible snow blade on its quick-coupler, hydraulic push links
    # and two marker wands. This is a true recess, not a tunnel entrance.
    p=g.at(-1.526,.018,1.227,-.128)
    for s in SIDES:
        p.tube((s*.986,.932,-1.83),(s*1.417,.79,.002),.131,CAP_COLOUR,10,'join')
        p.tube((s*.879,.651,-1.927),(s*.894,.733,-1.142),.186,RUST,10,'join')
        p.box(1.952*s,.937,.114,.131,1.928,.371,CAP_COLOUR,tier='join')
        p.box(1.982*s,1.793,.211,.045,2.078,.043,BLUSH,tier='join')
        p.box(1.978*s,2.841,.227,.098,.386,.122,HOT,tier='join')
    for j in range(9):
        t=(j-4)*.125
        a=p.at(0,.957+t*1.718,t*t*1.107,tilt=pitch(t*1.17))
        a.box(0,0,0,4.271,.234,.136,HONEY if j>0 else IRON,tier='join')
    p.box(0,.113,.231,4.323,.252,.171,IRON)
    for i in range(12):bolt(p,-1.909+i*.34,.132,.335)
    p.box(.0,.708,-1.827,2.176,.767,.267,RIM,tier='join')
    p.collision(0,.865,-.662,4.369,2.12,2.287)
    rack(g.at(-3.926,0,-.781,PI*.5),3.49,.936,2.396)
    g.collision(-3.926,1.234,-.781,.933,2.424,3.512)
    # Road wash and dry grit loading hoses are pinned to visible outlets.
    for x in [-9.7,-5.337,.893]:
        bollard(g,x,.023,5.417,1.07,True,BLUSH)
    for x in [-8.44,-5.151,-2.892,2.136,7.565]:
        grate(g,x,6.73,2.513,.602)
    g.track([(-7.297,4.294),(-7.341,9.26),(-8.641,12.933),(-11.796,15.224)],2.61)
    g.roof(-2.992,1.19,14.611,8.524,6.176)

HONEY='d5882707'
RIM='252b2c02'


def overlook(f):
    # A cantilever on the old maintenance alignment. A low crash upstand
    # protects the exposed edge. Keep its top below the view from a coupe.
    p=f.at(32.43,1.321,-46.482)
    p.pad(0,0,14.618,13.973,2,0.,1.736)
    p.paving(0,0,14.517,13.887,PATCH,.035)
    p.box(-7.203,-2.047,-1.067,.763,4.728,12.269,SLATE,True)
    p.box(-7.169,.277,-1.064,.837,.143,12.312,QUARTZ,tier='join')
    for t in range(5):
        z=(t-2)*2.979-.979
        p.box(-7.656,-2.134,z,.49,4.232,.627,CEMENT,tier='join')
        p.box(-7.662,.017,z,.631,.183,.788,QUARTZ,tier='join')
        p.box(-6.775,.164,z,.116,.169,.823,HONEY,tier='join')
        p.box(-7.971,-1.03,z,.161,.223,.213,INK,tier='join')
        p.tube((-8.27,-1.12,z),(-7.869,-.983,z),.102,ZINC,8,'join')
    # The lower handrail is open along the sightline. Snow poles are
    # outside the marked stalls. The returns are tall on the cut side.
    for sign in SIDES:
        z=7.*sign
        length=5.823 if sign<0 else 14.639
        x=-7.206+length*.5
        p.box(x,-1.612,z,length,4.082,.481,SLATE,True)
        p.box(x,.349,z,length,.191,.595,CEMENT,tier='join')
        rail(p,(-7.222,.383,z),(x+length*.5,.383,z),ZINC)
        p.collision(x,.891,z,length,1.19,.166)
        for i in (-6.89,-1.881):
            p.tube((i,.386,z),(i,2.273,z),.074,BLUSH,8,'join')
            for j in range(4):p.tube((i,1.11+.301*j,z),(i,1.25+.301*j,z),.081,PALE,8,'join')
    for i in range(4):
        t=i*3.59-5.277
        p.box(7.481,-.459,t,.639,2.457+i*1.126,3.654,CEMENT,True)
        p.box(7.481,.782+i*.563,t,.794,.221,3.662,QUARTZ)
        p.box(7.138,.363,t,.098,.187,.241,CAP_COLOUR,tier='join')
    parking(p,-3.124,.865,3,3.672,6.237,-PI*.5,c='d7d4be11')
    for t in (-2.807,.865,4.537):
        p.box(-6.135,.129,t,.251,.227,1.791,RIM,True,tier='join',bev=.032)
        for a in SIDES:p.box(-6.006,.161,t+.454*a,.017,.106,.272,HONEY,tier='join')
    # Monument on the approach side. The silhouette is legible from below.
    q=p.at(-3.374,.086,-6.878,PI)
    q.box(0,1.249,0,3.672,1.801,.619,PINE,True,bev=.093)
    q.sign(0,1.265,.314,3.539,1.603,'ПЕРЕВАЛ',PALE,PINE)
    q.box(.0,2.288,.0,3.961,.186,.807,QUARTZ)
    for x in (-1.463,1.463):q.box(x,1.196,0,.074,2.196,.734,BLUSH,tier='join')
    p.track([(3.067,-8.514),(3.477,-5.611),(2.694,-1.573),(.864,.575),(-2.906,.911)])
    for z in np.linspace(-5.84,5.84,5):grate(p,6.376,z,.551,2.217)
    # Access steps to the service door are recessed behind the wing.
    s=p.at(-8.04,.0,7.302)
    p.box(-7.659,-1.741,6.136,1.176,3.376,2.369,SLATE,True)
    p.box(-7.988,-.179,6.177,1.608,.376,2.214,QUARTZ,True)
    rail(p,(-8.735,.0,5.064),(-8.735,.0,7.308),PINE)
    for k in range(14):
        s.box(.0,-1.672-.088*k,.151+.299*k,1.69,3.122-.176*k,.321,CEMENT,tier='join')
    rail(s,(-.792,-.074,.042),(-.792,-2.493,4.169),PINE)
    rail(s,(.792,-.074,.042),(.792,-2.493,4.169),PINE)
    s.collision(.0,-1.419,2.084,1.73,3.253,4.23)

def road(f,yard):
    from east import marker
    link=[(12.41,-8.852,-145.71),(12.48,-8.13,-125.),(12.69,-7.77,-116.01),
          (12.093,-6.98,-106.),(9.912,-5.717,-93.),(9.804,-4.631,-80.),
          (12.843,-3.779,-69.),(15.381,-3.045,-59.),(19.24,-2.239,-47.),
          (20.335,-1.631,-41.),(20.647,-1.294,-36.),(20.716,-1.193,-32.8),(20.81,-1.18,-18.)]
    haul(f,link[:12],7.146,3,3.116,'776d6015',.017)
    f.ribbon([(15.441,-55.15),(18.487,-44.71),(19.512,-38.716)],.765,SCUFF)
    rise=[link[5],(15.637,-4.13,-76.13),(22.402,-3.097,-72.071),(28.92,-1.722,-67.248),
          (33.805,-.426,-61.844),(35.047,.777,-56.722),(35.268,1.321,-53.277),(35.54,1.321,-48.612)]
    haul(f,[(18.82,-4.081,-74.158)]+rise[2:],7.733,3,3.78,'776d6015',.019)
    # Match the two tangents at the fork, then climb at a continuous
    # grade under the apron instead of stepping off a flat toe.
    # Snow-clearing trucks use a broom-finished strip on the steep
    # switchback. The gravel shoulders, fork and unsurfaced service road
    # remain loose. Carry the grade smoothly through the tightest arc.
    strip=yard.fair([(-706.367,267.37,-1384.947),(-707.664,268.001,-1392.51),
               (-709.111,268.511,-1396.533),(-710.368,269.099,-1399.922),
               (-712.399,270.501,-1407.772),(-712.686,271.163,-1411.61),
               (-712.343,271.792,-1415.046),(-711.203,272.384,-1418.04),
               (-709.272,272.971,-1421.313),(-707.753,273.292,-1423.766),
               (-705.817,273.445,-1426.421),(-702.241,273.431,-1430.547)],
               4.912,3.376,curve=True,bed=2)
    # Set out slab joints in the same world coordinates as the grade.
    plan=strip[:,[0,2]]
    axis=np.gradient(plan,axis=0)
    cross=axis[:,[1,0]]*[1,-1]/np.linalg.norm(axis,axis=1)[:,None]
    road=Form(f.zone,np.zeros(3),np.eye(3))
    for j in range(-3,4):
        road.ribbon(plan+.701*j*cross,.702,'968e7d10',.049,.896)
    for k in range(1,len(plan)-1,4):
        a,b=plan[k],cross[k]*2.437
        road.ribbon([a-b,a+b],.048,'4e463911',.064,.658)
    for s in SIDES:
        road.ribbon(plan+2.297*cross*s,.09,'dacc9c11',.062,.992)
        road.ribbon(plan+.908*cross*s,.285,TRACK,.073,.884)

    f.track([(10.,-80.),(15.637,-76.13),(22.402,-72.071)])
    f.pad(20.337,-27.5,17.119,23.431,2,-1.18,2.74)
    f.pad(13.266,-17.32,4.63,3.187,2,-.796,1.23)
    f.paving(20.334,-27.47,16.912,23.11,PATCH,.039)
    f.track([(20.326,-41.748),(20.354,-37.175),(19.689,-29.139),
             (20.69,-25.125),(23.493,-22.836),(27.152,-22.553)])
    # Finished grade at the approach sign and the fork is 265.28 m
    # and 270.28 m respectively. Keep the footing below the swept apron.
    marker(f,19.762,-100.711,-2.984,'↑    Т  01','',4.166,1.288,PINE,fill=.971)
    q=f.at(18.367,-1.773,-67.993,PI-.322)
    q.box(0,.813,0,.175,3.044,.164,IRON,True)
    q.box(0,2.051,.032,2.802,.913,.141,ZINC)
    q.sign(0,2.053,.112,2.746,.849,'←   ВИД    P',PALE,PINE)
    q.box(0,1.262,.032,2.802,.675,.141,ZINC)
    q.sign(0,1.265,.112,2.736,.606,'Т  01   →',PALE,PINE)
    for t,level in [(0.,263.603),(19.217,264.807),(64.04,269.362)]:
        # Snow stakes stand on the downhill edge of the service road,
        # never in the flare where it meets the spur.
        x=7.712 if t<58 else 7.954
        z=-133.73+t
        y=level-f.o[1]
        f.tube((x,y-.78,z),(x,y+1.543,z),.068,RUST,8,'join')
        f.tube((x,y+.84,z),(x,y+1.18,z),.072,PALE,8,'join')
    def coords(v):return [f.plan(x,z) for x,y,z in v]
    yard.path('Portal',[*ROADS['pass'][463:466],f.plan(-6.43,-151.317),f.plan(-2.282,-147.554),f.plan(6.962,-143.454),
                      f.plan(11.267,-137.32),*coords(link[1:-1]),f.plan(20.771,-20.221)],7.317)
    yard.path('Spur',[*ROADS['spire'][5:2:-1],f.plan(16.481,-141.278),f.plan(13.68,-134.726),
                      *coords(link[1:-1]),f.plan(20.41,-24.138)],7.15)
    yard.path('Alpine',[*coords(link[1:5]+rise),f.plan(35.291,-43.117)],7.394)

def build(yard):
    f=yard.open('portal',-647.606,272.104,-1441.839,-2.461)
    road(f,yard)
    gallery(f)
    pressure(f)
    overlook(f)
    for x,z in SNOW_STEMS:yard.transplant('stump',x,z)


SNOW_STEMS=[(-715.62, -1401.46), (-710.19, -1405.1), (-709.88, -1394.99), (-709.27, -1429.21), (-709.01,
        -1412.39), (-708.51, -1400.44), (-707.77, -1419.83), (-699.18, -1400.05), (-698.22,
        -1413.62), (-694.39, -1432.73), (-693.59, -1419.46), (-691.19, -1422.4), (-690.96,
        -1414.1), (-687.5, -1435.51), (-686.16, -1424.05), (-684.02, -1424.85), (-683.03,
        -1434.88), (-682.82, -1448.21), (-681.0, -1439.38), (-680.59, -1427.78), (-677.76,
        -1439.74), (-675.6, -1428.93), (-675.42, -1434.44), (-675.31, -1442.59), (-669.95,
        -1444.71)]
