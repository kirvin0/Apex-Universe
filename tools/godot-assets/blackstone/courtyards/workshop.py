"""The active bay keeps its survey point, 4.7 m posts, slab and trigger.
A public forecourt faces Freight. Behind the open service drive is the
shared fleet yard. The wash rack is for the concrete trucks' discharge
gear, off the through line. It isn't another public wash stop."""
from parts import *
from casting import JAMB

BLUE='305e7907'
ENAMEL='35597205'
SKIN='c1c4bc05'
EDGE='b63e2307'
MID='6e777607'

def locker(f,w=2.35,h=1.09,col=EDGE):
    f.box(0,h*.5,0,w,h,.665,col,tier='join',bev=.044)
    f.box(0,h+.029,.0,w+.056,.091,.698,NICKEL,tier='join')
    for s in SIDES:
        f.box(s*w*.221,.562*h,.338,w*.384,.737*h,.041,dark(col,.69),tier='furnish')
        for i in range(5):
            y=(.268+.141*i)*h
            f.box(s*w*.22,y,.368,w*.378,.129*h,.068,col,tier='furnish')
            f.box(s*w*.22,y+.038,.409,w*.347,.032,.066,ZINC,tier='bolt')
        f.tube((s*w*.393,.09,.13),(s*w*.393,.09,.315),.124,RUBBER,8,'furnish')
    f.box(.0,h*.564,.353,.054,h*.73,.112,IRON,tier='furnish')

def winder(f,r=.341,high=2.443,col=EDGE):
    # Retractable hose and a pistol grip. A thin second ridge separates
    # the guide from the housing at a glance down the length of the wall.
    q=f.at(0,high,0.)
    q.box(0,.035,.16,.41,.437,.269,NICKEL,tier='furnish')
    for z in [.31,.54]:q.tube((0,0,z),(0,0,z+.059),r,col,12,'furnish')
    q.tube((0,0,.37),(0,0,.541),.81*r,RUBBER,12,'furnish')
    q.tube((0,0,.551),(0,0,.641),.394*r,IRON,10,'furnish')
    q.tube((0,0,.638),(0,0,.683),.217*r,ZINC,8,'bolt')
    q.band([(r*.782,0,.443),(r*.761,-.25,.443),(.251,-.64,.467),(.323,-1.,.452),
           (.299,-1.318,.383),(.211,-1.45,.42),(.096,-1.493,.442),(-.012,-1.423,.431),(-.23,-1.,.483)],.029,RUBBER,6,'furnish')
    q.box(-.227,-.919,.476,.133,.283,.093,col,tier='furnish')
    q.tube((-.23,-.81,.477),(-.365,-.666,.417),.044,ZINC,8,'bolt')

def twin_post(f):
    for s in SIDES:
        q=f.at(s*3.,0,0,s*PI/2)
        q.box(0,1.966,0,.764,4.031,.422,BLUE,True,bev=.066)
        q.box(0,.064,0,1.121,.189,.887,IRON,tier='join')
        for x in SIDES:
            q.box(.341*x,2.053,.221,.112,3.98,.242,AMBER,tier='join')
            q.tube((.255*x,.092,.218),(.255*x,3.879,.218),.054,ZINC,8,'furnish')
            q.span((.25*x,.124,.255),(1.605*x,.127,.852),.177,.139,IRON,'join')
            q.tube((1.605*x,.132,.852),(1.605*x,.218,.852),.138,RUBBER,10,'furnish')
            for z in SIDES:bolt(q,.44*x,.117,.459*z)
        q.box(.0,2.093,.218,.261,3.67,.048,INK,tier='join')
        q.box(.0,.36,.282,.801,.362,.266,AMBER,tier='join',bev=.051)
        q.box(.0,2.197,.294,.13,.644,.036,STRIPE,tier='furnish')
        q.box(s*.438,1.539,-.022,.19,.621,.326,AMBER,tier='furnish')
        for j,c in enumerate([GREEN,CARMINE,INK]):
            q.tube((s*.48,1.38+j*.149,.112),(s*.48,1.38+j*.149,.176),.046,c,8,'bolt')
        q.band([(-.282,2.4,-.23),(-.282,4.114,-.224),(-.29,4.223,-.519),(-.295,4.229,-1.591)],.059,RUBBER,6,'furnish')
        f.paving(1.05*s,0,.41,8.35,'34363811',.042)
        f.paving(1.05*s,0,.21,4.18,'28292811',.047)
    f.box(0,4.04,0,6.42,.275,.666,BLUE,tier='join')

