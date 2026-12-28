"""Directional boards at the actual decisions, sized for cockpit distance.
Survey coordinates align with the physical shoulders, not the label map.
"""
from parts import *
from east import advance

SIGNAL='19548407'
SHED='3a4b4507'
CLEAN='ede8d507'
OLD='eca03107'
GARAGE='15645007'

def point(yard,ref,x,z,a,caption,w=6.22,h=1.41,base=1.54,colour=SIGNAL,hi=False):
    # Share a draw packet with the yard if nearby. Survey only the two
    # feet under the board, preserving the planted embankment.
    y=sample_bed(x,z)
    q=Form(ref,np.array([x,y,z]),yaw(a)) if ref in yard.site else yard.open(ref,x,y,z,a)
    up=base+h
    for s in SIDES:
        at=s*w*.316
        low=q.bed(at,-.155)
        girder(q,at,-.155,low-.315,up-.137,.183 if hi else .133,ZINC,True,False)
        q.box(at,low+.049,-.155,.573,.351,.576,CEMENT,True,tier='join',bev=.044)
        q.box(at,low+.261,-.155,.349,.089,.37,IRON,tier='join')
        for side in SIDES:bolt(q,at+side*.124,low+.297,.046,.026)
        if hi:q.box(at,low+.623,-.155,.224,.52,.225,STRIPE,tier="join")
    q.clear(0,0,w+.39,.859)
    q.box(0,base+h*.5,-.05,w+.132,h+.112,.114,NICKEL,True,bev=.027)
    q.sign(0,base+h*.5,.065,w,h,caption,INK if colour==OLD else CLEAN,colour)
    for k in (.19,.81):q.box(0,base+h*k,-.152,w-.076,.063,.151,IRON,tier='join')
    return q

def build(yard):
    # The scale driver can take the foundry sidestreet before returning
    # to the eastbound transit lane; the public bypass remains unmarked.
    # Suspend it from the *inside* of the existing transit gantry.
    # A shoulder post here was completely hidden by its last column.
    line=ROADS["freight"]
    m=line[21]
    v=line[22]-line[20]
    inside=Form("weigh",np.array([m[0],sample_bed(*m),m[1]]),yaw(math.atan2(-v[0],v[1])))
    inside.sign(3.226,5.476,-9.214,6.033,.967,'ЛИТЕЙНЫЙ   →',INK,OLD)
    for x in (1.289,5.371):
        inside.box(x,5.822,-9.287,.073,1.453,.079,ZINC,tier="join")
    point(yard,'wheel-shop',-856.178,441.484,1.578,'✈    АНГАР  03   →',6.72,1.344)
    # Back of the wheel shop leads to Haul, which joins the old cargo road.
    point(yard,'old-yard',-697.841,564.314,1.877,'✈    АНГАР  03   →',5.942,1.258,1.438)
    # Existing highway panels lead to the perimeter road. Separate the
    # specific cargo apron and test hangar at the next two forks.
    point(yard,'depots-east',155.707,734.68,1.5718,'✈    АНГАР  03   ↑',6.947,1.461)
    point(yard,'apron',561.833,750.72,1.6328,'✈    АНГАР  03   →',7.39,1.571)
    # Flush amber exit indicator on the grass *beyond* the taxiway.
    # From the south-facing timing lane turn right to leave the perimeter.
    x,z,a=1002.341,1185.176,2.976
    q=Form('belfast',np.array([x,sample_bed(x,z),z]),yaw(a))
    for s in SIDES:
        q.box(s*2.35,.265,-.07,.42,.78,.462,IRON,True,tier='join')
        q.box(s*2.35,.05,-.07,.714,.22,.715,CEMENT,tier='join')
    q.box(0,1.086,-.136,7.85,1.288,.362,INK,True,bev=.122)
    q.sign(0,1.083,.112,7.731,1.133,'ПИТ-БОКСЫ    →',INK,OLD)
    point(yard,'east-forest',471.6,1065.611,-1.6899,'ПИТ-БОКСЫ    →',6.313,1.393,1.374,GARAGE)
    # Extra slat on the existing two-post flight perimeter gantry.
    p=yard.open('waywest',336.757,23.087,767.207,-.06536)
    p.sign(0,1.241,.142,5.84,.981,'←   ДРИФТ-ПАРК',CLEAN,GARAGE)
    p.box(0,1.241,.076,5.839,.147,.097,NICKEL,tier='join')
    point(yard,'depots-west',-54.295,708.76,-1.5728,'←   ПИТ-БОКСЫ',6.769,1.51,1.72,GARAGE)
    # The first board gives braking distance; the nearer pair points to
    # the actual slip. Both faces are independent of the traffic direction.
    north,south=(1721.198,15.735),(1898.635,-661.402)
    point(yard,'exit414',*north,-.002,f'АЗС     {advance(north,428)} м   →',8.298,1.977,2.317,GARAGE,True)
    point(yard,'exit464',*south,3.0845,f'←   АЗС    {advance(south,449)} м',8.913,2.041,2.361,GARAGE,True)
