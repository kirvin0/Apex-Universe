"""Inner harbour. Rebuild the four surveyed pier spans as a continuous T
at the same elevation. Keep the mooring, public shoreline and trailer lane.
The dune rescue boat goes on its carriage beside the original buoys gate.
"""
from parts import *

NAVY='24415407'
CERULEAN='30657707'
FROST='dcd8c507'
SPAR='56656b02'
CEDAR='90583708'
MUTE='78644e08'
DECK='aa7a5308'
SUN='c7a78108'
BITUMEN='48393408'
WET='443d3308'
STRAP='38414302'
OCHRE='da633607'
RING='eb5c2507'
POPPY='bc422b07'
PAINT='e5dbc605'
INLET='3a667905'
LINEWHITE='d4cdae11'

def lifering(f,x,y,z,r=.452):
    g=f.at(x,y,z)
    # Ring segments with alternating retroreflective bands and grab rope.
    cord=[]
    for j in range(24):
        a,b=(j*TAU/24.,(j+1)*TAU/24.)
        g.tube((r*cos(a),r*sin(a),.0),(r*cos(b),r*sin(b),.0),.109,
               FROST if j%6 in (0,1) else RING,8,'join',False)
        if j%6!=1:r0=r+.177
        else:r0=r+.077
        cord.append((r0*cos(a),r0*sin(a),.006))
    g.band(cord+[cord[0]],.027,'c2ac890d',6,'furnish')
    for s in SIDES:g.box(.236*s,-r+.034,-.047,.063,.193,.294,SPAR,tier='join')

def ringbolt(f,x,y,z):
    # Twin mooring bits with a connecting yoke. Plate is just above planks.
    f.box(x,y+.045,z,.273,.097,.638,IRON,tier='join',bev=.032)
    f.box(x,y+.319,z,.116,.111,.764,FERRO,tier='join')
    for k in SIDES:
        f.tube((x,y+.067,z+k*.179),(x,y+.422,z+k*.179),.09,FERRO,8,'join')
        f.tube((x,y+.389,z+k*.179),(x,y+.437,z+k*.179),.112,PALE,8,'furnish')

FERRO='61635a02'
def berth(g):
    # Same cross-section at each bent. The first 120 mm above the waterline
    # are wet, then a salt stain and the dry creosoted head.
    for s in SIDES:
        x=1.537*s
        g.tube((x,-1.908,.0),(x,1.411,.0),.176,BITUMEN,12)
        g.tube((x,-.824,.0),(x,.117,.0),.18,'29363102',12,'join')
        g.tube((x,.081,.0),(x,.157,.0),.184,'7d715408',12,'join')
        g.tube((x,1.211,.0),(x,1.307,.0),.197,STRAP,12,'join')
        g.tube((x,1.398,.0),(x,1.484,.0),.198,FROST,12,'join',True,.157)
        g.span((x,-.567,.0),(x*.294,.432,.0),.141,.163,BITUMEN,'join')
        g.box(x,.359,.0,.427,.321,.362,STRAP,tier='join')
        g.box(x*1.135,.632,.0,.133,.64,.313,RUBBER,tier='join',bev=.037)
    g.box(.0,.234,.0,3.546,.219,.306,WET)
    for x in (-1.382,-.431,.431,1.382):bolt(g,x,.24,.157,.036)

def timber_run(f,z0,z1,count):
    for x in (-1.31,-.362,.362,1.31):f.box(x,.414,(z1+z0)*.5,.211,.287,z1-z0,BITUMEN)
    for s in SIDES:
        f.box(1.639*s,.553,(z1+z0)*.5,.135,.257,z1-z0,CEDAR)
        f.box(1.696*s,.617,(z1+z0)*.5,.099,.098,z1-z0,RUBBER,tier='join')
    f.box(.0,.514,(z1+z0)*.5,3.263,.08,z1-z0,BITUMEN)
    frames=[f.at(0.,0.,k) for k in np.linspace(z0+.582,z1-.582,count)]
    berth(f.repeat('piles'+str(count),frames))
    planks=int((z1-z0)/.266)
    d=(z1-z0)/planks
    b=f.repeat('planks'+str(count),[f.at(0,0,(k+.5)*d+z0) for k in range(planks)])
    b.box(.0,.61,.0,3.169,.126,d-.017,DECK,tier='join')
    for x in (-1.291,-.335,.335,1.298):
        b.box(x,.674,0,.033,.01,.039,IRON,tier='bolt')