def toolboard(f,w=2.812):
    f.box(0,1.966,-.308,w,1.484,.152,BLUE,tier='join')
    f.box(0,2.644,-.151,w+.118,.132,.451,IRON,tier='join')
    f.box(0,2.595,-.029,w-.16,.062,.15,COOL,tier='join')
    for i in range(10):
        x=(i-4.5)*(w-.236)/10
        a=.451+.042*i
        f.box(x,2.383,-.224,.09,.09,.112,INK,tier='furnish')
        f.box(x,2.36-a*.5,-.129,.042,a,.066,ZINC,tier='bolt')
        for m in SIDES:
            f.span((x,2.391-a,-.119),(x+.062*m,2.283-a,-.132),.039,.042,NICKEL,'bolt')
    for i in range(4):f.box(-1.+i*.65,1.181,.091,.412,.153,.369,AMBER if i%2 else MARINE,tier='furnish')

def service(f):
    f.roof(0,0,10.096,12.681,4.588)
    f.box(0,4.768,0,11.169,.277,13.441,TIN)
    f.box(0,4.589,0,10.29,.138,12.745,SKIN)
    for x in [-4.711,.0,4.711]:
        f.box(x,4.972,0,.153,.169,13.378,MID,tier='join')
    for s in SIDES:
        # Preserved post and slab dimensions. Open doors from both roads.
        q=f.at(0,0,s*6.37,0 if s==1 else PI)
        q.box(0,4.996,.054,11.219,1.439,.462,ENAMEL)
        q.box(0,4.374,.284,11.196,.115,.162,COOL,tier='join')
        q.box(0,5.755,.074,11.268,.115,.682,ZINC,tier='join')
        q.box(-3.976,4.98,.281,1.594,1.147,.162,EDGE)
        q.sign(-3.976,4.945,.389,1.293,.916,'01',PALE,EDGE,False)
        q.sign(.862,4.961,.318,7.284,.943,'АВТОСЕРВИС' if s==1 else 'ВЫЕЗД    /    ЦЕХА',PALE,BLUE,False)
        for t in SIDES:
            q.box(t*4.32,1.906,-.074,1.735,4.86,.466,ENAMEL,True)
            q.box(t*4.377,.712,-.064,1.773,1.862,.517,JAMB,tier='join')
            q.box(t*4.352,1.661,.208,1.763,.184,.078,EDGE,tier='join')
            q.box(t*4.719,3.209,.208,.169,1.633,.271,IRON,tier='join')
            q.box(t*4.719,3.218,.351,.098,1.575,.073,HOT,tier='join')
            q.box(t*3.527,2.016,-.481,.179,4.238,.197,ZINC,tier='join')
            q.box(t*3.507,4.176,-2.523,.157,.161,4.277,ZINC,tier='join')
            q.tube((t*3.423,4.159,-.474),(t*3.686,4.159,-.474),.176,IRON,8,'furnish')
            q.box(t*4.311,2.096,-.341,1.566,.139,.174,EDGE,tier='join')
            for i in range(3):q.box(t*4.306,.34+i*.52,-.348,1.495,.056,.158,ZINC,tier='furnish')
        door(q,0,-.025,.169,6.713,4.007,BLUE,True)
        q.sign(4.086,2.446,.236,.997,.596,"4 м",INK,PALE)
        grate(q,0,.718,5.452,.33)
        q.ribbon([(-2.324,.12),(-2.414,3.176),(-3.384,5.707)],.135,LINE,.049)
        q.ribbon([(2.324,.12),(2.414,3.176),(3.384,5.707)],.135,LINE,.049)
        # Work wall. High transom sees light, not another fake black window.
        q=f.at(4.866*s,0,0,s*PI/2)
        q.collision(0,2.019,0,12.326,4.888,.329)
        q.box(0,1.149,0,12.56,2.997,.318,SKIN)
        q.box(0,4.153,0,12.56,1.063,.318,SKIN)
        shopfront(q,0,.034,2.648,12.61,.969,9)
        q.box(0,.368,.14,12.56,.924,.117,BLUE,tier='join')
        q.box(0,1.049,.135,12.56,.128,.105,EDGE,tier='join')
        q.box(0,2.623,.119,12.56,.155,.322,NICKEL,tier='join')
        for z in (-4.7,4.7):
            girder(f,4.68*s,z,-.064,4.599,.349,BLUE)
            f.span((s*4.697,3.274,z),(s*3.309,4.378,z),.14,.155,ZINC,'join')
        q.box(.0,4.876,-.597,13.43,1.742,.322,ENAMEL)
        for x in [-4.477,-1.512,1.516,4.48]:q.box(x,4.166,.238,.187,.61,.283,IRON,tier='join')
        for i,x in enumerate([-3.142,-.175,2.91]):
            locker(q.at(x,0,.669),2.513,1.044,EDGE if i!=1 else INK)
            if i==(0 if s<0 else 2):toolboard(q.at(x,0,.637),2.473)
            else:
                q.box(x,2.32,.293,1.986,.448,.312,dark(BLUE),tier='furnish')
                for t in SIDES:q.box(x+t*.478,2.312,.463,.875,.341,.074,BLUE,tier='furnish')
            winder(q.at(x+1.236,0,.208),.244,2.428,AMBER)
        q.collision(0,.483,.669,8.886,1.217,.651)
        pipe(q,[(-6.238,3.994,.203),(5.738,3.994,.203),(5.738,.027,.207)],.061,EDGE)
        for z in [-3.759,-1.348,1.414,3.802]:
            strip_light(f,s*1.781,3.908,z,2.129,COOL,.151)
        f.lamp(s*1.767,3.699,.122,2.567,6.878,COOL)
        q.box(0,5.025,-.72,13.185,.173,.371,IRON,tier='join')
    twin_post(f)
    for t in [-4.716,.0,4.716]:
        f.box(0,4.446,t,9.582,.188,.339,IRON,tier='join')
        f.box(0,4.34,t,9.803,.082,.424,BLUE,tier='join')
    for t in [-2.338,2.338]:
        p=f.at(0,0,t)
        p.box(0,4.987,0,1.628,.492,1.466,IRON,tier='join')
        p.tube((0,5.056,0),(0,5.647,0),.626,ZINC,12,'join')
        p.tube((0,5.492,0),(0,5.833,0),.813,MID,12,'join',True,.687)
        p.tube((0,5.679,0),(0,5.864,0),.552,INK,12,'furnish')
        for j in range(4):p.at(a=.785398*j).box(0,5.884,0,1.167,.04,.031,NICKEL,tier='furnish')
    for x in [-4.419,4.419]:
        for j in range(-4,5):f.box(x*.652,4.911,j*1.433,5.301,.071,.089,NICKEL,tier='join')
    f.track([(-12.,24.607),(-6.49,22.052),(-2.868,18.271),(-.851,14.48),(.011,11.16),(.011,2.),(.011,-14.79),(.47,-19.09),(1.68,-22.3),(2.569,-23.8)])
    f.paving(0,10.616,7.716,7.735,'aaa59810',.024)
    f.paving(0,-11.316,7.716,9.826,PAVING,.025)
    f.arrow(0.,11.674,PI,1.08)
    f.box(-5.4,2.676,6.41,.46,5.563,.487,IRON,True)
    f.box(-5.4,.175,6.41,1.007,.491,1.173,JAMB,True,bev=.067)
    f.box(-5.4,5.631,6.41,.293,1.733,1.538,BLUE)
    f.box(-5.4,6.577,6.41,.378,.281,1.683,COOL)
    for t in SIDES:
        p=f.at(-5.4,0,6.41,-t*PI/2)
        p.sign(0,5.592,.161,1.404,1.377,'01',PALE,BLUE,False)
        p.box(.0,4.742,.151,1.53,.174,.086,EDGE,tier='join')


