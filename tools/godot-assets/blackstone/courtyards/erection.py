"""Blackstone extension. Keep the two P2 easements, the long-span transfer
level, beams above Jump, tower and handling equipment. The new eastern cut
is stepped into a real knoll. A 6 m rack carries the same factory wall units
seen in bay 17 and a half-height mezzanine behind the finished elevation."""
from parts import *
from casting import stock, element, PANEL, JAMB, CODE

YELLOW=AMBER
SIDE='61757d05'
FOIL='b8894207'
SHUTTER='ba732807'
COFFEE='6d483708'

def stool(f,h=6.8,top=True):
    f.collision(0,h*.5-.071,0,.837,h+.652,.837)
    f.box(0,0.,0,1.127,.551,1.127,JAMB,tier='join',bev=.081)
    f.box(0,h*.5,0,.743,h,.743,PANEL)
    for y in (.402,h*.5,h-.72):
        f.box(0,y,0,.764,.106,.768,JAMB,tier='furnish')
        for s in SIDES:
            f.box(.379*s,y,0,.029,.155,.261,IRON,tier='bolt')
            f.box(0,y,.379*s,.261,.155,.029,IRON,tier='bolt')
    for s in SIDES:
        f.box(0,h-.743,s*.535,.611,.319,.481,JAMB,tier='join')
        f.box(s*.537,h-.743,.0,.486,.319,.611,JAMB,tier='join')
        f.box(s*.381,1.023,0,.052,1.415,.716,STRIPE,tier='join')
        f.box(0,1.023,s*.381,.719,1.415,.051,STRIPE,tier='join')
    if top:
        for i in SIDES:
            for j in SIDES:f.tube((i*.193,h-.124,j*.193),(i*.193,h+1.184,j*.193),.026,OXIDE,6,'furnish')

def shutter(q,h=3.2,w=1.263,c=SHUTTER):
    q.box(0,h*.5,.0,w,h,.119,BOARD,tier='join')
    for x in [-w*.478,.0,w*.478]:
        q.box(x,h*.5,.086,.091,h,.124,c,tier='furnish')
    for y in np.arange(.112,h,.693):
        q.box(0,y,.116,w,.106,.126,c,tier='join')
        for s in SIDES:
            q.box(s*w*.253,y,.193,.165,.143,.06,NICKEL,tier='furnish')
            bolt(q,s*w*.253,y,.267,.052)

def cages(q,w=1.235,h=3.839):
    for x in np.linspace(-w/2,w/2,4):
        for s in SIDES:
            q.tube((x,-.197,s*w*.5),(x,h,s*w*.5),.03,OXIDE,6,'furnish')
    for y in np.arange(.2,h,.393):
        for s in SIDES:
            q.box(s*w*.5,y,0,.039,.037,w,RUBBER,tier='furnish')
            q.box(0,y,s*w*.5,w,.037,.039,IRON,tier='furnish')

