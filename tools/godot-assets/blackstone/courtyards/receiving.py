"""Freight Street, receiving plant. Positive X looks north from the truck lane."""
import math
from parts import *

def repeater(f, side):
    # Read the deck from both driving positions. At the old 8 m setback
    # either an A-pillar or the centre mirror hid the digits in most cars.
    # Place both posts beyond the taper and on the dispatch shoulder. The
    # west one sits inside the line of the transit shed. Carry the cabinet
    # on the inboard cantilever, clear of mirrors and steering sweeps.
    distance=32.37
    offset=9.705 if side>0 else 9.086
    lean=math.atan((offset-4.5)/distance)
    base=f.at(offset,0,side*distance,(PI if side>0 else 0)-side*lean)
    rise=.824
    board=base.at(0,rise,0)
    post=-side*(.942 if side>0 else .84)
    # Keep the rear legend clear. Both ties and the post terminate at the
    # bearing shelf. The enclosure closes on that shelf without a gap.
    girder(base,post,0,-.074,1.982+rise,.244,IRON)
    base.box(post,.823,0,.354,1.401,.341,STRIPE,tier='join',bev=.032)
    base.box(post,1.531,0,.38,.064,.369,IRON,tier='join',bev=.015)
    board.box(post*.52,2.008,0,abs(post)+.417,.109,.33,IRON,tier='join',bev=.016)
    board.span((post,1.488,0),(post*.056,1.974,0),.089,.091,ZINC)
    for k in SIDES:
        board.box(post+.132*k,1.939,0,.052,.04,.327,IRON,tier='furnish')
        board.box(post+.132*k,1.939,-.171,.036,.034,.023,NICKEL,tier='bolt')
        board.box(post+.132*k,1.939,.171,.036,.034,.023,NICKEL,tier='bolt')
    # Separate collision for the actual head, whose lower lip is just over
    # 2.8 m. The road-side end clears the chase lens near the shoulder.
    board.box(0,2.626,0,3.258,1.127,.37,IRON,tier='join',bev=.071)
    board.collision(0,2.626,0,3.258,1.127,.399)
    board.box(0,2.626,.182,3.051,.895,.076,RUBBER,tier='join',bev=.029)
    board.box(0,3.189,.137,3.34,.073,.729,ZINC,tier='join',bev=.022)
    board.box(0,3.139,.481,3.297,.083,.061,IRON,tier='join')
    for s in SIDES:
        board.box(s*1.584,2.615,.196,.059,.84,.042,AMBER,tier='furnish')
        board.box(s*1.394,2.579,-.211,.098,.893,.068,PLATE,tier='furnish')
        for d in SIDES:
            board.box(s*1.586,2.618+d*.446,.204,.044,.044,.04,NICKEL,tier='bolt')
    board.live('repeat',0,2.621,.244,.0095)
    back=board.at(0,0,0,PI)
    back.sign(0,2.602,.235,2.482,.729,"ДО 60 т",PALE,INK,False)
    for k in SIDES:
        bollard(base,post,-.015,k*.762,1.046)

def detector(f):
    # A single sealed amplifier beside the weighbridge. Leave the speaker
    # here, beside the car, even when both visual repeaters are far away.
    t=f.at(10.251,0,0,PI/2)
    t.box(0,2.205,.364,.676,.801,.376,IRON,tier='join',bev=.038)
    t.box(0,2.234,.548,.563,.589,.041,INK,tier='furnish')
    for i in range(-4,5):
        t.box(0,2.255+i*.055,.572,.466,.024,.038,NICKEL,tier='bolt')
    t.box(0,2.642,.46,.742,.055,.633,ZINC,tier='furnish')
    t.box(0,1.946,.575,.082,.022,.021,HOT,tier='furnish')
    t.live('weigh_bell',0,2.24,.606)
    t.tube((0,2.533,.29),(0,4.981,.29),.032,INK,8,'furnish')
    for h in [3.057,4.67]:
        t.box(0,h,.266,.085,.057,.151,PLATE,tier='furnish')