def pier(yard,f):
    # Retain exact old hydrographic footprints, including the terminal
    # crossbeam and the boat in its original berth.
    for i in range(4):
        p=SITES['Pier'][i]
        yard.data['replace'].append(['Pier',round(p[0],3),round(p[2],3)])
    g=f.at(.678,0.,0.)
    timber_run(g,-6.381,51.678,17)
    tip=g.at(.0,.0,53.42,-.5*PI)
    timber_run(tip,-9.743,9.743,6)
    for i in (-6.488,-1.161,4.918):
        ringbolt(tip,-1.294,.672,i)
    # Fender tyres protect the exposed outer corners of the T.
    for z in (-8.183,-3.711,3.721,8.094):
        q=tip.at(-1.792,.432,z,PI*.5)
        for t in (0.,.216):
            q.tube((0,0,t),(0,0,t+.061),.415,RUBBER,18,'join',False,.393)
        q.tube((0,0,.033),(0,0,.243),.397,RUBBER,18,'join',False)
        q.tube((0,0,.266),(0,0,.312),.389,GREASE,18,'join',False,.241)
        q.band([(-.171,.177,.289),(-.201,.517,.049),(-.203,.251,-.147)],.029,STRANDS)
    for z in [-2.143,8.128,18.212,27.197,35.889,45.702]:
        ringbolt(g,1.35,.67,z)
    # Tie the two hawsers from the bitt centres to the cleats in the
    # original boat mesh. This uses exactly its in-game world transform.
    launch=SITES['Boat'][0]
    centre=(np.array(launch[:3])-g.o)@g.b.T
    for z,tip_local in [(35.889,(.962,.444,2.72)),(45.702,(1.271,.416,-2.83))]:
        end=np.array(tip_local)@yaw(launch[3])@g.b.T+centre
        a=np.array([1.35,.95,z])
        g.band([a,(a+end)*.5-[0,.18,0],end],.029,STRANDS)
    rail(g,(-1.424,.664,2.973),(-1.424,.664,26.695),FERRO,.071,2.673)
    for z in (-2.182,28.056,46.086):
        q=g.at(-1.431,.673,z,-PI*.5)
        q.box(0,.813,0,.166,1.684,.174,CEDAR)
        q.box(0,.993,.0,1.32,.131,.113,CEDAR,tier='join')
        lifering(q,0.,.91,.158)
    for z in (4.39,23.316,49.754):
        q=g.at(-1.462,.664,z,-PI*.5)
        q.tube((0,0,0),(0,3.51,0),.069,SPAR,8,'join')
        q.span((0,3.484,0),(0,3.681,.858),.086,.096,SPAR,'join')
        q.box(0,3.631,.839,.447,.177,.648,SPAR,tier='join',bev=.067)
        q.box(0,3.542,.839,.348,.048,.593,HOT,tier='join')
        if z>40:q.lamp(0,3.331,.839,1.633,7.88,HOT)
    # Low fence and a pedestrian wicket make the original non-driveable
    # head visibly distinct from the *open* concrete launching lane.
    g.box(.0,1.732,-6.642,4.786,.243,.281,CEDAR,True,bev=.039)
    for x in (-2.169,-.668,2.161):
        g.box(x,1.278,-6.648,.284,1.988,.284,BITUMEN,True)
        g.box(x,2.249,-6.648,.301,.139,.303,WARD,tier='join')
    g.at(a=PI).sign(-.251,1.769,6.826,2.972,.613,'ПОНТОН',FROST,NAVY)
    for j in range(7):
        z=-6.358+.608*j
        g.box(.0,1.147-.079*j,z,2.733,.164,.616,CEDAR,tier='join')
    # A ladder reaches below the minimum visible waterline.
    for s in SIDES:
        x=-1.85
        g.band([(x-.117,-.583,31.04+.374*s),(x-.117,1.211,31.04+.374*s),
                (x+.27,1.471,31.04+.374*s),(x+.619,.725,31.04+.374*s)],.057,ZINC,8)
    for y in np.arange(-.346,1.1,.247):g.box(-1.987,y,31.04,.136,.065,.768,ZINC,tier='join')

