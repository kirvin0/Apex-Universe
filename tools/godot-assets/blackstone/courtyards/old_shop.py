"""West works. A widened cross bay in the old brick erecting shop.
The original through road still runs along the 54 m nave. One of its three
former loading shelters has become the south return to Freight Street.
"""
from parts import *

def arch(f):
    # Local +Z points out, the face datum is the middle of a 640 mm wall.
    b=2.15
    a=1.96
    def crown(u):return 7.23-.67*(u/a)**2
    for s in SIDES:
        f.box(s*2.479,4.52,0,1.04,10.05,.64,BRICK,skip='UD')
    f.box(0,.728,0,3.92,2.77,.64,BRICK)
    f.box(0,.2,0,6.,.76,.73,CLINKER,tier='join')
    f.box(0,.664,0,6.,.15,.84,SILL,tier='join',bev=.04)
    f.box(0,2.107,0,4.36,.231,.938,SILL,tier='join',bev=.04)
    for s in SIDES:
        f.box(s*1.911,4.39,0,.101,4.55,.18,INK,tier='join')
        f.box(s*2.054,4.41,.335,.167,4.48,.126,dark(BRICK,1.14),tier='join')
        f.box(s*1.958,4.43,.178,.104,4.39,.126,ZINC,tier='furnish')
    for j in range(10):
        u=(j/5-1)*a;v=((j+1)/5-1)*a
        h,k=crown(u),crown(v)
        for t in SIDES:
            p=[(u,h,t*.32),(v,k,t*.32),(v,9.546,t*.32),(u,9.546,t*.32)]
            uv=[(x,y) for x,y,z in p]
            f.face(p[::t],BRICK,uv[::t])
        f.face([(u,h,-.32),(v,k,-.32),(v,k,.32),(u,h,.32)],CLINKER)
        f.span((u,h+.087,.36),(v,k+.087,.36),.138,.284,dark(SALMON,.85+j%3*.065),'join')
        f.span((u,h-.046,.007),(v,k-.046,.007),.172,.104,MARINE,'join')
        f.face([(u,b,0),(v,b,0),(v,k,0),(u,h,0)],GLASS)
    f.box(0,7.353,.391,.321,.48,.203,SILL,tier='join',bev=.039)
    for i in range(-2,3):
        x=i*.653
        f.box(x,(crown(x)+b)*.5,0,.053 if i else .093,crown(x)-b,.107,MARINE,tier='join')
    for i in range(7):
        y=b+.04+i*.705
        f.box(0,y,0,3.85,.052 if i!=4 else .112,.103,MARINE,tier='join')
    for t in [-.67,.67]:
        f.span((t,6.42,0),(t*1.58,crown(t*1.58),0),.062,.062,INK,'furnish')
    f.box(0,8.35,.351,6.02,.16,.144,CLINKER,tier='join')
    f.box(0,9.24,.386,6.02,.235,.25,BRICK,tier='join')
    for j in range(7):f.box(-2.51+.82*j,9.036,.414,.261,.23,.162,SALMON,tier='furnish')