def scales(yard):
    f=yard.open('weigh',-1081.,24.01,407.,-1.46)
    center=4.5
    scale=f.at(center,0,0)
    # A level foundation to all four load cells; the road itself remains
    # a continuous option at the south edge of the canopy.
    f.pad(0,0,21.,34.,2)
    f.pad(11.386,0,10.38,18.884,2,0.,4.6)
    f.roof(0,0,20.9,17.844,7.23)
    scale.gate('scale',0,0,4.68,13.16)
    scale.pad(0,0,5.67,14.18,2,0.,6.85)
    scale.paving(0,0,5.526,14.68,PATCH,.029,.692)
    # Steel perimeter and removable inspection covers flush with the apron.
    scale.paving(0,0,4.83,13.48,'393c3b11',.042)
    for n in range(5):
        d=(n-2)*2.645
        scale.paving(0,d,4.64,2.609,'737a7910',.049)
        for t in SIDES:
            scale.paving(2.107*t,d,.344,2.459,'c3843111',.055)
            for k in SIDES:
                scale.paving(t*1.806,d+k*1.052,.096,.096,'37383311',.062)
    for s in SIDES:
        f.ribbon([(s*8.766,-22.),(s*8.766,21.)],.141,WHITE,.046)
        scale.paving(0,s*7.022,4.93,.305,WHITE,.049)
        scale.paving(0,s*5.094,.181,1.732,WHITE,.059)
        scale.paving(0,s*5.094,1.791,.18,WHITE,.062)
        scale.paving(0,s*1.918,3.535,.133,LINE,.061)
        q=f.at(0,0,0,0 if s==1 else PI)
        q.arrow(center*s,14.151,PI,.973,LINE)
        q.arrow(-4.347*s,13.653,0,1.17,WHITE)
        # Flush crossing with two broad bands. Amber guides carry the
        # through-traffic from the old lane towards the passing side.
        q.ribbon([(1.35*s,6.071),(1.35*s,14.1),(.89*s,18.76),(0.,23.)],.114,LINE,.052)
        q.ribbon([(7.432*s,6.071),(7.432*s,14.1),(6.62*s,18.92),(4.628*s,24.3)],.141,LINE,.052)
        clippings(q,.797*s,6.13,.955,4.75,4,LINE)
        scale.ribbon([(s*2.319,-6.58),(s*2.319,6.58)],.155,LINE,.069)
    for a in range(-2,3):
        f.paving(4.35*a,0,.864,.131,AMBER[:6]+'11',.062)
    for s in SIDES:
        for i in [-8.397,0.,8.397]:
            girder(f,10.256*s,i,-.038,6.34,.414,MARINE)
            f.box(s*10.256,.972,i,.519,1.751,.529,STRIPE,tier='join',bev=.029)
            f.span((s*10.256,4.11,i),(s*7.847,5.868,i),.244,.263,PLATE)
            if s==1:
                truss(f,i,-10.344,10.344,5.922,.874,MARINE,10,.761)
                for z in SIDES:
                    strip_light(f,z*4.631,5.496,i,3.952,COOL,.42)
        f.box(s*10.224,6.164,.0,.362,.462,17.412,MARINE)
        f.box(s*10.213,5.281,0,.293,.693,17.17,SHEET,tier='join')
        f.box(s*10.227,4.935,0,.348,.115,17.12,GOLD,tier='join')
        f.lamp(s*4.632,5.297,0,3.39,10.54,COOL)
        q=f.at(0,0,8.805*s,0 if s>0 else PI)
        q.box(0,6.042,0,21.7,1.239,.351,MARINE)
        q.box(0,5.443,.054,21.673,.164,.361,CREAM,tier='join')
        q.box(center*s,5.46,.136,7.666,.171,.35,AMBER,tier='join')
        q.sign(center*s,6.116,.201,7.696,.992,'ВЕСОВАЯ   ↓',INK,AMBER,False)
        q.sign(-4.54*s,6.13,.203,7.578,.943,'ОБЪЕЗД   ↓',CREAM,MARINE,False)
        q.box(0,6.157,.195,.054,.78,.08,ZINC,tier='join')
        for t in SIDES:
            q.box(t*10.271,6.085,.211,.873,1.06,.107,STRIPE,tier='join')
            q.box(t*9.39,5.46,.104,.312,.27,.374,GLOW,tier='join')
            drain(q,t*10.543,-.174,-.07,6.67)
        q.collision(0,5.999,.0,21.65,1.33,.428)
        repeater(f,s)
    detector(f)
    ridge(f,0,0,21.587,17.638,6.741,.938,SHEET,.387,1.025)
    # Dispatch. Access is from the control alley behind the roof line.
    q=f.at(13.624,0,-.341,PI/2)
    watch(q,9.362,5.135,4.436,PLATE,1.493)
    q.box(0,.307,2.641,9.471,.164,.281,ZINC,tier='join')
    q.box(0,.715,2.621,9.467,.121,.256,AMBER,tier='join')
    q.sign(-2.486,1.077,2.626,3.346,.544,'ПРИЁМКА   /   05',PALE,MARINE)
    for z in [-3.35,2.41]:
        f.paving(10.251,z,.397,4.403,'40434811',.043)
        for i in range(-7,8):f.paving(10.25,z+i*.264,.318,.106,'85847b11',.054)
    # Hold a tractor and semi clear of both the dispenser and the bypass.
    yard.transplant("stump",-1075.12,430.26)  # former verge in the trailer lay-by
    f.pad(-17.26,-1.445,14.118,43.941,2)
    f.paving(-17.541,-2.16,13.84,42.841,'88807110',.033,1.13)
    for s in SIDES:
        f.ribbon([(-10.164,-19.),(-17.273+s*2.258,-11.),(-17.273+s*2.258,8.73),(-10.204,17.462)],.13,WHITE,.059)
        f.paving(-17.273,s*9.687,4.556,.13,LINE,.059)
    f.track([(-6.14,-23.9),(-8.04,-18.54),(-15.148,-10.),(-17.2,-4.158),(-17.1,5.286),(-14.18,11.754),(-7.12,19.016)],2.286)
    clippings(f,-12.638,-2.428,2.162,12.42,8,WHITE)
    # Supply risers from the numbered reservoir behind dispatch.
    pipe(f,[(15.984,2.836,2.946),(17.36,2.836,2.946),(17.79,3.335,2.946),
            (17.79,3.335,-.29),(17.79,4.12,-.94),(17.79,4.12,-12.),
            (17.79,.138,-12.0)],.088,NICKEL,8)
    for z in [-1.141,-6.263,-11.41]:
        girder(f,17.78,z,-.11,4.012,.221,PLATE)