def loading(yard):
    # Directly beneath the original trolley, local +X of the tower model.
    c=yard.open('extension',-1331.,24.,1247.,.06)
    f=c.at(24.4,0,0.)
    # Flatten the building, not the road above it. Finite-width backfill
    # follows the retained banks while retaining approaches to the old decks.
    f.pad(0,7.452,27.772,42.731,3,0.,5.74)
    f.pad(-.428,34.401,31.54,16.554,3,0.,7.14)
    f.pad(17.469,9.,12.342,12.434,3,0.,6.384)
    # Section retaining the north bank, walls stepping down in 1.7 m lifts.
    q=f.at(0.,0.,-13.29)
    q.box(0.,3.584,0.,26.5,8.181,.635,JAMB,True)
    q.box(0,7.779,0.,26.952,.266,1.212,CEMENT)
    q.box(0,6.273,0.,26.8,.417,1.008,PANEL)
    for x in range(-12,13,3):
        q.box(x,3.717,.466,.465,8.032,.672,PANEL)
        q.box(x,1.329,.632,.731,2.978,.671,CONCRETE,tier='join')
        for y in [2.474,4.809,6.808]:
            q.box(x,y,.812,.425,.541,.058,IRON,tier='furnish')
            q.tube((x,y,.844),(x,y,.961),.134,NICKEL,8,'furnish')
    pipe(q,[(-12.832,.078,.773),(-12.832,1.773,1.05),(12.687,1.773,1.05),(12.687,.0,.888)],.129,IRON)
    for x in [-9.121,3.021,9.188]:
        q.box(x,1.839,1.011,.417,.526,.43,OXIDE,tier='join')
    for x in [-8.59,.0,8.59]:grate(q,x,1.524,7.593,.422)
    rail(q,(-13.351,7.895,.475),(13.351,7.895,.475),IRON,.073)
    for s in SIDES:
        t=f.at(s*13.15,0,-13.019,PI/2*s)
        for i in range(5 if s==-1 else 3):
            h=((5,4,3,2,1) if s==-1 else (5,4,3))[i]*1.627
            x=s*(2.975+5.959*i)
            t.box(x,h*.5-.213,0,5.977,h+.528,.721,JAMB,True)
            t.box(x,h+.061,0,6.021,.239,1.082,PANEL)
            for k in (-2.716,.0,2.716):
                t.box(x+k,h*.497,.426,.364,h+.216,.498,PANEL)
                t.box(x+k,.403,.679,.397,.843,.166,AMBER,tier='join')
            for j in np.arange(1.,h,1.62):t.box(x,j,.355,5.661,.078,.158,IRON,tier='furnish')
            rail(t,(x-2.962,h+.176,.075),(x+2.942,h+.176,.075),IRON,.061)
    # Four panels across. Three finished and a skeleton on the loading side.
    # No solid across a visually open bay below the mezzanine.
    roof=f.at(0,6.8,0)
    f.roof(0.,0.,24.472,24.417,6.381)
    f.paving(.0,.0,24.144,24.314,PAVING,.028)
    f.pad(.0,.0,24.32,24.39)
    for x in [-12.,0.,12.]:
        for z in [-12.,0.,12.]:
            p=f.at(x,0,z)
            stool(p,13.606 if z<11. or x<-.5 else 6.804)
            p.box(.0,6.08,.0,1.167,.646,1.132,JAMB)
            p.box(.0,6.445,.0,1.229,.177,1.212,IRON,tier='join')
            if z>=11.:
                p.sign(0.,3.182,.394,.687,.787,{12.:'D3',0.:'D2',-12.:'D1'}[x],PALE,MARINE)
                p.box(.0,2.681,.388,.668,.136,.112,AMBER,tier='join')
    for x in (-12.,0.,12.):
        f.box(x,6.289,.0,.663,.735,23.911,JAMB)
        f.box(x,6.616,.0,.86,.216,24.58,CONCRETE)
    f.collision(0.,6.539,0.,24.34,.754,24.344)
    # Hollow-core panels, top gaps and end bearings visible from below.
    b=f.repeat('cores',[f.at(-10.499+i*3,0,z) for z in (-6.,6.) for i in range(8)])
    b.box(.0,6.559,.0,2.976,.46,11.882,PANEL)
    for u in (-1.432,1.432):b.box(u,6.33,0,.085,.089,11.805,JAMB,tier='join')
    for s in SIDES:
        b.box(0,6.723,s*5.952,2.963,.132,.179,CONCRETE,tier='join')
        for k in range(-3,4):
            b.tube((k*.384,6.472,s*5.846),(k*.384,6.472,s*5.971),.109,IRON,8,'furnish')
    for z in (-12.,.0,12.):
        f.box(.0,6.131,z,24.21,.659,.494,JAMB)
        f.box(.0,5.765,z,24.319,.148,.673,IRON,tier='join')
        for x in [-6.,6.]:
            strip_light(f,x,5.504,z,3.657,HOT)
            if z==0:f.lamp(x,5.268,z,2.216,10.368,HOT)
    f.sign(6.,4.885,12.275,8.613,1.237,'МОНТАЖ   D   /   ПАНЕЛИ',INK,AMBER)
    for x in [2.546,9.452]:f.box(x,5.532,12.274,.132,.652,.128,IRON,tier='join')
    facade=f.at(0,0,12.383)
    for x in [-9.,-3.,3.,9.]:element(facade.at(x,6.482,0),x in (-9.,3.),False)
    rail(roof,(.342,.073,12.375),(11.825,.073,12.375))
    # Bay D2 is where the trolley is setting the next length of spandrel.
    f.box(0,13.13,0,24.395,.691,.702,JAMB)
    f.box(0,13.186,-12.,24.362,.692,.708,JAMB)
    for x in (-12.,0.,12.):
        f.box(x,13.246,-5.917,.694,.666,12.692,PANEL)
    rig=f.at(.0,27.24,0.)
    rig.tube((0.,-1.11,0),(.0,.484,.0),.087,WIRE,8)
    rig.tube((0.,-1.26,-.168),(.0,-1.26,.168),.247,YELLOW,10)
    rig.box(0.,-2.674,0.,4.322,.265,.255,YELLOW)
    for s in SIDES:
        rig.tube((0.,-1.315,0),(s*1.806,-2.628,0),.047,IRON,8)
        rig.tube((s*1.776,-2.709,0),(s*1.776,-4.579,.0),.052,WIRE,8)
        rig.box(1.776*s,-4.65,.0,.278,.215,.414,AMBER,tier='join')
    rig.box(0,-5.027,0,5.862,.571,.507,PANEL)
    element(rig.at(0,-5.029,.0))
    # Fitted bays to the north side. Work still in progress at both ends.
    for z in [-6.,0.,6.,12.]:
        if z>0:continue
        f.box(0,9.951,z,24.293,.337,.466,JAMB)
    for x in [-9.,-3.,3.,9.]:
        f.box(x,10.114,-6.,5.979,.294,11.78,PANEL)
        f.box(x,13.596,-6.,5.974,.251,11.685,CONCRETE)
        f.box(x,13.745,-6.,5.973,.087,11.639,'746a6307',tier='join')
        for h in [6.8,10.2]:
            t=f.at(x,h,-12.265,PI)
            t.box(0.,.528,.0,5.985,1.213,.327,SIDE)
            t.box(0.,2.941,.0,5.984,.862,.287,SIDE)
            shopfront(t,0,.014,1.164,5.887,1.356,4,IRON)
            t.box(0,1.126,.218,5.956,.118,.368,NICKEL,tier='join')
            t.box(0,1.706,-4.997,4.418,3.412,.266,CEMENT)
            t.box(.0,.42,-2.106,2.632,.85,1.137,'947c5608',tier='join')
        f.box(x,13.956,-12.297,5.983,.681,.314,SIDE)
        f.box(x,14.319,-12.297,6.065,.124,.547,ZINC,tier='join')
    for s in SIDES:
        v=f.at(s*12.248,0,0,-s*PI/2)
        for x in [3*s,9*s]:
            for y in [6.8,10.2]:
                v.box(x,y+.427,0,5.996,1.048,.364,SIDE)
                v.box(x,y+2.924,0,5.988,1.071,.341,SIDE)
                shopfront(v,x,.0,y+.975,5.946,1.391,4)
                v.box(x,y+.969,.225,5.981,.144,.454,NICKEL,tier='join')
                v.box(x,y+1.736,-3.636,.551,3.398,7.161,JAMB)
            v.box(x,13.897,.0,5.997,.635,.447,SIDE)
            v.box(x,14.221,.0,6.053,.168,.556,NICKEL,tier='join')
            element(v.at(-x,6.462,.191),s>0)
        v.box(.0,13.716,-6.,.179,.939,12.873,IRON)
        drain(v,1.03*s,.2,.3 if s==1 else 6.75,13.813,.413)
        rail(v,(-11.928*s,6.827,.0),(-.352*s,6.827,.0),IRON)
    for x in [-10.485,-4.9,1.489,8.489]:
        f.box(x,14.232,-6.658,2.396,.94,1.625,IRON,tier='join')
        duct(f,x,14.261,-5.825,2.268,.767,ZINC,6)
    for z in [0.,-6.49,-12.47]:rail(f,(-12.,10.356,z),(12.,10.356,z),AMBER)
    for x in [-7.892,-4.873,-1.75]:
        shutter(f.at(x,6.821,9.276),2.884,2.84)
        f.span((x,9.138,9.082),(x,6.92,7.316),.134,.148,IRON,'join')
    locker=f.at(-7.3,0,-7.193,PI/2)
    stock(locker,2,True)
    rack(f.at(7.938,0,-9.897),4.922,1.066,2.659)
    return c,f