def end(f,exit_west):
    # Retain the old dock plates on the two masonry wings at ±10.15 m.
    for s in SIDES:
        f.box(s*10.15,4.52,0,10.74,10.07,.675,BRICK)
        f.box(s*10.15,.21,.023,10.74,.81,.81,CLINKER,tier='join')
        f.box(s*10.15,.683,.09,10.73,.14,.759,SILL,tier='join')
        for u in (5.16,14.94):
            f.box(s*u,4.494,.23,.715,10.16,.54,dark(BRICK,1.09))
            f.box(s*u,1.038,.254,.87,2.49,.71,CLINKER,tier='join',bev=.052)
            f.box(s*u,2.264,.255,.911,.144,.827,LIME,tier='join')
            f.box(s*u,9.11,.29,.88,.39,.61,SILL,tier='join')
        f.box(s*10.15,7.957,.343,8.53,1.98,.158,IRON,tier='join')
        for j in range(11):
            f.box(s*10.15-3.78+j*.755,7.954,.436,.69,1.737,.046,'4a687202' if j%3 else '67828b02',tier='join')
        f.box(s*10.15,7.99,.474,8.32,.058,.103,INK,tier='furnish')
        f.box(s*10.15,6.91,.413,8.82,.16,.432,LIME,tier='join')
        if (s==1)==exit_west:
            f.box(s*10.15,2.327,.375,6.42,4.86,.24,CLINKER,tier='join')
            door(f,s*10.15,-.06,.53,5.55,4.61,dark(MARINE,1.2),sill=False)
        else:
            personnel(f,s*8.,-.15,.42,OXIDE)
            duct(f,s*11.74,3.32,.36,3.0,1.4,IRON)
            radiator(f,s*12.21,1.44,.32,1.86,.93)
            f.span((s*12.12,2.02,.59),(s*12.12,2.724,.59),.095,.148,NICKEL,'furnish')
            f.sign(s*7.99,2.77,.48,1.482,.463,"СМЕНА",PALE,MARINE,False)
        flood(f,s*10.15,5.52,.47,1.44,HOT)
    f.box(0,8.01,0,9.77,3.053,.68,BRICK)
    for s in SIDES:
        a,b=-15.53,15.53
        for sign in SIDES:
            p1,p2=(0,15.53) if sign>0 else (-15.53,0)
            h,k=(12.24,9.585) if sign>0 else (9.585,12.24)
            points=[(p1,9.54,.236*s),(p2,9.54,.236*s),(p2,k,.236*s),(p1,h,.236*s)]
            f.face(points[::s],REDROOF,[(x,y) for x,y,z in points][::s])
    f.box(0,9.49,.332,31.12,.268,.49,CLINKER,tier='join')
    interior=f.at(a=PI)
    for s in SIDES:
        q=interior.at(s*9.711,0,.37)
        q.box(0,3.027,0,9.44,6.002,.154,dark(CLINKER,1.41),tier='join')
        q.box(0,6.174,.126,9.653,.354,.232,IRON,tier='join')
        q.box(-4.688*s,3.19,.166,.314,6.662,.461,IRON)
        q.box(-4.714*s,1.097,.275,.382,2.431,.49,STRIPE,tier='join')
        q.box(-4.674*s,4.236,.392,.236,.163,.089,GLOW,tier='join')
        if (s==-1)==exit_west:
            door(q,0,-.077,.15,5.73,4.619,dark(MARINE,.79),sill=False)
            q.box(0,2.43,.272,5.647,.163,.213,AMBER,tier='join')
            q.sign(0,3.681,.277,2.633,.645,'РЕЗЕРВ',INK,PALE)
        else:
            q.box(0,3.563,.234,8.52,.263,.346,MARINE,tier='join')
            personnel(q,1.811*s,-.056,.226,OXIDE)
            q.box(-1.849*s,1.44,.252,2.95,2.672,.58,dark(PLATE,.86),tier='join',bev=.066)
            for x1 in (-2.772,-1.855,-.937):
                q.box(x1*s,1.439,.545,.869,2.452,.06,NICKEL,tier='join')
                q.box(x1*s,1.897,.579,.522,.247,.057,INK,tier='furnish')
                for i in range(3):q.box(x1*s+.129*(i-1),1.91,.612,.072,.077,.032,AMBER if i%2 else MARINE,tier='furnish')
                q.band([(x1*s,2.655,.417),(x1*s,3.128,.417),(x1*s+.516,3.683,.306),(x1*s+.516,4.531,.268),(4.34*s,4.593,.268)],.048,IRON,6,'furnish')
            q.sign(s*1.831,2.844,.195,2.28,.434,'ЭЛЕКТРОЦЕХ',PALE,OXIDE,False)
            q.box(0,4.678,.14,9.686,.208,.266,NICKEL,tier='join')
            ladder(q,s*3.679,-.281,.22,6.945,AMBER,True)
            rail(q,(-3.87,6.262,.963),(3.34,6.262,.963))
            q.box(0,6.062,.54,9.098,.182,1.318,NICKEL,tier='join')
            for n in range(-4,5,2):q.span((n,4.997,.191),(n,6.057,1.133),.127,.146,IRON,'join')
        strip_light(q,0,5.863,.725,2.291,HOT)
    q=interior
    q.box(0,6.383,.378,9.523,.206,.209,MARINE,tier='join')
    q.sign(0,7.492,.395,7.982,.959,'КАРЬЕР   ↑' if exit_west else 'ВЕСОВАЯ   ↑   /   ПЕРРОН',INK,GOLD)
    # Later orange frame stands proud of the cut-back brick reveals.
    door(f,0,-.183,.158,9.514,6.67,OXIDE,True,False)
    for s in SIDES:
        f.box(s*4.876,3.184,.33,.396,6.87,.496,OXIDE,bev=.043)
        f.box(s*4.876,1.052,.596,.399,2.331,.068,STRIPE,tier='join')
        f.box(s*4.876,5.938,.667,.223,.48,.126,GLOW,tier='join')
    f.box(0,7.114,.355,10.409,.42,.674,dark(OXIDE,1.2))
    if exit_west:
        f.sign(0,6.891,.761,7.335,.621,'ПЕРРОН   →     /    ВЕСЫ   ↑',PALE,MARINE)
        f.box(0,6.88,.715,7.461,.712,.112,MARINE,tier='join')
    f.sign(0,8.19,.411,7.62,1.125,'ЛИТЕЙНЫЙ   •   03',INK,'ddbc8807')
    duct(f,0,10.586,.248,4.3,1.068,IRON,9)
    for s in SIDES:
        f.span((s*15.84,9.67,.466),(0,12.396,.466),.28,.27,NICKEL,'join')