def casings(f,n=5,h=2,s=.385,tyres=None):
    span=s*.857
    w=n*span+.249
    top=.277+h*(2*s+.232)
    f.collision(0,top*.47,0,w,top+.176,s*2.176)
    for k in SIDES:
        f.box(0,.01,k*s*.71,w,.192,.141,MID,tier='join')
        for d in SIDES:
            f.box(.48*w*d,top*.5,k*s*.71,.102,top,.107,BLUE,tier='join')
            f.box(.48*w*d,.082,k*s*.71,.197,.193,.196,IRON,tier='furnish')
        for j in range(h+1):f.box(0,.189+j*(2*s+.232),s*k*.71,w,.149,.128,AMBER,tier='join')
    for j in range(h):
        y=.229+j*(2*s+.232)
        for k in SIDES:f.span((k*w*.483,y,-s*.71),(-k*w*.483,y+2*s+.22,-s*.71),.059,.063,IRON,'furnish')
        for i in range(n):
            pos=f.at((i-.5*(n-1))*span,y+s*.845,0.,PI/2)
            if tyres is None:wheel(pos,0,0,0,s,span*.812)
            else:tyres.append(pos)
    f.box(0,top-.038,0,w+.28,.166,2.*s+.285,TIN,tier='join')

def tyre_room(f):
    # A two-bay store built against the end of the service hall. Old
    # articulated doors face the inner court, public side is a glazed bench.
    q=f.at(-12.012,0,-.056)
    q.box(0,1.763,0.,13.185,4.479,12.363,'838a8105',True)
    q.box(0,.216,0,13.314,1.036,12.519,CEMENT)
    q.box(0,4.217,0,13.616,.548,12.834,BLUE)
    q.box(0,4.533,0,13.695,.116,12.964,ZINC,tier='join')
    q.box(0,2.964,6.52,13.386,.179,1.842,IRON)
    for x in [-5.996,-2.62,.813,4.178,6.246]:
        q.box(x,2.964,6.763,.085,.202,1.296,MID,tier='join')
        q.span((x,2.999,7.236),(x,3.664,6.128),.065,.077,ZINC,'join')
    q.sign(-.611,3.569,6.248,8.658,.761,'ШИНЫ    /    СКЛАД    02',PALE,BLUE)
    q.box(-1.309,1.536,6.491,7.943,2.334,.741,INK)
    shopfront(q,-1.309,6.948,.664,8.026,1.982,6,BLUE)
    for i in range(7):
        wheel(q,-4.59+i*1.082,1.748,6.688,.439,.184)
        q.box(-4.59+i*1.082,1.249,6.784,.778,.078,.243,IRON,tier='furnish')
    personnel(q,4.296,.0,6.212,BLUE)
    q.collision(-1.31,1.274,6.569,8.18,2.882,.77)
    q.box(-1.314,.225,6.564,8.151,.818,.917,CEMENT)
    q.box(-1.314,.649,6.597,8.297,.113,1.127,IRON,tier='join')
    for x in (-5.891,2.747,5.882):
        q.box(x,1.962,6.158,.44,4.208,.578,PALE)
        q.box(x,.146,6.238,.567,.796,.598,CEMENT,tier='join')
    for x in (-3.431,3.313):
        back=q.at(x,0,-6.212,PI)
        door(back,0,-.071,0.,4.217,3.369,BLUE)
        flood(back,0,3.91,.236,1.426,COOL)
        for s in SIDES:back.box(s*2.569,1.832,.05,.391,4.145,.414,JAMB,tier='join')
    q.box(0,4.136,-7.557,13.964,.274,3.697,SKIN)
    q.box(0,3.971,-9.434,14.015,.263,.175,BLUE,tier='join')
    for x in (-6.345,.0,6.224):
        q.span((x,3.896,-9.309),(x,2.511,-6.212),.142,.158,NICKEL,'join')
        q.box(x,3.936,-7.717,.193,.267,3.39,NICKEL,tier='join')
    q.paving(0.,-9.002,13.812,5.774,PAVING,.027)
    grate(q,0,-9.761,5.761,.461)
    u=q.at(-6.632,0,0,PI/2)
    bins=[]
    for x in (-3.813,.0,3.913):casings(u.at(x,0,.659),8,3,.435,bins)
    wheel(f.repeat('tyre_bin',bins),0.,0.,0.,.435,.302)
    u.box(0,3.943,1.143,12.974,.175,3.116,SKIN)
    u.box(0,3.871,2.778,13.142,.266,.148,EDGE,tier='join')
    for x in (-5.878,5.911):
        girder(u,x,2.567,-.041,3.912,.204,BLUE)
        drain(u,x*.923,2.551,-.05,3.937,.305)
    for x in [-4.,-2.,0.,2.,4.]:
        u.span((x,2.921,.286),(x,3.819,2.293),.117,.124,MID,'join')
        u.box(x,3.816,1.187,.192,.189,2.882,MID,tier='join')
    for x in [-6.65,6.65]:q.box(x,4.639,0,.18,.246,12.913,MID,tier='join')
    pipe(q,[(-6.514,3.178,-5.998),(-6.514,4.673,-5.998),(-2.127,4.704,-5.998),(-1.976,4.704,-3.583)],.124,ZINC)
    q.box(-1.237,4.967,-2.967,2.654,.907,1.385,MID,tier='join')
    duct(q,-1.237,4.994,-2.27,2.079,.586,IRON,4)