WARD='c1ba9c07'


def boathouse(f):
    # Low, open wet well on two pile-supported catwalks. The front shutter
    # retracts under the ridge, all four hauling falls terminate at the slings.
    g=f.at(10.378,0.,6.103)
    g.clear(.0,0.,12.664,22.298)
    for s in SIDES:
        q=g.at(4.099*s,.0,.0)
        q.box(.0,.591,.0,2.283,.289,19.718,BITUMEN,True)
        q.box(.0,.767,.0,2.301,.116,19.719,DECK)
        q.box(1.116*s,.798,.0,.116,.176,19.784,SPAR,tier='join')
        for z in np.linspace(-9.566,9.546,6):
            q.tube((0,-2.083,z),(0,1.121,z),.217,OLD,12)
            q.tube((0,-1.348,z),(0,.148,z),.231,'283a3602',12,'join')
            q.box(.0,.579,z,2.762,.369,.247,OLD,tier='join')
            q.box(.618*s,2.806,z,.292,4.267,.263,CEDAR)
            q.box(.618*s,.942,z,.363,.331,.392,STRAP,tier='join')
            q.span((.659*s,3.717,z),(-.499*s,4.663,z),.197,.168,SUN,'join')
            q.span((.612*s,.452,z),(-.642*s,-.61,z),.146,.146,MUTE,'join')
        q.box(.708*s,4.651,.0,.398,.347,20.07,LARCH)
        # Chamfered lower walls and clerestory. Gates slide over these
        # panels so that the operating alley stays at its full width.
        q.box(.734*s,1.852,-3.762,.22,2.181,12.181,NAVY,True)
        q.box(.738*s,3.933,-3.763,.208,1.257,12.016,PEACOCK)
        q.box(.814*s,3.169,-3.768,.191,.473,11.917,GLASS)
        for z in np.linspace(-9.57,2.032,45):
            q.box(.871*s,1.948,z,.103,2.027,.192,CERULEAN if int(z*3)%9 else PEACOCK,tier='join')
        for z in np.linspace(-9.631,2.168,13):
            q.box(.923*s,3.214,z,.177,.924,.103,SUN,tier='join')
        for y in [2.841,3.6]:
            q.box(.962*s,y,-3.752,.211,.144,12.419,FROST,tier='join')
        q.box(.62*s,2.716,-3.736,.288,3.821,12.101,NAVY,tier='join',skip='LR')
        q.collision(.59*s,2.788,.0,.288,4.07,19.661)
        # The lakeside end is a balustrade with an open view of the water.
        rail(q,(.798*s,.821,2.312),(.798*s,.821,9.791),FROST,.051,1.237)
        q.box(.791*s,1.954,6.057,.163,.111,7.672,CEDAR,tier='join')
        ringbolt(q,-.775*s,.826,8.1)
        ringbolt(q,-.775*s,.826,3.466)
        q.box(-1.11*s,.774,.0,.173,.277,19.774,RUBBER,tier='join')
        q.box(-1.272*s,4.299,.0,.155,.351,18.483,STRAP)
        q.box(-1.272*s,4.143,.0,.345,.056,18.527,IRON,tier='join')
        # Orange lower comb and two full web slings, visibly fastened.
        for z in [1.223,6.871]:
            q.box(-1.272*s,4.031,z,.622,.37,.878,OCHRE,tier='join',bev=.044)
            q.tube((-1.271*s,3.958,z),(-1.271*s,1.863,z),.049,STRANDS,8,'join')
            q.tube((-1.485*s,1.886,z),(-1.041*s,1.886,z),.185,SPAR,12,'join')
            q.span((-1.284*s,1.706,z),(-3.266*s,.747,z),.171,.064,'ad753507','join')
        drain(q,1.367*s,-8.753,-.013,4.466)
        q.tube((1.36*s,.872,-9.429),(1.36*s,.872,-4.417),.136,IRON,10,'join')
        lifering(q,-.042,2.266,2.411)
    for z in [1.223,6.871]:
        g.box(.0,.743,z,1.716,.072,.163,'ad753507',tier='join')
    g.box(.0,.626,-8.114,7.063,.381,3.678,BITUMEN,True)
    g.box(.0,2.632,-9.595,9.42,3.811,.23,CERULEAN,True)
    # Shore gate, visible from the slip. The doors are closed, no false
    # road through the bay behind them.
    gate=g.at(.0,.0,-9.713,PI)
    for s in SIDES:
        t=gate.at(1.491*s,.0,.0)
        t.box(.0,2.518,.149,2.948,3.492,.217,NAVY,bev=.023)
        shopfront(t,0,.387,2.533,2.636,1.032,4,FROST)
        t.box(.0,1.506,.363,2.883,1.648,.177,MUTE)
        t.span((-1.391*s,.823,.432),(1.293*s,2.152,.432),.135,.083,SUN,'join')
        t.box(-1.263*s,2.147,.508,.054,.629,.114,ZINC,tier='join')
        t.box(.0,3.818,.345,2.829,.322,.172,MUTE)
        t.box(.0,4.262,.158,2.727,.257,.398,BITUMEN,tier='join')
    gate.box(.0,4.361,.237,9.815,.212,.453,IRON)
    for z in np.linspace(-9.556,9.556,6):
        g.box(.0,4.826,z,9.976,.247,.233,OLD)
        for s in SIDES:
            g.span((4.908*s,4.944,z),(0.,6.811,z),.229,.243,LARCH,caps=True)
            g.span((2.196*s,4.903,z),(0.,6.177,z),.139,.137,SUN,'join')
    ridge(g,0,0,10.156,19.969,4.986,1.957,INLET,.582,.591)
    for s in SIDES:
        e=g.at(.0,.0,s*10.216,PI if s<0 else 0.)
        e.box(.0,4.844,.0,10.254,.623,.191,CEDAR)
        for i in range(-19,20):
            x=.25*i
            h=1.906-.387*abs(x)
            e.box(x,5.02+.5*h,.0,.239,h,.177,dark(FROST,.867+.029*(i%4)),tier='join')
        for k in SIDES:e.span((.0,6.988,.08),(5.566*k,4.849,.08),.167,.166,FROST,'join',True)
        e.sign(.0,5.433,.184,5.423,.862,'ЭЛЛИНГ    01',FROST,NAVY)
        for x in (-3.472,3.472):flood(e,x,4.812,.133,.702)
    for z in (-6.044,.0,6.039):strip_light(g,.0,4.505,z,2.672,HOT,.237)
    g.lamp(.0,4.307,4.914,1.717,8.316,HOT)
    g.roof(.0,.0,10.,19.913,5.782)
    # Raised apron reaches from the old pedestrian pier to the wet well.
    g.box(-6.619,.571,-4.044,3.072,.313,2.615,OLD,True)
    g.box(-6.619,.759,-4.044,3.092,.106,2.604,DECK)
    for s in SIDES:
        rail(g,(-8.069,.814,-4.044+1.238*s),(-5.131,.814,-4.044+1.238*s),FROST)
    g.live('winch',2.812,3.917,1.227)