def build(yard):
    scales(yard)
    receiving_bin(yard)

def receiving_bin(yard):
    # The grain/aggregate vehicle turns left after the weighbridge. Filled
    # hoppers sit on the side of the grate; an elevator feeds the existing
    # twin drums at (-1006.06,359.85). Do not build a second silo.
    f=yard.open('tips',-1006.,24.,390.,-PI/2)
    f.pad(1.37,0,20.98,44.86,2)
    f.paving(.524,.681,14.04,32.561,PAVING,.032)
    f.roof(1.2,0,14.83,21.14,9.33)
    for s in SIDES:
        f.track([[-16.75,-46.],[ -15.25,-41.87],[-10.56,-36.153],[-3.489,-31.481],[-.61,-26.396],[s*.38,-19.77],
                 [s*.51,0.],[s*.36,17.87],[-.906,25.22],[-4.67,30.344],[-14.,37.652],[-26.22,43.014]],2.11 if s==-1 else 1.822)
        f.ribbon([(s*3.851,-18.),(s*3.851,17.)],.156,WHITE,.046)
        q=f.at(0,0,s*10.22,0 if s==1 else PI)
        q.box(0,8.739,0,11.154,1.37,.176,REDROOF)
        q.box(0,8.129,.055,11.372,.314,.424,GOLD,tier='join')
        q.sign(0,8.75,.113,7.387,.953,'ПРИЁМ   /   ЩЕБЕНЬ',PALE,OXIDE)
        for t in SIDES:
            q.box(t*5.312,7.429,.043,.287,.617,.171,GLOW,tier='join')
            q.span((t*3.178,8.139,.011),(t*5.336,6.444,.011),.244,.225,MARINE)
        q.collision(0,8.739,0,11.12,1.6,.21)
        strip_light(q,0,7.853,0,4.418,HOT)
    f.arrow(0,-15.571,0,1.28)
    f.arrow(0,15.389,0,1.28)
    f.paving(0,0,6.287,9.815,'30373911',.042)
    for i in np.arange(-4.58,4.721,.288):f.paving(0,i,6.025,.155,'6a6b6111',.047)
    for i in range(-2,3):f.paving(i*.991,0,.165,9.729,'97978011',.052)
    for s in SIDES:
        clippings(f,s*3.419,0,.561,9.736,10,LINE)
        for z in [-9.834,-3.267,3.267,9.834]:
            girder(f,5.47*s,z,-.064,8.856,.469,dark(MARINE,.97))
            f.box(s*5.47,.888,z,.631,1.977,.714,STRIPE,tier='join')
            if s==1:truss(f,z,-5.43,5.43,8.196,1.337,IRON,8,.694)
        f.box(5.47*s,7.961,0,.171,2.1,20.2,TIN)
        f.box(5.47*s,6.891,0,.358,.195,20.274,ZINC,tier='join')
        drain(f.at(5.52*s,0,0,-s*PI/2),-9.23,0,-.124,8.95)
        f.lamp(0,7.79,s*9.34,3.61,14.83)
    ridge(f,0,0,11.391,20.19,9.028,1.326,REDROOF)
    # Backwall has three raised wind screens; wheel-height base doubles
    # as a retaining sill for the mound and supports the dust extraction line.
    f.box(-5.681,2.987,0,.391,6.7,19.86,SHEET,True)
    f.box(-5.436,.519,0,.805,1.46,19.911,CONCRETE,tier='join')
    f.box(-5.352,1.262,0,.821,.114,20.081,AMBER,tier='join')
    for s in [-6.649,0.,6.649]:
        q=f.at(-5.49,0,s,-PI/2)
        duct(q,0,4.228,.066,4.84,1.84,NICKEL,12)
        q.box(0,3.109,-.674,4.135,2.854,1.235,PLATE,tier='join')
        q.box(0,4.852,-.664,2.313,1.578,.958,TIN,tier='join')
        q.tube((0,5.623,-.655),(0,6.421,-.655),.533,IRON,10,'join')
        q.box(0,6.413,-.662,6.658,1.094,1.222,TIN)
    f.collision(-6.224,3.117,0,1.178,3.065,17.41)
    # Retaining cradle. The feed trench is closed by load-bearing grating.
    f.box(8.257,.861,0,6.146,2.203,14.,CONCRETE,True)
    for i in [-1,0,1]:
        t=f.at(8.44,0,4.414*i)
        chute(t,0,0,2.422,2.443,5.218,4.288,.857,OXIDE)
        ballast(4.991,4.051,t.at(0,4.839,0),.795,103+i,37)
        for u in SIDES:
            t.box(2.439*u,3.29,-2.14,.186,3.271,.192,IRON,tier='join')
            t.box(2.439*u,3.29,2.14,.186,3.271,.192,IRON,tier='join')
        t.at(a=PI/2).sign(0,1.056,3.301,2.797,.672,('0 / 8','8 / 16','16 / 32')[i+1],INK,PALE)
    # Dust enclosure, drying elevator and covered feed to the 32.8 m roof.
    for s in SIDES:
        girder(f,11.463,s*6.857,-.22,7.228,.317,IRON)
        f.span((11.519,5.586,s*6.837),(9.285,7.919,s*6.837),.194,.153,IRON)
        f.box(11.614,3.914,s*4.674,.17,6.336,4.218,REDROOF)
    f.at(8.48,7.932,0,tilt=roll(-.239)).box(0,0,0,7.035,.172,14.632,TIN)
    f.live("motor",12.471,4.333,-4.019)
    f.box(13.266,8.922,-4.019,2.958,18.624,2.709,TIN,True)
    f.box(13.213,18.409,-4.021,3.489,1.116,3.021,REDROOF)
    for z in [-5.334,-2.71]:
        for x in [11.796,14.779]:
            f.box(x,9.293,z,.236,18.418,.225,MARINE)
    for y in [4.131,8.96,12.611,17.15]:
        f.box(13.312,y,-4.,3.373,.271,3.055,AMBER)
    ladder(f,13.314,-.06,-2.59,17.563,AMBER,True)
    conveyor(f,(14.14,16.734,-4.071),(30.185,33.354,-4.126),1.838,PLATE,True)
    # The fill line physically returns into the drum cap.
    f.box(30.19,32.891,-4.126,1.79,3.683,1.876,TIN)
    f.box(30.19,34.817,-4.126,2.389,.316,2.713,AMBER)
    conveyor(f,(9.29,2.098,4.884),(11.952,3.617,-3.884),1.073,NICKEL,True)
    pipe(f,[(-6.441,6.113,9.7),(-6.441,6.113,10.376),(-6.441,7.113,11.01),(-6.441,9.949,11.01)],.56,NICKEL)
    # Different radii for the trailer and car paths across the apron.
    f.ribbon([(-12.98,-48.),(-12.661,-44.),(-9.561,-40.),(-2.893,-35.91),(1.744,-31.53),(3.851,-25.34),(3.851,-18.)],.15,LINE,.055)
    f.ribbon([(3.851,17.),(3.851,24.267),(1.114,30.146),(-2.461,34.342),(-14.271,42.685)],.15,LINE,.055)
    yard.path('Bin',[(-1057.2,409.79),(-1048.34,408.44),(-1043.19,405.14),(-1034.71,395.73),(-1030.37,392.22),(-1024.64,390.42),(-1016.34,390.13),(-996.51,390.02),
            (-984.449,390.344),(-978.854,392.55),(-973.361,397.114),(-964.619,409.539),
            (-957.941,416.915),(-950.02,421.64)],7.34)