def laydown(yard,c,f):
    # The west foreman, fuel and cable sheds remain in service. Keep the
    # jump, the P2 gathering lane and the east hoist escape completely free.
    for x,z in [(-1305.11,1243.13),(-1299.75,1257.16),(-1322.57,1277.75),(-1333.66,1261.55)]:
        yard.transplant('stump',x,z)
    for x,z in [(-1309.10,1258.49),(-1308.42,1259.62)]:
        yard.transplant('stone',x,z)
    # First row ready for a pour, second row just struck. This clear break
    # in the scaffold is also the inside turn into the lorry unloading bay.
    for x in [-12.,0.,12.]:
        u=f.at(x,0,18.)
        u.box(0,.038,0,2.411,.573,2.361,CEMENT,True,bev=.082)
        u.box(0,.614,0,1.339,.873,1.319,JAMB,True)
        cages(u.at(0,.872,0),.797,3.686 if x==0 else 4.494)
        if x>0:
            for j in range(4):shutter(u.at(a=j*PI/2).at(0,.217,.832),2.654,1.675)
            for s in SIDES:
                u.span((.0,2.481,.965*s),(0,.041,2.311*s),.134,.14,SAWN,'join')
                u.box(.0,.112,2.27*s,.893,.213,.494,BOARD,True,tier='join')
        else:
            for s in SIDES:
                u.box(s*.618,.14,.0,.173,.176,2.517,FOIL,tier='join')
                u.box(.0,.217,s*.811,2.517,.111,.117,IRON,tier='join')
        for s in SIDES:
            u.box(s*1.126,.51,-1.147,.074,1.086,.092,AMBER,tier='join')
            u.box(s*1.126,1.107,-1.147,.141,.129,.135,PALE,tier='join')
        u.box(.0,.927,-1.147,2.346,.213,.062,STRIPE,tier='join')
    for x,z,n in [(-10.,24.67,3),(-10.473,31.448,3),(-10.316,38.336,2),(11.,30.44,2)]:
        stock(f.at(x,0,z,PI/2),n,True)
    f.pad(-4.4,29.,6.914,22.621,2)
    f.paving(-4.4,29.,6.814,22.612,PAVING,.031)
    f.paving(-7.448,29.,.164,22.481,LINE,.047)
    f.paving(-1.358,29.,.164,22.481,LINE,.047)
    f.track([(-4.38,15.863),(-4.379,29.45),(-4.612,39.713),(-5.877,45.241),(-9.417,50.712)])
    # Operator's side of the tower foot, maintenance path up to the ring.
    for x in [-1.34,1.34]:
        for z in [-1.34,1.34]:
            c.box(x,1.146,z,.723,.304,.749,IRON,tier='join')
            for i in SIDES:
                for j in SIDES:bolt(c,x+.241*i,1.249,z+.262*j,.067)
        c.box(x,.639,-3.372,1.845,.868,1.214,JAMB,tier='join')
    for j in range(0,43,9):
        ladder(c,.0,j+1.01,1.622,9.026,IRON,True)
        c.box(.0,j+9.999,1.699,2.818,.133,1.422,FOIL,tier='join')
        rail(c,(-1.283,j+10.091,2.39),(1.282,j+10.091,2.39),IRON,.053)
        c.box(1.034,j+10.379,1.818,.238,.182,.255,HOT,tier='join')
    c.sign(0,3.167,1.597,2.629,.854,'D    /    17',INK,AMBER)
    # The pallet field and kick-out apron are connected to the lower link.
    f.track([(23.,9.),(13.357,8.807),(8.934,8.127),(5.523,9.344),(4.132,13.119),(4.232,23.721),(5.317,32.263),(7.562,36.373)])
    f.ribbon([(5.984,4.059),(2.984,5.318),(.873,7.838),(.153,10.116)],.191,LINE,.048)
    grate(f,6.,12.585,5.631,.343)
    for i in range(-2,3):f.paving(5.469+i*1.416,13.475,.886,.836,WHITE,.046)
    for x,z in [(-4.986,16.381),(-4.433,23.583)]:
        f.arrow(x,z,0,.857)

def bypass(yard,c,f):
    # Existing gap in the south verge of the Scaffold road. A long outside
    # arc past the unloading stand, then a merge into Jump below the deck.
    j=ROADS['jump']
    s=ROADS['scaffold']
    g=yard.open('bypass',-1300,24,1260)
    line=[(-1279.65,.53,1208.112),(-1276.791,.72,1214.49),(-1275.33,.766,1222.63),
          (-1275.82,.694,1233.219),(-1276.881,.536,1244.176),(-1278.41,.344,1253.19),
          (-1280.473,.169,1263.716),(-1284.01,.081,1273.172),(-1288.637,.024,1280.42),
          (-1293.958,0.,1286.828),(-1301.189,.0,1292.326),(-1310.,0.,1296.331),(-1321.778,0.,1299.67),
          (-1332.291,0.,1300.95),(-1346.99,0.,1302.381),(-1355.148,0.,1304.571),
          (-1360.531,0.,1308.139),(-1362.641,0.,1312.312)]
    pts=np.array(line)
    local=pts-[-1300.,0.,1260.]

    # Yard door facing east. Keep a wide flare at the merge.
    east=f.plan(19.574,9.2)
    link=[(*f.plan(15.,9.)[:1],.0,f.plan(15.,9.)[1]),(east[0],.028,east[1]),
          (-1283.45,.17,1257.849),(-1279.376,.267,1257.467)]
    haul(g,np.array(link)-[-1300.,0.,1260.],8.461,3,4.34,None,.015)
    # Give the continuous lane final control of the crown at the tee.
    # A rounded end cap of the spur must not dent the faster lane.
    haul(g,local,10.754,3,7.88,'a8947615',.045)
    for x,z,h in [(-1282.,1219.,1.129),(-1268.85,1224.,1.55),(-1269.,1237.,1.6),
                  (-1270.632,1251.,1.325),(-1273.1,1266.,1.046),(-1278.8,1279.,1.309),
                  (-1292.,1294.,.27),(-1306.,1302.,.027),(-1323.,1306.,.01),(-1347.,1309.,.03)]:
        u=g.at(x+1300.,h,z-1260.)
        u.box(0,.068,0.,.142,2.971,.137,IRON,tier='join')
        u.box(0,1.34,0,.177,.479,.178,AMBER,tier='join')
        u.box(0,1.449,0,.183,.156,.188,PALE,tier='join')
    start=s[96:99]
    yard.path('Haul',[*start,(-1284.,1201.091),*pts[:,[0,2]],j[32],j[33],j[34]],10.753)
    yard.path('Loading', [*start,(-1284.,1201.091),*pts[:5,[0,2]],(-1278,1250.416),(-1279.95,1253.971),
          (-1283.95,1256.578),(-1288.052,1257.81),f.plan(12.995,9.117),f.plan(9.318,8.658),
          f.plan(6.517,9.723),f.plan(4.765,12.468),f.plan(4.553,18.733),f.plan(5.211,28.54),
          f.plan(5.892,38.16),(-1305.736,1291.427),(-1311.82,1295.8),*pts[12:,[0,2]],*j[32:35]],7.875)