def gantry(f,at,offset,limit,y,c=AMBER,low=2.35):
    # Carriage parks over a machine bed, never over the driveable lane.
    for s in SIDES:
        f.box(0,y,at+s*.816,limit*2.,.84,.336,c)
        for t in SIDES:f.box(0,y+t*.41,at+s*.816,limit*2.+.13,.09,.46,dark(c,.86),tier='join')
        for j in range(-int(limit),int(limit),3):f.box(j,y,at+s*.816,.075,.84,.47,c,tier='furnish')
        f.box(s*limit,y+.1,at,.53,.73,2.41,IRON,tier='join')
    f.box(offset,y+.18,at,2.84,.394,2.22,IRON,tier='join')
    f.box(offset+.83,y+.68,at,.82,.872,1.21,CARMINE,tier='join',bev=.054)
    f.tube((offset-.8,y+.69,at-.87),(offset-.8,y+.69,at+.87),.441,ZINC,12,'furnish')
    for s in SIDES:
        f.span((offset-.8,y+.23,at+s*.51),(offset-.8,low+.64,at+s*.334),.054,.049,WIRE,'join')
        f.box(offset-.8,low+.46,at,.42,.58,.926,STRIPE,tier='join')
    u=offset-.8
    f.band([(u,low+.43,at),(u,low-.021,at),(u-.16,low-.17,at),(u-.127,low-.44,at),(u+.143,low-.494,at),(u+.238,low-.243,at)],.083,NICKEL,8,'furnish')
    f.sign(0,y,at+1.055,2.55,.56,'10 т',INK,GOLD,False)

def lathe(f,width=5.86,tint=MARINE):
    w=width
    f.box(0,.03,0,w+.57,.271,1.975,CEMENT,tier='join',bev=.084)
    f.collision(0,.91,0,w+.41,2.,1.78)
    for s in SIDES:
        f.box(s*w*.34,.719,0,w*.244,1.19,1.39,tint,tier='join',bev=.097)
        f.box(s*w*.34,.716,.726,w*.185,.768,.045,IRON,tier='furnish')
        f.box(s*w*.34,.712,.768,w*.161,.663,.041,dark(tint,1.12),tier='furnish')
    f.box(0,1.245,0,w,.298,1.221,tint,tier='join',bev=.07)
    for side in SIDES:f.box(0,1.439,side*.414,w-.25,.109,.154,ZINC,tier='furnish')
    f.box(-w*.372,1.852,0,1.227,1.164,1.48,tint,tier='join',bev=.128)
    f.box(w*.36,1.745,.022,.69,.79,.919,tint,tier='join',bev=.072)
    f.box(.938,1.25,.683,1.164,.548,.469,OXIDE,tier='join')
    f.tube((-w*.33,1.891,0),(w*.304,1.891,0),.221,NICKEL,12,'furnish')
    f.tube((-w*.292,1.891,0),(-w*.216,1.891,0),.469,IRON,12,'furnish')
    f.tube((-w*.224,1.891,0),(-w*.207,1.891,0),.413,ZINC,12,'bolt')
    for i in range(3):f.tube((-w*.436+i*.366,2.063,.697),(-w*.436+i*.366,2.063,.837),.109,ZINC,8,'furnish')
    f.tube((.922,1.217,.819),(.922,1.217,1.065),.211,IRON,12,'furnish')
    f.box(-w*.381,1.664,.773,.366,.138,.059,HOT,tier='bolt')