LARCH='97694808'
OLD='624c3a08'
PEACOCK='39646707'


def trailer(f,loaded):
    # Twin axle, independent bunks, bow stop and fold-away jockey wheel.
    # The origin sits on the level surface beneath the keel.
    f.collision(.0,.484,-.357,2.964,.994,6.472)
    f.collision(.0,.469,3.994,1.614,.728,2.447)
    for s in SIDES:
        f.box(s*1.126,.506,-1.167,.137,.174,4.923,SPAR,tier='join')
        f.span((s*1.136,.506,1.236),(.0,.506,4.133),.126,.179,SPAR,'join')
        f.box(s*.784,.739,-.86,.132,.102,4.904,RUBBER,tier='join')
        for z in (-2.851,-.918,1.117):
            f.box(.784*s,.627,z,.092,.218,.088,ZINC,tier='join')
        for z in (-1.418,-.486):
            wheel(f.at(1.397*s,.36,z,PI*.5),0,0,0,.354,.267)
            f.box(.975*s,.34,z,.853,.171,.171,IRON,tier='join')
        f.box(s*1.367,.87,-.918,.514,.116,1.681,SPAR,tier='join')
        for t in SIDES:
            f.span((s*1.367,.887,-.95+.769*t),(s*1.367,.54,-.948+t*.989),.492,.077,ZINC,'join')
        f.box(1.247*s,.413,-3.681,.387,.228,.157,RED,tier='join')
        f.box(s*1.177,.477,-3.781,.146,.119,.122,ALERT,tier='join')
    f.box(.0,.49,-3.592,2.862,.226,.183,SPAR,tier='join')
    f.box(.0,.499,3.827,.189,.173,2.731,SPAR,tier='join')
    for z in (-2.851,-.918,1.117):
        f.box(0,.438,z,2.223,.139,.163,FERRO,tier='join')
        f.tube((-.238,.657,z),(.236,.657,z),.132,RUBBER,10,'join')
    f.tube((-.23,.059,4.495),(-.23,.981,4.495),.053,IRON,8,'join')
    f.box(-.107,.653,4.492,.394,.156,.186,SPAR,tier='join')
    f.box(-.233,.039,4.502,.183,.081,.218,NICKEL,tier='join')
    f.tube((0,.499,5.012),(.0,.499,5.454),.139,IRON,12,'join')
    f.span((0,.51,4.571),(0,1.667,3.966),.187,.167,SPAR,'join')
    f.tube((-.243,1.531,3.99),(.246,1.531,3.99),.177,STRANDS,16,'join')
    f.band([(.178,1.53,4.031),(.317,1.529,4.026),(.306,1.417,3.824),(.434,1.413,3.826)],.029,IRON)
    if loaded:
        # Wet boat waterline is 0.06 above lake level. At storage the
        # whole model and its own contacts lift together onto the bunks.
        p=f.pt(.0,1.247,.0)
        import forge
        forge.assets.data['equipment'].append(['Boat',p[0],p[2],f.angle(),p[1]])
        for z in (-2.221,1.22):
            f.band([(-1.177,.521,z),(-1.338,1.592,z),(-1.123,2.024,z),
                    (-.901,2.14 if z<0. else 3.343,z),(.901,2.14 if z<0. else 3.343,z),
                    (1.123,2.024,z),(1.338,1.592,z),(1.177,.521,z)],.028,OCHRE,6)
    else:
        f.band([(.0,1.53,3.871),(.0,.809,1.858),(.0,.626,.951)],.019,STRANDS,6)