def build(yard):
    c,f=loading(yard)
    laydown(yard,c,f)
    bypass(yard,c,f)
    approach=yard.open('transfer',-1410.,24.,1176.)
    # Original column grid spans a >2m hump. Step down into the existing
    # parking apron, keep the full height of the viaduct and jump exits.
    yard.transplant("stump",-1399.83,1186.64)  # through the corner of A1
    approach.pad(0.,-.24,29.851,23.745,2,.117,6.422)
    approach.pad(52.,21.513,12.12,10.291,2,0.,6.385)
    approach.pad(23.,21.513,12.12,10.291,2,0.,6.015)
    haul(approach,[(-33.,.321,-14.88),(-27.,.299,-14.577),(-17.,.226,-14.461),(-10.,.15,-14.32),(-3.,.117,-12.381),(4.221,.117,-8.19)],9.861,3,7.99,None,.0)
    haul(approach,[(55.,.021,16.889),(60.,.059,16.054),(65.,.082,16.382),
        (68.772,.086,19.594),(69.979,.083,23.747),(70.,.064,31.873),(70.,.032,39.),
        (70.,.0,47.),(70.,.0,56.72)],8.482,3,7.934,None,.018)
    drainage(yard)
    frame(approach)
    p2(yard)
    # Enter the east frame portal and choose: west road, P2, or turn
    # to the lower lane. Store the centre lines only for physical QA.
    j=ROADS['jump']
    yard.path('Parking',[(-1403.,1171.6),(-1403.,1178.),(-1402.2,1187.),(-1399.7,1191.34),
       (-1393.18,1195.25),(-1389.15,1198.4),(-1387.137,1204.3),(-1387.,1218.),
       (-1387.,1248.),(-1386.65,1259.22),(-1384.884,1265.626),(-1381.7,1270.123),
       (-1377.416,1272.816),(-1372.555,1273.787),(-1367.249,1272.768),
       (-1362.55,1269.779),(-1359.246,1265.169),(-1358.,1259.536),(-1358.,1217.3),
       (-1358.,1201.),(-1356.633,1194.333),(-1353.513,1191.091),(-1348.171,1191.901),(-1342.463,1193.411),(-1340.17,1198.54),(-1340.,1206.429),(-1340.,1215.)],8.)
    yard.path('Lower',[*j[11:15],(-1439.,1160.7),(-1429.672,1162.261),(-1423.,1163.07),(-1419.783,1165.152),(-1417.365,1168.852),(-1417.,1175.),
                       (-1417.,1183.34),(-1418.567,1189.224),(-1422.613,1191.486),(-1427.033,1191.519),(-1432.671,1186.661),*j[16:12:-1]],7.54)
    # A true 8 m bend clears the last pier in both directions. Use the
    # marked centre curve, including its unchanged two street endpoints.
    yard.path('Underdeck',[(-1410.,1252.),(-1396.,1252.),(-1377.7,1252.),
        (-1364.,1252.),(-1353.,1252.),*lower_turn(8.),(-1339.,1266.),(-1339.,1273.)],6.342)


def lower_turn(r):
    return [(-1347.+r*sin(PI*i/12),1260.-r*cos(PI*i/12)) for i in range(7)]


def outfall(q):
    """The jet narrows as it falls. A vertex carries its fraction of a turn
    and flight time in seconds so highlights move faster near the receiver."""
    x,z=6.597,2.57
    rim,water=1.94,1.1715
    q.tube((x,1.904,z),(x,1.977,z),.177,IRON,16,'join')
    q.tube((x,1.913,z),(x,1.926,z),.181,NICKEL,16,'furnish')
    q.tube((x,1.897,z),(x,1.909,z),.137,INK,16,'join')
    speed=1.68
    n,steps=14,12
    duration=((speed**2+19.62*(rim-water+.039))**.5-speed)/9.81
    def vertex(i,j):
        a=TAU*(i%n)/n
        t=duration*j/steps
        v=speed+9.81*t
        r=.114*(speed/v)**.5
        a1,a2=cos(a),sin(a)
        r*=1.+.037*cos(a*3.+.24)+.046*sin(a*5.)
        p=x+r*a1,rim-speed*t-4.905*t*t,z+r*a2
        return p,(i/n,t),unit(np.array([a1,-r*4.905/v**2,a2]))
    for j in range(steps):
        for i in range(n):
            ring=[vertex(i,j),vertex(i+1,j),vertex(i+1,j+1),vertex(i,j+1)]
            p,uv,normals=zip(*ring)
            q.face(p,'7699940c',list(uv),'stream',normals)
    # The tank comes up past this surface. Centre the wave UV at the
    # actual point of impact, also on the small raised rim of foam.
    corners=[(4.035,3.867),(7.999,3.867),(7.999,2.099),(4.035,2.099)]
    q.face([(s,water,t) for s,t in corners],'4566630c',[(s-x,t-z)for s,t in corners],'stream')
    def edge(i,j):
        a=TAU*(i%20)/20.
        r,h=[(.061,.053),(.106,.066),(.168,.026),(.243,-.005)][j]
        r*=1.+.101*sin(5.*a)+.071*cos(3.*a+.43)
        u,v=r*cos(a),r*sin(a)
        t=(h+.003)*(1.+.26*sin(a*7.+.29))
        return (x+u,water+t,z+v),(u,v),unit(np.array([u*2.,1.,v*2.]))
    for j in range(3):
        for i in range(20):
            ring=[edge(i,j),edge(i+1,j),edge(i+1,j+1),edge(i,j+1)]
            p,uv,normals=zip(*ring)
            q.face(p,'4566630c',list(uv),'stream',normals)

    # A small amount of entrained spray returns to the same basin.
    # Eight-faced drops are a single batch with the sheet. No emitters.
    for i in range(19):
        direction=(i*.618034)%1.
        seed=(i*.36771+.081)%1.
        r=.005+.0055*((i*.43012)%1.)
        angle=direction*TAU
        root=np.array([x+.065*cos(angle),water,z+.065*sin(angle)])
        for k in range(4):
            a,c=TAU*k/4,TAU*(k+1)/4
            side=np.array([cos(a),0.,sin(a)])
            next_side=np.array([cos(c),0.,sin(c)])
            normals=[side,np.array([0.,1.,0.]),next_side,np.array([0.,-1.,0.])]
            positions=[root+r*side,root+r*normals[1]*1.57,root+r*next_side,root+r*normals[3]*1.57]
            q.face(positions,'c5dcd40f',[(direction,seed)]*4,'stream',normals)