def side_door(f):
    g=f.at(15.10,0,6,-PI/2)
    for s in SIDES:
        g.box(s*6.92,4.522,0,4.184,10.06,.705,BRICK)
        g.box(s*6.89,.215,.039,4.18,.88,.809,CLINKER,tier='join')
        g.box(s*4.85,3.072,0,.291,6.852,1.139,IRON)
        g.box(s*4.78,1.215,0,.371,2.736,1.22,STRIPE,tier='join',bev=.044)
        # Truncated lintel and saw-cut edge of the former pedestrian wicket.
        g.box(s*5.25,4.813,.44,.51,9.43,.345,dark(BRICK,1.22))
        g.box(s*5.96,2.312,.421,.185,4.79,.396,OXIDE,tier='join')
        g.box(s*5.74,4.605,.42,.77,.252,.39,OXIDE,tier='join')
        for y in (1.14,3.29,4.13):
            g.box(s*5.782,y,.443,.29,.26,.374,NICKEL,tier='furnish')
            bolt(g,s*5.786,y,.629,.053)
        g.box(s*4.84,5.571,-.623,.177,.394,.156,GLOW,tier='join')
    g.box(0,7.931,.0,9.677,3.243,.707,BRICK)
    g.box(0,6.286,0,10.17,.54,1.24,IRON,True)
    g.box(0,7.868,.355,10.228,1.96,.21,REDROOF,tier='join')
    g.at(a=PI).sign(0,5.841,1.316,7.618,.949,'ПЕРРОН   ↑     /    03',INK,GOLD)
    for s in SIDES:
        g.box(s*2.664,6.136,-1.15,.135,.688,.315,ZINC,tier='join')
        g.box(s*4.82,2.547,-.613,.128,.511,.155,HOT,tier='join')
    g.box(0,6.271,-.65,8.936,.15,.058,AMBER,tier='join')
    # Late lean-to. Brackets line up with the new cut. The opening sees sky
    # right through the yard, and the outermost post clears the gate swing.
    g.pad(0,12,11.44,24,2,-.274,10.)
    g.paving(0,12,11.44,24,PATCH,.024,1.02)
    g.roof(0,11.99,10.52,23.98,5.75)
    for s in SIDES:
        for i,z in enumerate([.81,8.,15.4,22.94]):
            a=5.964-z*.043
            girder(g,s*5.22,z,-.414,a,.334,PLATE)
            g.span((s*5.22,a-1.42,z),(s*3.48,a-.208,z),.22,.19,PLATE,'join')
            if s==-1:
                g.box(0,a-.118,z,10.58,.342,.221,MARINE)
                strip_light(g,0,a-.454,z,2.835,HOT)
            if i==3:
                g.box(s*5.22,.67,z,.435,2.142,.424,STRIPE,tier='join',bev=.033)
                g.box(s*5.219,3.48,z+.216,.132,.512,.088,GLOW,tier='join')
        g.span((s*5.226,5.81,.68),(s*5.226,4.752,23.51),.204,.431,IRON)
        g.span((s*5.561,5.91,.54),(s*5.561,4.922,23.57),.158,.24,NICKEL,'join')
        for k in range(3):
            p=g.at(s*5.29,0,4.479+7.385*k,-s*PI/2)
            # Deep corrugated eaves taper away from the brick wall.
            p.box(0,4.45-k*.323,.046,7.342,2.093,.204,SHEET)
            p.box(0,3.385-k*.323,.144,7.386,.154,.181,PALE,tier='join')
            p.box(0,3.273-k*.323,.144,7.386,.09,.181,OXIDE,tier='join')
            for j in np.arange(-3.04,3.59,1.276):p.box(j,4.434-k*.323,.166,.062,2.02,.087,ZINC,tier='furnish')
        g.ribbon([(s*3.967,1.2),(s*3.967,23.5)],.126,LINE)
        g.ribbon([(s*4.952,3.2),(s*4.952,21.5)],.605,DRAIN,.037)
    surface=g.at(0,5.657,11.978,tilt=pitch(.043))
    surface.box(0,0,0,11.168,.147,23.202,TIN)
    for i in range(-5,6):
        surface.box(i,.065,0,.072,.126,23.209,ZINC,tier='join')
        surface.box(i,-.135,0,.071,.149,23.1,NICKEL,tier='furnish')
    g.box(0,4.727,23.554,11.182,.971,.29,MARINE)
    g.sign(0,4.71,23.753,7.86,.824,'03   /   КАРЬЕР   ↑',PALE,MARINE,False)
    g.box(0,4.165,23.57,11.03,.172,.34,AMBER,tier='join')
    g.lamp(0,4.46,8,2.25,9.)
    for j in range(5):g.paving(-2.367+1.184*j,22.189,1.07,.277,WHITE,.046)
    # A full-radius outside line was once marked here. Two tighter pairs of
    # black arcs cut the worn chevrons where drivers practice after the shift.
    for j in range(5):
        d=j*1.377
        g.ribbon([(2.83,-5.7+d),(3.55,-4.828+d)],.125,'95896611')
    for s in SIDES:
        g.track([[s*22.2,-16.3],[s*15.1,-15.58],[s*10.4,-14.49],[s*6.9,-12.39],
                 [s*4.384,-9.443],[s*2.813,-6.12],[s*1.439,-1.69],[s*.531,4.55],
                 [s*.675,15.46],[s*1.577,22.6],[s*1.469,27.7],[s*1.656,32.2],
                 [s*2.23+1.24,36.16],[s*3.01+2.01,40.24],[s*6.85+1.73,44.76],[s*16.23,48.36]])
    # Feed the coal yard apron out through the three retired palings.
    p=g.at(2.62,-.3,34.81,-.094)
    p.pad(0,.889,10.814,23.883,2)
    p.paving(0,.889,10.808,23.81,PAVING,.022,.87)
    for s in SIDES:
        p.ribbon([(s*4.061,-6.89),(s*4.066,5.19),(s*6.42,9.226)],.128,WHITE,.042)
    p.ribbon([(-3.86,5.398),(-.39,5.398)],.327,WHITE)
    p.arrow(-1.899,1.651,0,.85)
    p.arrow(1.88,-1.698,PI,.81)
    flank=g.at(0,0,23.54,PI)
    flank.sign(0,4.726,.224,8.243,.814,'←   АНГАР   03   /   ВЕСЫ',PALE,MARINE,False)
    gate=f.at(a=-f.angle()).at(-3.83,0,49.681,-.022)
    for s in SIDES:
        jamb=gate.at(s*6.046,0,0)
        jamb.box(0,.856,0,.48,2.965,.485,MARINE,True,bev=.039)
        jamb.box(0,2.369,0,.532,.114,.522,ZINC,tier='join')
        jamb.box(0,2.511,0,.424,.19,.414,HOT,tier='join')
        jamb.box(0,.536,s*.0,.536,1.842,.509,STRIPE,tier='join')
        for t in SIDES:
            if t<0 and s>0:
                arm=jamb.at(a=PI)
                arm.box(-1.296,1.856,.244,3.124,.137,.116,ZINC,tier='join')
                arm.span((0,1.191,.255),(-1.263,1.854,.255),.063,.079,MARINE,'join')
                arm.sign(-1.229,1.856,.375,3.184,.71,'←   АНГАР',INK,GOLD)
            else:
                jamb.at(a=0 if t>0 else PI).sign(0,1.835,.298,.912,.584,'03',PALE,OXIDE)
    # Low compressor room on the former loading slab to the east. Pipes
    # serve the roof extractor on the east jamb. Leave the old trailer clear.
    q=gate.at(16.889,-.401,-15.29,.022)
    q.live("motor",-.16,4.932,.76)
    q.pad(0,0,15.3,12.81,2,-.14,3.95)
    q.box(0,1.892,0,13.416,4.851,9.36,SHEET,True)
    q.box(0,-.116,0,13.761,1.26,9.754,CEMENT)
    q.box(0,4.416,0,14.438,.403,10.42,TIN)
    for st in SIDES:
        face=q.at(0,0,4.718*st,0 if st==1 else PI)
        face.box(0,3.797,.067,13.599,.312,.163,CREAM,tier='join')
        for j in [-6.66,-1.641,2.56,6.66]:face.box(j,2.118,.13,.19,4.231,.332,MARINE,tier='join')
        if st>0:
            door(face,-4.146,-.23,.186,3.612,3.376,OXIDE)
            door(face,.545,-.23,.186,3.309,3.376,MARINE)
            personnel(face,4.32,-.226,.19)
            flood(face,3.73,2.894,.08)
            face.sign(-.133,3.871,.265,3.394,.521,'ВОЗДУХ   /   03',INK,PALE)
        else:
            duct(face,-3.817,2.179,.166,3.91,2.146)
            ladder(face,4.39,-.138,.19,5.13)
        drain(face,5.95,.104,-.185,4.48)
        side=q.at(6.758*st,0,0,-st*PI/2)
        for t in SIDES:
            duct(side,t*2.184,2.126,0,2.954,1.727,IRON)
            radiator(side,t*1.975,4.94,-1.53,2.194,.786)
        side.box(0,4.679,-1.306,7.916,.194,1.806,IRON,tier='join')
    for j in [0,.38]:
        q.band([(-6.69,2.264+j,0),(-7.811,2.264+j,0),(-8.34,2.732+j,0),(-8.34,4.865+j,0),(-8.739,5.25+j,0),(-8.739,5.25+j,-15.156),(-8.739,4.333+j,-15.936),(-8.739,4.333+j,-18.635)],.137,NICKEL if j else OXIDE,10,'join')
    for z in [0,-7.12,-14.45]:
        girder(q,-8.591,z,-.473,5.159,.246)
        q.box(-8.59,5.087,z,.889,.163,.281,IRON,tier='join')
    for x in [-4.25,.214]:
        q.paving(x,6.64,4.11,4.726,PATCH,.023)
        q.track([[x,4.83],[x,6.43],[x-.299,8.21]])