RED='b8412507'
ALERT='ee902e07'

def slip(f):
    # The comb ramp has a continuous, paved underwater toe. Feather it
    # into the beach and displace the local water by the thickness laid.
    f.pad(-9.227,-6.61,8.118,16.69,2,None,1.514)
    # A shallow towing apron at the water's edge. The loaded end of a
    # trailer can be reversed here without teetering at a break in grade.
    # Ease the tow ramp into the underwater toe before the waterline.
    # Limit the grade change across a long coupe's front overhang.
    # Run out the last 13 m at decreasing grade. Keep the final point
    # below the water line so that the trailer can back right in.
    approach=[(-9.242,2.004,-16.132),(-9.241,1.955,-12.536),(-9.228,1.547,-6.673),
              (-9.243,.871,-.64),(-9.264,.596,2.081),(-9.271,.4203,4.026),
              (-9.271,.2927,5.576),(-9.271,.0002,9.819),(-9.271,-.1283,12.215)]
    haul(f,approach,7.621,2,1.823,None,.009,wet_ramp=True)
    # Pavers below the lip are free-draining and match the natural apron.
    f.paving(-9.241,-2.613,7.673,20.56,'928b7610',.032,.841)
    f.paving(-9.241,9.863,7.673,4.326,'5b5e5210',.031,.862)
    for z in np.arange(-8.49,11.971,.549):
        f.paving(-9.24,z,7.651,.091,'756e5c11' if z<6.4 else '3b443811',.047,.762)
    for s in SIDES:
        x=-9.231+3.517*s
        f.paving(x,-3.783,.128,17.886,LINEWHITE,.057,.809)
        for z,h in [(2.936,.718),(6.446,.223),(9.919,-.02)]:
            p=f.at(-9.241+s*4.324,h,z)
            p.tube((0,-1.324,.0),(0,1.531,.0),.119,SPAR,12)
            for i in range(4):
                p.tube((0,.234+i*.326,0),(0,.414+i*.326,0),.124,OCHRE if i%2 else FROST,12,'join')
            p.collision(.0,.31,.0,.262,2.457,.262)
    # A short ribbed transition to the apron of the actual boathouse.
    f.paving(10.232,-8.219,6.862,7.029,'84837710',.043,.874)
    for i in range(7):
        z=-4.374-.369*i
        f.box(10.378,.591+i*.061,z,5.472,.412,.402,CEDAR,tier='join')
    f.collision(10.378,.571,-4.58,5.432,.823,1.243)
    # The trailer manoeuvres on the landward side of the slip. Keep two
    # usable lengths free beside the stored cradle and the shore lane open.
    f.pad(-21.598,-2.74,14.064,12.181,3,1.844,4.368)
    # Spread the change from beach track to trailer stands over a full
    # drawbar length. This is still a compacted, deformable approach.
    import forge
    forge.assets.fair([(546.704,12.182,-398.169),(547.357,12.106,-403.036),
              (548.268,12.018,-409.596),(550.335,11.917,-414.644),
              (552.876,11.858,-419.035),(555.436,11.844,-422.073),
              (559.734,11.844,-422.901)],5.392,2.646,curve=True)
    f.paving(-21.518,-2.651,13.933,11.784,'a6876615',.045,1.342)
    for x in (-27.762,-23.582,-19.402,-15.222):
        f.paving(x,-2.318,.134,10.847,LINE,.062)
    for x in (-25.674,-21.491,-17.314):
        f.paving(x,3.166,4.091,.139,LINE,.064)
        f.box(x,1.993,3.217,2.176,.262,.256,OLD,True,tier='join',bev=.044)
    trailer(f.at(-25.647,1.901,-1.219,PI),False)
    f.track([(-17.18,-19.56),(-12.174,-15.311),(-9.751,-10.711),(-9.318,-5.911),(-9.284,5.977)],2.286)
    f.track([(-26.489,-13.644),(-21.289,-9.991),(-18.547,-5.881),(-17.236,1.01)],1.893)
    # Keep the signs on the inside of the fork, below the lake horizon.
    q=f.at(-3.687,1.73,-10.563,PI)
    q.box(.0,.872,.0,.123,2.392,.134,SPAR,True)
    q.sign(.0,1.726,.0,2.536,.612,'СЛИП   →',PALE,NAVY)
    q.sign(.0,1.069,.0,2.562,.514,'←   ЭЛЛИНГ',PALE,NAVY)