def drainage(yard):
    q=yard.open('sump',-1376.,24.,1189.)
    # Small sump at the bottom of the original surveyed excavation. Keep
    # the truck access open on the west and the bucket reach on the south.
    q.clear(0,0,20.,10.4)
    q.box(0,-1.908,0,6.91,.191,3.126,'49433901')
    for s in SIDES:
        q.box(.0,-1.645,1.467*s,6.482,.55,.237,BOARD)
        for t in range(-2,3):
            q.box(t*1.371,-1.584,1.45*s,.174,1.053,.228,SAWN,tier='join')
    pool=[(-3.113,1.365),(3.113,1.365),(3.113,-1.365),(-3.113,-1.365)]
    q.face([(x,-1.562,z) for x,z in pool],'4c65620c',[(x+7.,z) for x,z in pool],'stream')
    q.box(.0,-.975,.0,1.194,1.868,1.128,INK,True,tier='join')
    q.tube((0,-.672,0),(0,.328,0),.585,YELLOW,12,'join')
    q.tube((0,.331,0),(0,.437,0),.636,NICKEL,12,'join')
    pipe(q,[(.0,.319,0),(.0,1.041,.0),(.294,1.244,.0),(3.616,1.153,.0),(4.145,1.089,.327),(5.393,.749,.319),(6.699,.348,.079)],.143,MARINE)
    for x in [2.4,4.984]:
        q.box(x,-.256,.0,.194,2.871,.268,IRON,tier='join')
        q.box(x,.895,.159,.319,.136,.814,AMBER,tier='join')
    # The pump sends slurry over the shoring, into the baffled tank.
    # Return is routed below the standing pad, never across the traffic line.
    b=q.at(6.883,0,.0,PI/2)
    b.box(.0,-.747,.0,2.508,1.83,2.336,JAMB,True)
    b.box(.0,.277,.0,2.437,.366,2.247,CEMENT)
    b.tube((0,.442,0),(0,1.372,0),.757,'986d2a07',12,'join')
    b.tube((0,1.314,0),(0,1.475,0),.787,IRON,12,'join')
    for i in range(10):
        u=b.at(a=i*TAU/10)
        u.box(.0,.871,.721,.052,.755,.137,AMBER,tier='furnish')
        bolt(u,0.,1.441,.731)
    b.box(.0,1.533,.0,1.52,.234,1.569,AMBER,tier='join')
    pipe(q,[(6.88,1.536,.0),(6.88,2.167,0),(6.597,2.49,.0),(6.597,2.511,2.257),(6.596,2.23,2.57),(6.597,1.94,2.57)],.151,NICKEL)
    # Open discharge. Flow and a thin film downstream are driven in the
    # material. Its lip and outfall physically meet the pump and channel.
    outfall(q)
    for z in [2.042,3.891]:
        q.box(6.047,.36,z,4.141,1.954,.144,MARINE,tier='join')
    for x in [4.041,8.059]:
        q.box(x,.36,2.97,.176,1.954,1.982,MARINE)
    q.collision(6.05,.403,2.971,4.24,2.039,1.992)
    for i in range(6):
        x=4.282+i*.737
        q.box(x,.657,3.979,.107,1.487,.113,NICKEL,tier='furnish')
    for x in (4.486,5.029,7.672):
        q.box(x,1.216,3.012,.094,.291,1.895,IRON,tier='join')
    for y in (.481,1.292):q.box(6.056,y,3.991,4.326,.115,.163,IRON,tier='join')
    q.sign(6.626,.881,4.123,2.133,.547,'ВОДООТВОД',INK,YELLOW)
    q.live('motor',6.859,1.553,.013)
    # A timbered access slot, temporary steel roadway and drainage crosses.
    for s in SIDES:
        q.box(-4.253,-.989,s*2.176,.352,2.156,.334,IRON,tier='join')
        q.box(-3.709,-1.069,s*2.127,3.992,1.233,.166,BOARD,tier='join')
    for i in range(16):
        t=i/15.
        u=q.at(-8.641+t*5.313,.098-1.773*t,0,tilt=roll(-.316))
        u.box(0,-.067,0,.337,.114,2.442,BOARD if i%4==0 else SAWN,tier='join')
        for s in SIDES:u.box(.0,.027,s*1.16,.332,.139,.184,AMBER,tier='furnish')
    for i in range(2):
        x=-9.231+i*4.388
        q.box(x,-.456-i*1.394,0,.136,3.395,2.267,CEMENT,tier='join')
    # Raised safety rails along the sheeting. Keep clear of the paired deck
    # gate and the diagonal drive through the works so there is no snag.
    q.box(-1.883,-.405,3.253,11.616,1.148,.237,BOARD)
    q.box(-1.883,.193,3.253,11.799,.113,.254,AMBER,tier='join')
    for s in SIDES:
        for i in range(7):
            x=-6.684+i*1.614
            q.box(x,-.467,3.215*s,.136,2.134,.179,IRON,tier='join')
        rail(q,(-6.731,-.11,s*3.192),(3.129,-.11,s*3.192),YELLOW,.058,1.756)
        q.box(-1.84,.274,3.186*s,9.824,.154,.134,IRON,tier='join')
        q.collision(-1.84,-.167,3.186*s,9.824,2.147,.169)
    # Crossing plates in the tram road. Direct contact sits at the original
    # lane level. Only the trench at the verge is dug into soil.
    u=q.at(18.005,0.,5.379)
    u.paving(0,0,10.75,2.71,'47403811',.032)
    for x in [-3.02,0.,3.02]:
        u.paving(x,0,2.997,2.853,'66686317',.048)
        for t in SIDES:u.paving(x,t*1.217,2.26,.092,'c5994411',.056)
    q.track([(3.92,9.228),(4.38,11.943),(5.652,13.553),(7.057,14.572)])
    return q