def build(yard):
    f=yard.reuse('erecting','BlueHall',0)
    yard.cut('wall',-1213.224,349.498,.18,.18)
    yard.cut('fence',-1215.92,384.11,11.1,1.37)
    for a,b in [(-27.12,1.2),(10.8,27.12)]:
        f.collision(15.10,5.35,(a+b)*.5,1.18,12.2,b-a)
    f.pad(0,0,30.315,54.17,2)
    f.paving(0,0,30.31,54.24,PAVING,.026,1.15)
    f.roof(0,0,30.28,54.24,10.83)
    for s in SIDES:
        end(f.at(0,0,s*26.924,0 if s==1 else PI),s==1)
    modules=[f.at(s*15.10,0,z,-s*PI/2) for s in SIDES for z in range(-24,25,6) if s<0 or z not in (0,6,12)]
    arch(f.repeat('sash',modules))
    for s in SIDES:
        q=f.at(15.10*s,0,0,-s*PI/2)
        for z in range(-27,28,6):
            if s>0 and z in (3,9):continue
            u=-s*z
            q.box(u,4.476,.352,.695,10.106,.371,BRICK)
            q.box(u,.599,.391,.847,1.628,.52,CLINKER,tier='join',bev=.036)
            q.box(u,8.631,.435,.813,.236,.53,SILL,tier='join')
            q.box(u,4.117,-.398,.593,9.914,.466,CLINKER,tier='join')
            q.box(u,6.217,-.91,.49,.468,.878,IRON,tier='join')
            q.span((u,5.231,-.504),(u,6.19,-1.148),.175,.236,MARINE,'join')
            if z in (-21,21):drain(q,u+.6,.364,-.17,9.563,.588)
        f.box(s*13.984,6.467,0,.381,.46,53.79,IRON)
        f.box(s*13.984,6.751,0,.205,.152,53.79,NICKEL,tier='join')
        for x in (4.756,10.583):
            f.ribbon([(x*s,-26.48),(x*s,26.67)],.127,'b5a16f11' if x<5 else WHITE)
        for j in range(-24,25,6):
            f.paving(8.15*s,j,5.423,5.831,dark(PAVING,1.-.033*(j%4)),.029)
    ridge(f,0,0,31.0,54.2,9.61,2.65,TIN,.556,1.11,True)
    b=f.repeat('ties',[f.at(0,0,z) for z in range(-21,22,6)])
    truss(b,0,-14.97,14.97,8.452,2.576,IRON,14,1.032)
    for s in SIDES:strip_light(b,s*5.711,8.027,0,3.45,HOT,.45)
    gantry(f,3,-11.33,13.941,7.243,OXIDE,2.864)
    for z in [-18,-11,-4,4,12,19]:
        q=f.at(-12.369,f.bed(-12.369,z),z,-PI/2)
        if z in [-11,4,12]:
            lathe(q,5.74,dark(PLATE,1.-z*.01))
        else:
            q.box(0,.311,0,4.884,.824,2.47,CEMENT,True,tier='join',bev=.069)
            for x in [-1.52,0,1.52]:
                q.tube((x,.714,0),(x,1.83,0),.738,IRON,14,'join',True,.64)
                q.tube((x,1.82,0),(x,1.957,0),.68,ZINC,14,'furnish')
                q.tube((x,1.942,0),(x,1.96,0),.495,WIRE,14,'furnish')
    for z in (-15,20):
        q=f.at(12.15,f.bed(12.15,z),z,PI/2)
        q.box(0,1.422,0,6.33,3.073,1.973,MARINE,True,tier='join',bev=.11)
        for i in range(-2,3):
            u=q.at(i*1.239,0,1.017)
            u.box(0,1.392,0,1.177,2.646,.09,dark(PLATE,1.+.04*i),tier='join')
            u.box(.413,1.284,.097,.092,.35,.129,ZINC,tier='furnish')
            duct(u,0,2.25,.042,.818,.546,IRON,6)
            u.box(0,1.776,.068,.37,.144,.048,AMBER,tier='furnish')
    for s in SIDES:
        breaks=[(-26.61,26.61)] if s<0 else [(-26.61,.91),(11.09,26.61)]
        for a,b in breaks:
            f.band([(s*14.385,3.764,a),(s*14.385,5.322,a+.81),(s*14.385,5.322,b-1.11),(s*14.385,4.333,b-.435),(s*15.22,4.333,b)],.104,OXIDE,8,'join')
        f.lamp(s*5.7,7.855,8.996*s,3.8,14.9)
        f.lamp(s*5.7,7.855,20.996*s,3.2,12.4)
        f.tube((0,11.464,13*s),(0,14.363,13*s),1.102,NICKEL,12,'join')
        f.tube((0,13.22,13*s),(0,14.18,13*s),1.115,IRON,12)
        f.tube((0,14.16,13*s),(0,14.709,13*s),1.384,TIN,12,r2=.46)
        for j in range(4):f.tube((0,13.38+j*.198,13*s),(0,13.449+j*.198,13*s),1.218,ZINC,12,'furnish',False)
    side_door(f)
    yard.path('Foundry',[( -1257.7,341.1),(-1248.69,336.7),(-1239.2,333.46),
               (-1230.1,331.66),(-1225.02,332.37),(-1221.7,334.38),(-1219.56,337.44),
               (-1218.7,341.1),f.plan(15.1,6),f.plan(24.23,6),f.plan(34.84,6),
               (-1218.68,375.61),(-1216.55,384.15),(-1215.174,391.46),(-1210.55,396.8),
               (-1203.22,399.83),(-1191.56,400.03)],7.4)
    yard.path("FoundryStreet",list(ROADS["through"][16:2:-1])+[(-1142.46,378.),(-1140.59,385.),
              (-1140.62,391.17),(-1142.41,395.238),(-1146.23,398.84),(-1150.89,400.49),
              (-1160.55,400.28),(-1170.55,400.02),(-1180.55,399.87),(-1191.56,400.03)],11.)