def parking_view(f):
    # Four cars, all looking past the same unobstructed low shore lip.
    f.pad(-53.889,-.479,20.449,9.661,3,2.041,4.322)
    f.paving(-53.902,-.485,20.314,9.58,'9a826715',.029)
    parking(f,-53.886,.216,4,4.466,6.613,PI,c=LINEWHITE)
    for x in [-60.585,-56.119,-51.653,-47.187]:
        f.box(x,2.199,3.191,2.158,.249,.268,CEDAR,True,tier='join',bev=.043)
        for s in SIDES:
            f.box(x+.77*s,2.343,3.201,.097,.04,.274,ZINC,tier='furnish')
            f.box(x+.77*s,2.211,3.056,.289,.144,.059,'d5c19307',tier='join')
    for x in [-63.655,-44.021]:
        q=f.at(x,2.057,2.869,PI)
        q.box(0,.765,0,.18,1.976,.179,CEDAR,True)
        q.sign(.0,1.547,.143,1.066,.995,'P',FROST,NAVY)
    f.track([(-78.96,-17.473),(-69.971,-12.69),(-62.641,-8.437),
             (-57.785,-5.003),(-56.217,-2.334),(-56.161,.151)])
    f.track([(-38.16,-11.086),(-45.271,-8.653),(-48.018,-6.946),(-47.143,.256)])
    f.clear(-53.881,-5.934,29.872,9.564)