def frame(approach):
    f=approach.at(0.,.117,.5)
    f.roof(0.,0.,29.9,17.921,6.226)
    f.paving(.0,.0,29.7,30.05,'aba99910',.026,1.26)
    f.track([(-31.,-15.911),(-18.283,-14.399),(-13.251,-13.299),(-8.031,-10.841),(-7.197,-6.176),
             (-6.931,7.861),(-8.223,11.284),(-10.14,13.19),(-14.721,14.809),(-20.444,13.913)])
    f.track([(-16.,-15.393),(-3.515,-13.621),(2.83,-11.893),(6.446,-9.434),(6.972,-4.342),
             (6.636,7.824),(8.929,13.314),(16.534,18.915),(21.843,21.19),(23.,26.49)])
    for s in SIDES:
        f.paving(s*7.,.0,6.69,23.261,'928e8515',.032,1.41)
        for t in SIDES:
            f.paving(s*7.+t*3.18,.0,.13,20.07,LINE,.049)
            f.box(t*14.216,6.522,s*8.478,.81,.62,1.294,CEMENT,tier='join')
            for i in (0.,14.):
                x=t*i
                if x==0. and t<0:continue
                q=f.at(x,0.,s*8.5,PI if s<0 else 0)
                # Chamfered sacrificial shoes and expanded metal bands.
                q.box(0,.456,0,1.187,1.187,1.185,JAMB,tier='join',bev=.087)
                q.box(0,1.224,0,1.066,.413,1.081,AMBER,tier='join')
                q.box(0,5.821,0,1.452,.227,1.38,CONCRETE,tier='join')
                for t2 in SIDES:
                    q.box(.497*t2,1.139,0,.113,2.411,1.082,STRIPE,tier='join')
                    for y in [2.67,4.41,5.732]:
                        q.box(t2*.276,y,.488,.151,.221,.115,NICKEL,tier='furnish')
                        bolt(q,t2*.276,y,.572)
            for x in [-9.311,4.528]:
                f.box(x,6.579,8.782*s,2.42,.938,.314,IRON,tier='join')
                f.box(x,6.583,9.016*s,2.023,.559,.171,FOIL,tier='join')
        f.lamp(7*s,5.736,0.,2.884,11.79,COOL)
        for z in (-5.58,0.,5.58):strip_light(f,s*7.,6.616,z,3.719,COOL,.492)
        # 6+6m precast beams held by 1m seats in the wider transfer structure.
        for x in (-10.,-4.,4.,10.):
            p=f.at(x,7.429,s*8.206,0. if s==1 else PI)
            p.box(0,-.076,.221,5.71,.314,.536,JAMB)
            element(p,x in (-4.,4.))
        for x in (-13.,0.,13.):
            p=f.at(x,.0,s*7.749)
            p.box(0,6.661,.0,.769,.953,2.89,JAMB,tier='join')
    # The western form traveler sits along the edge without obstructing A1/A2.
    for i in range(-4,5):
        h=f.at(-14.232,.0,i*1.829,PI/2)
        h.box(.0,7.132,0.,1.824,.232,1.436,SAWN,tier='join')
        h.span((.0,7.027,.61),(.0,6.393,-.351),.102,.155,IRON,'join')
        h.box(0,7.742,.682,.108,1.221,.133,FOIL,tier='join')
    for y in [7.659,8.279]:f.box(-14.913,y,0,.094,.084,16.911,YELLOW,tier='join')
    rail(f,(13.915,7.27,-8.428),(13.915,7.27,8.46),SHUTTER)
    # Pad-by-pad closures where the original nine courses stopped short.
    f.box(12.679,7.055,.0,3.83,.419,16.979,PANEL)
    for x in [-12.318,-6.274,.082,6.493,12.737]:
        f.box(x,7.217,.0,.126,.139,15.683,IRON,tier='join')
        f.box(x,6.671,.0,.199,.241,16.957,NICKEL,tier='join')
    for x in [-9.447,-5.289]:
        f.box(x,7.398,-1.672,2.873,.369,10.931,SAWN,tier='join')
        for z in [-6.,-2.,2.]:f.box(x,7.603,z,2.894,.067,.145,IRON,tier='furnish')
    for z in (-5.261,-2.613,.0,2.613,5.261):
        shutter(f.at(13.762,7.26,z,-PI/2),1.789,2.609)
        f.span((13.581,8.691,z),(12.344,7.273,z),.11,.12,IRON,'join')
    pipe(f,[(-14.408,.107,8.17),(-14.408,6.431,8.17),(-14.154,6.556,7.482),
            (-14.154,6.556,-7.577),(-13.432,6.157,-7.577),(13.771,6.157,-7.577)],.068,AMBER)
    # Storm water couplings below the viaduct end, returns to the pit line.
    u=f.at(.0,0,-23.5)
    for x in [-53.,-27.,-6.]:
        u.box(x,1.294,.0,1.866,.442,1.864,AMBER,tier='join')
        for s in SIDES:
            u.box(x+.917*s,4.483,.0,.15,.237,.566,IRON,tier='furnish')
        u.box(x,10.282,4.883,1.626,.542,1.776,JAMB,tier='join')
        u.box(x,11.828,4.955,.32,.917,.32,IRON,tier='join')
        u.span((x,8.471,.854),(x,10.291,4.933),.521,.39,PANEL,'join')
    for x in (-42.,-15.498,5.11):strip_light(u,x,11.323,0.,6.176,COOL,.51)
    for j in range(6):
        x=-54.02+j*8.831
        u.box(x,11.968,6.739,.257,.494,.705,IRON,tier='join')
    u.tube((-55.,12.046,6.906),(-5.621,12.046,6.906),.168,OXIDE,10,'join')
    pipe(u,[(-5.621,12.046,6.906),(-5.,11.761,6.229),(-5.,10.133,4.844),(-5.,10.008,1.611),(-5.,.04,1.061)],.139,OXIDE)
    # Engaged bolts and end brackets with gap below the reinforcement.
    u.box(10.43,12.892,0.,.428,2.552,12.977,IRON,tier='join')
    for z in range(-6,7,3):
        q=u.at(10.797,.0,z,-PI/2)
        q.box(0,12.378,0,1.497,.736,.392,JAMB,tier='join')
        for s in SIDES:bolt(q,s*.461,12.439,.221,.074)