def trucks(yard,f):
    # Shelter over the EXISTING trailer at 1. Three-point access from west.
    p=SITES['Flatbed'][1]
    t=yard.open('fleet',p[0],p[1],p[2],p[3])
    t.pad(0,0,11.878,22.129)
    t.paving(0,0,11.798,22.,'9c998f10',.026)
    t.roof(0,0,11.792,19.624,6.64)
    t.box(0,6.935,0,11.651,.242,20.338,SKIN)
    for x in [-5.698,5.698]:
        q=t.at(x,0,0,PI/2 if x<0 else -PI/2)
        q.box(.0,6.511,.044,20.279,.747,.212,BLUE)
        q.box(.0,6.886,.151,20.519,.155,.095,PALE,tier='join')
        q.box(.0,6.719,-.351,19.481,.282,.916,IRON)
        for z in (-8.925,-3.033,3.033,8.925):
            girder(q,z,.0,-.023,6.617,.442,BLUE)
            q.span((z,4.753,.0),(z,6.181,-1.631),.146,.225,NICKEL,'join')
        if x<0:
            q.box(0,3.217,-.164,17.844,6.617,.215,ENAMEL,True)
            q.box(0,1.11,-.16,18.181,2.657,.303,CEMENT,tier='join')
            radiator(q,-.134,2.079,.161,3.282,2.36)
            q.box(0,3.99,.645,5.273,.213,1.838,MID,tier='join')
            for j in (-6.114,5.995):duct(q,j,4.12,-.024,4.853,2.673)
            q=q.at(a=PI)
            rack(q.at(-5.116,0,.935),4.879,1.083,3.561)
            casings(q.at(2.176,0,.951),6,2,.557)
            winder(q.at(6.675,.358,.353),.484,2.831,AMBER)
            pipe(q,[(-8.,4.911,.426),(4.458,4.911,.426),(4.458,.224,.426)],.124,EDGE)
    for i,z in enumerate((-8.925,-3.033,3.033,8.925)):
        truss(t,z,-5.672,5.672,5.842,.0,MID,7,.863)
        strip_light(t,0,5.601,z,4.71,COOL)
        if i==3:t.sign(.352,6.354,z+.186,9.723,.981,'ПОЛУПРИЦЕПЫ    /    03',INK,AMBER)
    t.lamp(0,5.436,.0,2.287,10.36,COOL)
    for s in SIDES:
        t.paving(2.183*s,.0,.194,21.775,LINE,.049)
        t.box(5.647*s,6.672,10.224,.487,.364,.415,MID,tier='join')
    # Chute rinse station. The angled shield directs slurry into the
    # sediment trap beside the tanks. Keep the vehicle lanes through here.
    q=f.at(13.13,0,-33.886)
    q.pad(0,1.113,10.489,22.75)
    q.paving(0,1.149,10.422,22.689,'777b7510',.032)
    q.box(0,2.061,-8.483,10.329,4.949,.559,CEMENT,True)
    q.box(0,4.506,-8.322,10.625,.246,.977,BLUE,tier='join')
    for s in SIDES:
        u=q.at(4.959*s,0,-3.007,PI/2*s)
        u.box(.0,1.838,0.,11.448,4.79,.396,'87a5a909',True)
        u.box(.0,.491,0.,11.52,1.583,.669,JAMB,tier='join')
        for x in [-5.515,-1.883,1.883,5.515]:
            u.box(x,2.136,.0,.266,4.992,.853,BLUE)
            u.box(x,1.095,.0,.411,2.655,.93,STRIPE,tier='join')
        u.box(.0,4.319,.0,11.632,.27,.68,MID)
        u.box(.0,3.909,.714,11.61,.163,2.469,SKIN)
        pipe(u,[(-4.936,.18,.531),(-4.936,3.664,.531),(5.,3.664,.531)],.113,BLUE)
        for j in (-3.713,.0,3.86):
            winder(u.at(j,0,.286),.322,2.564,AMBER)
            u.tube((j,2.64,.498),(j,3.657,.497),.049,ZINC,6,'furnish')
            strip_light(u,j,3.638,1.101,1.719,HOT)
        q.paving(s*2.133,.65,.208,15.92,WHITE,.046)
        q.box(s*3.393,.148,-.472,.346,.469,13.946,CEMENT,True)
        for z in [-6.862,-1.273,4.31]:q.box(s*3.393,.393,z,.341,.054,.966,AMBER,tier='furnish')
    grate(q,0,-4.763,6.275,.78)
    grate(q,0,4.443,6.275,.78)
    q.paving(0,-1.086,4.436,6.721,'575a5311',.046)
    q.sign(0,3.443,-8.176,7.951,.914,'СМЕСИТЕЛИ   /   ПРОМЫВКА',PALE,BLUE)
    for j in [-2.716,.0,2.716]:
        q.box(j,1.365,-7.726,2.374,2.367,1.362,MID,True)
        duct(q,j,1.922,-7.029,1.837,.755,IRON,5)
    q.track([(0.,-2.),(.1,5.211),(.794,10.784),(2.719,14.031),(6.387,16.333),(13.7,17.62)])
    parking(f,20.785,-5.269,4,3.743,6.833)
    f.pad(20.8,-5.232,16.614,7.528)
    f.paving(20.8,-5.269,16.417,7.429,'8e8d8410',.026)
    for i in range(4):
        x=15.161+i*3.743
        f.box(x,.073,-8.171,1.853,.225,.272,IRON,True,tier='join',bev=.066)
        for s in SIDES:f.box(x+s*.612,.197,-8.171,.287,.056,.25,AMBER,tier='furnish')
    for x in (12.715,28.88):
        bollard(f,x,0,-8.934,1.005,True,BLUE)
    f.box(12.715,1.691,-8.934,.109,3.476,.127,ZINC,True)
    f.sign(12.715,3.141,-8.914,1.229,1.086,"P",PALE,BLUE)
    f.ribbon([(13.11,-1.224),(26.173,-1.224),(29.814,-2.698),(32.546,-6.226)],.113,LINE,.046)
    f.arrow(8.29,11.373,PI,.961)
    f.arrow(8.523,-.773,-PI/2,.848)

def build(yard):
    f=yard.open('repair',-782.,24.,403.,-.01)
    service(f)
    tyre_room(f)
    trucks(yard,f)
    yard.path('Repair',[f.plan(.0,-29.),f.plan(.0,-15.),f.plan(.0,0),f.plan(.0,14.),f.plan(.0,25.)],5.42)