def rescue(yard):
    # The existing open beach post on dunes[54]. A ventilated sunshade
    # spans the same road, the rescue boat has its own braced dry berth.
    f=yard.route('beach','dunes',54)
    f.pad(10.98,.557,7.151,13.858,3,-.036,2.911)
    f.paving(11.053,.397,6.826,13.212,'9e8d7115',.022)
    f.clear(3.229,0.,21.956,13.748)
    trailer(f.at(10.8,-.012,0.),True)
    for x in (-6.89,6.89,14.33):
        top=4.912 if x<8 else 4.322
        for z in (-5.672,.0,5.672):
            f.box(x,top*.5-.513,z,.32,top+1.156,.335,LARCH,True)
            f.box(x,.359,z,.541,1.628,.512,OLD,tier='join',bev=.066)
            f.box(x,1.141,z,.382,.173,.389,FROST,tier='join')
            f.box(x,1.361,z,.372,.226,.381,POPPY,tier='join')
            f.box(x,top-.423,z,.379,.19,.376,FERRO,tier='join')
            if x<8:
                f.span((x,3.349,z),(x*.765,4.981,z),.211,.233,LARCH,caps=True)
            if z!=0.:
                f.span((x,top-1.304,z),(x,top,z*.721),.18,.21,OLD,caps=True)
        f.box(x,top,0,.343,.337,13.49,CEDAR)
    for z in [-5.672,.0,5.672]:
        truss(f,z,-6.833,6.833,4.941,1.127,CEDAR,8,.422)
        f.span((6.827,4.838,z),(14.612,4.226,z),.212,.234,LARCH,caps=True)
    ridge(f,0,0,13.822,12.34,5.449,1.171,INLET,.557)
    q=f.at(10.833,4.723,.0,tilt=roll(-.078))
    q.box(0,0,0,8.398,.195,13.139,'a28f6905')
    for s in SIDES:
        q=f.at(0,0,s*6.428,.0 if s>0 else PI)
        q.box(0.,5.594,.0,13.903,.731,.231,PEACOCK)
        q.sign(.0,5.61,.14,9.713,.786,'СПАСАТЕЛИ   /   01',FROST,NAVY)
        lifering(q,-6.883,2.381,-.487)
        for t in SIDES:
            q.box(6.926*t,5.711,.138,.391,.91,.141,PALE,tier='join')
            q.box(6.926*t,5.711,.222,1.183,.288,.148,POPPY,tier='join')
        strip_light(q,0.,4.522,-1.621,3.348,HOT,.269)
    for x in (-6.847,6.837):
        f.box(x,.781,0,.13,1.553,11.331,OLD,True)
        for i in range(-19,20):
            f.box(x-.078,1.101,i*.287,.084,1.61,.269,WHITEW if i%7 else SUN,tier='join')
        f.box(x,1.974,.0,.299,.179,11.252,CEDAR)
    rail(f,(14.294,.0,-5.511),(14.294,.0,5.557),FROST)
    f.collision(14.295,.447,.0,.119,1.472,11.32)
    f.roof(.0,.0,13.946,12.713,6.)
    f.lamp(10.613,3.97,.619,1.13,7.473,HOT)
    f.track([(-.519,-16.887),(.379,-6.99),(.119,.571),(-.097,8.323),(-.238,15.419)])
    yard.path('Rescue',ROADS['dunes'][47:62],9.341)

WHITEW='b79c7408'

def build(yard):
    f=yard.open('marina',563.,10.,-440.,-1.4661)
    pier(yard,f)
    boathouse(f)
    slip(f)
    parking_view(f)
    rescue(yard)
    m=ROADS['marina']
    yard.path('Marina',m[4:29],9.17)
    yard.path('Slip',[*m[11:14],*[f.plan(x,z) for x,z in [(-15.879,-14.622),(-11.86,-12.39),
                    (-9.692,-8.428),(-9.284,-4.556),(-9.198,5.18),(-9.196,7.223)]]],6.661)
    yard.path('Outlook',[*m[6:9],*[f.plan(x,z) for x,z in [(-55.364,-11.927),(-51.268,-8.515),
                      (-51.141,-4.978),(-51.578,-.517)]]],5.981)
    yard.path('Trailer',[*m[9:12],*[f.plan(x,z) for x,z in [(-31.857,-11.463),(-23.674,-8.861),
                      (-19.326,-6.471),(-17.47,-2.631),(-17.259,-.208)]]],6.911)