def parking_sections():
    """The ramp deck, wheel support and steelwork share metre stations.
    Change grade linearly, preserving the rise at the two surveyed landings.
    The east apron sits 31 mm higher where the old service road joins it."""
    import forge
    def transition(z,a,b):
        if z<=a:return .0
        if z>=b:return z-(a+b)*.5
        return .5*(z-a)**2/(b-a)

    def level(z,lip):
        first=.102
        second=(6.8-first*(1227.-1201.5))/(1252.5-1227.)
        t=min(1.,(z-1194.)/30.)
        return (24.+lip*(1.-t*t*(3.-2.*t))+first*transition(z,1194.,1209.)
                +(second-first)*transition(z,1218.,1236.)-second*transition(z,1249.,1256.))

    samples={}
    for x,lip in ((-1387,.002),(-1358,.033)):
        y=[level(z,lip) for z in range(1194,1257)]
        if abs(y[-1]-30.8)>1.e-6 or max(abs(np.diff(y,n=2)))>.024:
            raise ValueError(f'P2 elevation or vertical curve at {x}')
        samples[str(x)]=y
    forge.write_new(forge.DATA/'blackstone_p2.json',(forge.textdata(samples)+'\n').encode())
    return samples

def verify_soffits(yard,frame,previous,samples):
    # Check the actual geometry, including the bottom ends of angled struts
    # and bearings, against the piecewise-linear surface used by the tyres.
    for (zone,tier,proto),faces in yard.shapes.items():
        if zone!=frame.zone:continue
        for corners,*_ in faces[previous.get((zone,tier,proto),0):]:
            if proto:raise ValueError('Check the pose of any instanced P2 bearings')
            for vx,vy,vz in corners:
                axle=-1387 if vx<-1372.5 else -1358
                profile=samples[str(axle)]
                t=max(0.,min(vz-1194.,len(profile)-1.))
                y=profile[int(t)]+(profile[math.ceil(t)]-profile[int(t)])*(t-int(t))
                if vy>y-.21:
                    raise ValueError(f'P2 {tier} obstruction at {vx},{vy},{vz}, road {y}')

def p2(yard):
    # Existing gameplay rise, rails, concrete slab and 3 meeting vehicles.
    # Pack joints, underside, bearings, ducts and escape stair on that grid.
    g=yard.open('deck',-1371.,24.,1275.)
    g.roof(0.,.0,49.94,37.9,5.581)
    # A pair of amber guides continues out from under the ramps and
    # rounds the end of the P2 slab. Keep the tool cabin steps outside it.
    def mouth(r):
        return [(x+1371.,z-1275.) for x,z in lower_turn(r)]
    for radius in (5.32,10.68):
        g.ribbon([(3.78,-15.-radius),*mouth(radius),(24.+radius,-.72)],.128,LINE,.037)
    g.track([(10.,-23.),(20.,-23.),*mouth(8.),(32.,-9.),(32.,-2.67)],1.661)

    # The 2.38 m rising lane is an intentional jump. Keep the unsealed
    # centre entirely exposed and dress only the outer loading apron.
    g.paving(11.957,.0,22.932,36.911,'88827710',.035,1.08)
    for x in [1.761,21.742]:g.paving(x,0.,.151,36.667,LINE,.055)
    for z in range(-14,17,6):g.paving(11.291,z,.124,3.151,WHITE,.059)
    g.arrow(5.914,-6.733,PI,1.161)
    g.arrow(15.756,8.187,.0,1.183)
    g.pad(11.957,.0,22.932,36.911,2)
    for z,t in [(-18.,PI),(18.,0.)]:
        b=g.at(-14.49+z*.536,0,z,t)
        b.sign(0.,4.728,.771,6.617,.777,'ТРАМПЛИН    ↑',INK,LINE)
        for t in SIDES:b.box(2.686*t,5.217,.791,.099,.694,.112,IRON,tier='join')
    # Tie joints on the traffic level. Solid at the driveable 30.8 m
    # datum; no change to the actual wheel contact or the parked cars.
    for j in range(8):
        for i in range(6):
            g.box(-21.464+j*6.13,6.781,-15.58+i*6.183,6.118,.049,6.159,
                  dark(PANEL,1.-.037*((i*41+j*13)%5)*.24),tier='join',skip='d')
    for s in SIDES:
        for i in range(14):
            a=.036+PI*(.052+.875*i/13.)
            r=13.769+s*.904
            b=g.at(-1.5-cos(a)*r,6.81,-17.+sin(a)*r,PI/2-a)
            b.box(.0,.0,.0,2.964,.009,.181,'78746f06',tier='furnish')
    for x in [-23.281,22.991]:
        for z in [-10.,0.,10.]:
            g.box(x,6.832,z,.399,.037,2.158,IRON,tier='join')
            for k in range(11):g.box(x,6.851,z-.994+k*.199,.363,.018,.058,NICKEL,tier='furnish')
    # Precast stacking ground uses the same headstock colours as casting.
    for x in [-3.,2.]:
        for z in [-58.,-37.]:
            for y in (.63,1.88):
                for s in SIDES:g.box(x+1.505*s,y,z,.064,.125,12.02,SHUTTER,tier='furnish')
            g.at(x,0,z,PI).sign(.0,2.822,6.042,2.209,.361,'ЖБ–17',INK,LINE,False)
            for w in (-4.,4.):
                g.box(x,3.124,z+w,3.131,.061,.159,OXIDE,tier='join')
                for t in SIDES:g.box(x+1.533*t,1.526,z+w,.052,3.202,.146,OXIDE,tier='join')
    sections=parking_sections()
    start={key:len(faces) for key,faces in yard.shapes.items() if key[0]==g.zone}
    for x in (-16.,13.):
        levels=sections[str(int(x-1371))]
        def rise(j):
            return levels[min(6+2*j,len(levels)-1)]-24.
        # Damp the engine only beneath the ramp. Acoustic rectangles
        # overlap below the slab but never reach a vehicle on top.
        for j in range(14,28,2):
            g.roof(x,-73.+j*2,12.51,7.8,rise(j-1)-.37)
        for j in range(1,29,2):
            p=(x,rise(j)-.539,-75.+j*2)
            g.box(*p,12.895,.167,.319,JAMB,tier='join')
            for s in SIDES:
                g.span((x+5.88*s,rise(j)-.532,p[2]),(x+5.88*s,rise(j+2)-.532,p[2]+4.),.237,.154,IRON,'join')
        for j in (16,20,24,28):
            h=rise(j)
            z=-75.+j*2
            g.box(x,h-.616,z,11.493,.625,.919,CONCRETE)
            for s in SIDES:
                k=4.4 if x==-16. and s==-1 and j==24 else 5.4
                u=g.at(x+s*k,0,z)
                u.box(.0,.679,0.,.845,1.271,.858,STRIPE,tier='join')
                u.box(.0,h-.861,0.,1.157,.233,1.177,IRON,tier='join')
                u.box(.0,h-.965,0.,1.214,.239,1.238,JAMB,tier='join')
        g.lamp(x,4.932,-23.036,1.737,9.948,COOL)
    verify_soffits(yard,g,start,sections)
    # The lower lane crosses both bridges through their last unobstructed
    # bearing bay. Keep the dashed lines on the ground, not on the top deck.
    q=g.at(.0,0.,-23.,PI/2)
    q.pad(0,0,6.353,48.441,2)
    q.paving(0,0,6.356,48.519,PAVING,.031)
    q.track([(0.,33.83),(0.,-21.51),(.218,-26.251),(2.291,-31.364),(5.261,-32.107),(14.57,-32.141)])
    for s in SIDES:q.paving(s*2.961,0,.127,48.395,LINE,.048)
    for x in [-24.,-4.,24.]:
        g.box(x,5.309,0,.392,.158,37.711,IRON,tier='join')
        for z in [-17.96,-.031,17.953]:
            p=g.at(x,0,z)
            if (x== -24. and z<0.) or (x==-4. and z>0.):continue
            p.box(.0,.194,.0,1.212,.412,1.201,JAMB,tier='join')
            for s in SIDES:
                p.box(.0,1.071,.558*s,1.093,1.535,.068,STRIPE,tier='join')
                p.box(.568*s,1.071,.0,.068,1.535,1.093,STRIPE,tier='join')
            p.box(.0,5.291,.0,1.768,.315,1.798,CONCRETE,tier='join')
        for z in range(-16,17,5):g.box(x,5.473,z,.614,.295,.154,JAMB,tier='join')
    for z in (-14.,-4.,6.,14.):
        for x in [-15.,9.]:
            strip_light(g,x,5.517,z,4.741,COOL)
            g.lamp(x,5.067,z,1.862,10.211,COOL)
    for x in range(-22,23,3):g.box(x,6.188,.0,.113,.148,36.911,CEMENT,tier='join')
    for s in SIDES:
        q=g.at(s*24.85,0,0,-s*PI/2)
        q.box(.0,6.459,.188,37.944,.707,.256,PANEL)
        q.box(.0,6.843,.283,38.117,.119,.155,SIDE,tier='join')
        for i in range(-15,16,6):
            w=q.at(i,0,.386)
            element(w.at(.0,6.129,.0),i in [-15,3],False)
            w.box(-2.87,6.147,.319,.195,.739,.083,IRON,tier='join')
        for z in (-17.776,-.036,17.98):
            if s==-1 and z*s>8.:continue
            # Anchored downpipes terminate on the line of real supports.
            a=-.021 if s==-1 else -.31
            x=-s*z+.61
            pipe(q,[(x,5.926,.201),(x,5.259,.336),(x,4.64,a),(x,.192,a)],.122,ZINC)
        q.sign(.0,6.316,.806,8.773,1.041,"P2     /     ВСТРЕЧА",PALE,MARINE)
    for j in range(1,10):g.box(-24.57,6.811,-18.844+j*3.764,.566,.061,.16,IRON,tier='join')
    for i in [-2.,4.,10.,16.]:
        # Sealant expansion joints are flush at the original 30.8 m datum.
        g.box(0,6.806,i,48.936,.009,.056,JAMB,tier='furnish')
    # Three actual site containers. Retain the old footprint, refurbish
    # the delivery side and fit out the tool yard instead of placing copies.
    q=g.at(39.,0,-5.,PI/2)
    for i,name in enumerate(['ПРОРАБ','МАСТЕРА','ИНСТРУМЕНТ']):
        u=q.at((i-1)*11.,0,0)
        for s in SIDES:
            u.box(s*4.388,1.489,-.015,.169,3.069,4.293,MARINE,tier='join')
            u.box(s*4.397,1.495,2.178,.128,3.165,.137,IRON,tier='join')
        u.sign(1.754,2.571,2.251,2.473,.471,name,INK,AMBER)
        u.box(.126,.161,2.328,1.438,.422,.47,IRON,tier='join')
        u.box(.126,.063,2.726,1.432,.139,.474,BOARD,tier='join')
        u.box(.033,2.456,2.465,1.626,.138,1.131,ZINC,tier='join')
        u.box(.923,1.249,2.146,.382,.546,.218,CARMINE,tier='furnish')
        u.box(.176,3.242,-.794,1.931,.446,.866,IRON,tier='join')
        u.at(a=PI).sign(-2.218,1.263,2.137,2.265,.61,'D   /   0'+str(3-i),INK,PALE)
        radiator(u.at(a=PI),1.517,2.214,2.212,1.953,.74)
        pipe(u,[(-.584,3.228,-.779),(-3.158,3.222,-.779),(-3.158,3.217,-2.386),(-3.158,.02,-2.386)],.077,ZINC)
        strip_light(u,0.,2.403,2.486,1.193,HOT,.067)
    for sign in SIDES:
        u=q.at(15.556*sign,0,0,-sign*PI/2)
        u.box(.0,.22,.022,4.212,.435,.291,IRON,tier='join')
        u.box(.0,2.841,.156,4.229,.138,.584,ZINC,tier='join')
        u.box(.0,1.432,.027,3.966,2.48,.105,SIDE,tier='join')
        for k in range(-7,8):u.box(k*.264,1.461,.102,.049,2.489,.083,IRON,tier='furnish')
        duct(u,-.511,1.899,.118,1.861,.854,IRON,6)
        u.sign(.999,1.686,.243,1.064,.812,'D',INK,AMBER)
        u.box(-.556,.783,.159,1.369,.157,.174,FOIL,tier='join')
        flood(u,0.,2.675,.256,1.016,HOT)
    rack(g.at(43.419,0.,6.662,-PI/2),4.217,1.317,2.54)
    stock(g.at(53.359,0,8.162,PI/2),1)
