"""Shared castings, portal frames and workshop furniture."""
from forge import *

def bolt(f,x,y,z,r=.044):
    f.tube((x,y,z),(x,y,z+.031),r*1.35,IRON,8,'bolt',False)
    f.tube((x,y,z+.008),(x,y,z+.06),r,ZINC,6,'bolt')

def baseplate(f,x,y,z,w=.44,paint=MARINE):
    f.box(x,y+.135,z,w+.36,.34,w+.36,CEMENT,tier='join',bev=.066)
    f.box(x,y+.35,z,w+.23,.086,w+.23,paint,tier='join')
    for s in SIDES:
        f.box(x,y+.49,z+s*w*.463,w+.095,.206,.051,paint,tier='join')
        for k in SIDES:
            xx,zz=x+s*(w*.5+.059),z+k*(w*.5+.059)
            f.tube((xx,y+.39,zz),(xx,y+.472,zz),.037,ZINC,6,'bolt')

def girder(f,x,z,low,top,w=.42,c=MARINE,hard=True,shoe=True):
    # Rolled H section with a heavy plinth and bolted shoe.
    h=top-low
    y=low+h*.5
    for s in SIDES:f.box(x,y,z+s*w*.446,w,h,w*.107,c,skip='UD')
    f.box(x,y,z,w*.14,h,w*.82,dark(c,.81),skip='FB')
    if hard:f.collision(x,y,z,w+.055,h,w+.05)
    if shoe:baseplate(f,x,low,z,w,c)

def rail(f,a,b,c=AMBER,diam=.055,step=1.84,tier='join'):
    p,q=np.asarray(a),np.asarray(b)
    length=np.linalg.norm(q-p)
    for h in (.56,1.08):f.span(p+h*Y,q+h*Y,diam,diam,c,tier,True)
    count=max(1,math.ceil(length/step))
    for k in range(count+1):
        r=p+(q-p)*(k/count)
        f.box(*r+[0,.54,0],diam,1.08,diam,c,tier=tier)
        f.box(*r+[0,.055,0],diam+.067,.096,diam+.067,IRON,tier='bolt')

def ladder(f,x,y,z,h,c=ZINC,hoop=False):
    for s in SIDES:
        f.box(x+s*.313,y+h*.5,z+.197,.072,h,.073,c,tier='join')
        for i in np.arange(.38,h,1.51):f.box(x+s*.313,y+i,z+.099,.068,.07,.217,c,tier='furnish')
    for k in np.arange(.19,h,.316):f.span((x-.3,y+k,z+.19),(x+.3,y+k,z+.19),.038,.052,c,'furnish')
    if hoop:
        for i in np.arange(2.07,h,.92):
            f.band([(x+.47*cos(t),y+i,z+.18+.74*sin(t)) for t in np.linspace(0,PI,9)],.033,AMBER,tier='join')
        for i in range(1,4):
            t=PI*i/4
            f.box(x+.47*cos(t),y+h*.5+1,z+.18+.74*sin(t),.039,h-2.,.039,NICKEL,tier='join')

def duct(f,x,y,z,w,h,coat=ZINC,slats=9):
    f.box(x,y,z+.057,w+.12,h+.12,.18,coat,tier='join',bev=.03)
    f.box(x,y,z+.158,w,h,.03,WIRE,tier='join')
    for s in SIDES:f.box(x+s*(w*.5+.024),y,z+.204,.045,h+.07,.105,coat,tier='furnish')
    for j in range(slats):
        f.at(x,y-h*.47+(j+.53)*h*.929/slats,z+.214,tilt=pitch(-.52)).box(0,0,0,w,.034,.13,coat,tier='furnish')

def radiator(f,x,y,z,w,h,pale=ZINC):
    f.box(x,y,z+.29,w,h,.61,pale,tier='join',bev=.074)
    duct(f,x-w*.07,y,z+.586,w*.68,h*.71,IRON,12)
    f.box(x+w*.39,y,z+.62,w*.116,h*.74,.051,NICKEL,tier='furnish')
    for s in SIDES:
        f.box(x+s*w*.35,y-h*.5-.041,z+.324,.09,.078,.658,IRON,tier='furnish')
        f.span((x+s*w*.35,y-h*.5-.36,z),(x+s*w*.35,y-h*.5,z+.53),.063,.059,IRON,'furnish')

def drain(f,x,z,y1,y2,out=.39):
    pts=[(x,y1,z+.176),(x,y1+.21,z+.176),(x,y1+.47,z+.088),
         (x,y2-.59,z+.088),(x,y2-.22,z+out),(x,y2,z+out)]
    f.band(pts,.096,NICKEL,8,'join')
    for b in np.arange(y1+.34,y2-.4,1.63):
        f.tube((x,b,z+.089),(x,b+.084,z+.089),.114,IRON,8,'bolt',False)
        f.box(x,b,z,.29,.068,.09,ZINC,tier='bolt')
    if not f.proto:
        f.ribbon([(x,z+.27),(x-.08,z+.87),(x-.19,z+1.67)],.82,DRAIN,.044)
        grate(f,x,z+.63,.67,.43)

def grate(f,x,z,w,d,base=None):
    if base is None:
        f.paving(x,z,w,d,'39393411',.051)
        for t in np.arange(-w/2+.088,w/2-.035,.13):f.paving(x+t,z,.061,d*.86,'71736a11',.057)
    else:
        f.box(x,base,z,w,.051,d,WIRE,tier='join')
        for t in np.arange(-w/2+.088,w/2-.035,.13):f.box(x+t,base+.028,z,.061,.027,d*.86,NICKEL,tier='furnish')

def strip_light(f,x,y,z,w=2.36,c=COOL,drop=.29):
    for s in SIDES:f.box(x+w*.33*s,y+drop*.5,z,.037,drop,.034,WIRE,tier='join')
    f.box(x,y,z,w,.112,.29,IRON,tier='join')
    f.box(x,y-.07,z,w-.122,.052,.25,c,tier='join',bev=.018)
    f.box(x,y-.081,z,w-.18,.037,.023,ZINC,tier='furnish')

def flood(f,x,y,z,w=1.33,c=HOT):
    for sign in SIDES:f.box(x+w*.37*sign,y+.15,z+.195,.076,.098,.41,IRON,tier='join')
    q=f.at(x,y,z+.42,tilt=pitch(.21))
    q.box(0,0,0,w,.22,.46,IRON,tier='join',bev=.04)
    q.box(0,-.116,0,w-.116,.045,.36,c,tier='join')

def bollard(f,x,y,z,h=1.18,solid=True,c=AMBER,w=.115):
    f.tube((x,y-.2,z),(x,y+h,z),w,c,10,'join')
    for t,col in [(.15,INK),(.61,INK),(.79,PALE),(.945,INK)]:
        f.tube((x,y+t*h-.054,z),(x,y+t*h+.037,z),w+.004,col,10,'furnish',False)
    f.box(x,y+.028,z,w*2.7,.067,w*2.7,IRON,tier='join')
    if solid:f.collision(x,y+h*.5,z,2*w,h,2*w)

def wheel(f,x,y,z,r=.39,breadth=.233):
    q=f.at(x,y,z)
    q.tube((0,0,-breadth*.5),(0,0,breadth*.5),r,RUBBER,16,'furnish')
    for s in SIDES:
        q.tube((0,0,breadth*.51*s),(0,0,breadth*.59*s),r*.63,NICKEL,16,'furnish')
        q.tube((0,0,breadth*.59*s),(0,0,breadth*.62*s),r*.52,INK,16,'furnish')
        q.tube((0,0,breadth*.62*s),(0,0,breadth*.68*s),r*.23,ZINC,8,'bolt')
    for i in [-1,0,1]:
        a=breadth*i*.25
        q.tube((0,0,a-.012),(0,0,a+.012),r+.004,GREASE,16,'bolt',False)

def truss(f,z,a,b,feet,rise,c=IRON,steps=12,depth=.82):
    # Pratt roof. Chord, tie, verticals, alternating diagonal ties and gussets.
    def top(t):return np.array([a+(b-a)*t,feet+depth+rise*(1.-abs(2*t-1.)),z])
    def bottom(t):return np.array([a+(b-a)*t,feet,z])
    f.span(bottom(0),bottom(1),.213,.196,c)
    for lo,hi in [(0,.5),(.5,1)]:f.span(top(lo),top(hi),.23,.192,c)
    for i in range(steps+1):
        t=i/steps;u=(i+1)/steps
        f.span(bottom(t),top(t),.116,.114,c,'join')
        if i<steps:f.span(bottom(t) if i<steps/2 else top(t),top(u) if i<steps/2 else bottom(u),.106,.108,c,'join')
        f.box(*bottom(t),.354,.293,.255,c,tier='furnish')
        for s in SIDES:f.box(*(bottom(t)+s*Z*.13),.128,.128,.018,NICKEL,tier='bolt')

def ridge(f,x,z,width,depth,eave,rise,material,lip=.49,span=1.,skylight=False,slot=0.):
    # Gable runs along Z. Give the open eave a continuous back and gutter.
    half=width*.5
    for s in SIDES:
        a=math.atan2(-rise*s,half)
        b=math.hypot(half,rise)
        surface=f.at(x+s*half*.5,eave+rise*.5,z,tilt=roll(a))
        opening=slot/cos(a)
        surface.box(s*(lip+opening)*.5,0,0,b+lip-opening,.175,depth+lip*2,material)
        for j in np.arange(-b*.5+opening+span*.5,b*.5+lip,span):
            surface.box(s*j,.111,0,.063,.078,depth+lip*2+.01,dark(material,.88),tier='join')
        for j in np.arange(-b*.5+opening+.32,b*.5,2.1):
            surface.box(s*j,-.146,0,.137,.156,depth,dark(IRON,1.3),tier='furnish')
        edge=x+s*(half+lip*cos(a))
        f.box(edge,eave-abs(lip*sin(a))-.083,z,.224,.266,depth+lip*2,IRON,tier='join')
        f.box(edge+s*.11,eave-abs(lip*sin(a))-.058,z,.09,.193,depth+lip*2,ZINC,tier='join')
        if skylight:
            for j in np.arange(-depth*.5+3,depth*.5-2.67,6):
                surface.box(-s*b*.055,.224,j,b*.46,.215,2.83,IRON,tier='join')
                surface.box(-s*b*.055,.335,j,b*.45,.055,2.72,'7a979f02',tier='join')
                for t in [-.94,0,.94]:surface.box(-s*b*.055,.37,j+t,b*.46,.057,.063,ZINC,tier='furnish')
    f.box(x,eave+rise+.12,z,.48,.136,depth+lip*2+.05,NICKEL,tier='join')

def door(f,x,y,z,w,h,c=MARINE,up=False,sill=True):
    if not up:f.box(x,y+h*.5,z,w,h,.173,mat(c,9))
    for s in SIDES:
        f.box(x+s*(w*.5+.07),y+h*.5,z+.089,.22,h+.11,.335,IRON,tier='join')
        f.box(x+s*(w*.5+.061),y+h*.5,z+.258,.123,h+.075,.065,ZINC,tier='furnish')
        f.box(x+s*(w*.5-.028),y+h*.5,z+.106,.068,h,.104,RUBBER,tier='join')
        f.box(x+s*(w*.5+.18),y+.994,z+.31,.39,2.18,.266,STRIPE,tier='join',bev=.038)
        for t in np.arange(.4,h,.91):
            bolt(f,x+s*(w*.5+.061),y+t,z+.283)
    f.box(x,y+h+.23,z+.18,w+.72,.53,.74,c,tier='join',bev=.07)
    f.box(x,y+h-.035,z+.1,w,.14,.164,RUBBER,tier='join')
    if not up:
        f.box(x,y+.063,z+.117,w-.06,.154,.124,RUBBER,tier='join')
        for i in range(max(1,int(w/1.26))):
            a=x-w*.5+.57+i*1.26
            f.box(a,y+h*.618,z+.098,.934,.324,.09,RUBBER,tier='join')
            f.box(a,y+h*.618,z+.146,.819,.251,.025,'738b9202',tier='furnish')
        f.box(x,y+.96,z+.135,.43,.075,.088,ZINC,tier='bolt')
    else:
        # Raised leaves lie in the ceiling rails, well above the clear lane.
        for s in SIDES:
            f.box(x+s*w*.5,y+h+.11,z-h*.485,.107,.166,h+.36,NICKEL,tier='join')
            for j in (1.,h-.37):f.box(x+s*w*.5,y+h+.436,z-j,.084,.65,.083,IRON,tier='furnish')
        for j in range(7):
            f.box(x,y+h+.104,z-h*(.5+j)/7,w-.105,.126,h/7-.014,mat(c,7),tier='join')
    if sill:f.box(x,y-.04,z,w+.05,.088,.36,NICKEL,tier='join')

def personnel(f,x,y,z,c=MARINE):
    f.box(x,y+1.154,z+.035,1.34,2.38,.164,IRON,tier='join')
    f.box(x,y+1.114,z+.125,1.166,2.237,.075,c,tier='join')
    f.box(x,y+1.72,z+.174,.716,.499,.055,RUBBER,tier='furnish')
    f.box(x,y+1.72,z+.213,.653,.421,.043,'708d9102',tier='furnish')
    f.box(x+.41,y+1.036,z+.224,.187,.055,.16,NICKEL,tier='bolt')
    for a in range(5):f.box(x,y+.212+.064*a,z+.18,.691,.027,.077,IRON,tier='furnish')
    f.box(x,y+.038,z+.326,1.515,.16,.694,CEMENT,tier='join',bev=.051)

def shopfront(f,x,z,y,w,h,panes,c=IRON,sash=.078):
    # The opening is real. Glazing sits behind a standing seam and drip.
    f.box(x,y-.04,z,w+.126,.12,.258,c,tier='join')
    f.box(x,y+h+.053,z,w+.126,.139,.211,c,tier='join')
    for i in range(panes+1):
        a=x+w*(i/panes-.5)
        f.box(a,y+h*.5,z,sash,h,.142,c,tier='join')
        if i<panes:
            b=a+w/panes
            f.face([(a,y,z-.015),(b,y,z-.015),(b,y+h,z-.015),(a,y+h,z-.015)],GLASS)
    f.box(x,y-.049,z+.098,w+.27,.075,.298,ZINC,tier='join')
    f.box(x,y+h*.746,z+.025,w,.059,.095,c,tier='furnish')

def desk(f,x,y,z,w=2.789):
    # Control station viewed through the corner glazing.
    f.box(x,y+.824,z,w,.085,.833,SAWN,tier='furnish',bev=.044)
    for s in SIDES:
        f.box(x+w*s*.416,y+.405,z,.103,.828,.759,IRON,tier='furnish')
        f.box(x+s*.413,y+1.009,z+.034,.073,.416,.095,IRON,tier='furnish')
        p=f.at(x+s*.414,y+1.279,z+.138,.17*s)
        p.box(0,0,0,.776,.469,.074,INK,tier='furnish',bev=.033)
        p.box(0,0,-.041,.708,.412,.018,dark(GLOW,.55),tier='furnish')
        p.box(0,0,.032,.388,.292,.064,RUBBER,tier='furnish')
        p.box(.293,-.138,.054,.084,.02,.031,HOT,tier='bolt')
    f.box(x,y+.544,z-.913,.628,.146,.539,MARINE,tier='furnish',bev=.06)
    f.box(x,y+.879,z-1.177,.638,.681,.149,MARINE,tier='furnish',bev=.056)
    f.tube((x,y+.056,z-.913),(x,y+.512,z-.913),.074,NICKEL,8,'furnish')
    f.tube((x,y+.028,z-.913),(x,y+.075,z-.913),.353,IRON,10,'furnish')

def watch(f,w=7.8,d=4.4,h=3.63,coat=MARINE,sill=1.317,solid=True,side=True):
    # Small occupied control rooms. Closed utility wall, corner glass return,
    # weather canopy, switch cabinet, floor, heater and three field of view axes.
    top=h-.49
    if solid:f.collision(0,h*.5-.14,0,w,h+.311,d)
    f.box(0,.01,0,w+.247,.629,d+.27,CEMENT)
    f.box(0,(sill+.21)/2,0,w,sill-.21,d,coat)
    f.box(0,h-.245,0,w+.075,.527,d+.071,coat)
    f.box(0,h+.025,0,w+.768,.163,d+.748,TIN)
    f.box(0,h+.134,0,w+.88,.107,d+.86,ZINC,tier='join')
    f.box(0,h-.168,d*.5+.369,w+.52,.124,1.08,coat,tier='join')
    f.box(0,(top+sill)*.5,-d*.5+.091,w,top-sill,.207,mat(dark(coat,1.12),5))
    r=w*.5-.137
    for s in SIDES:
        f.box(s*r,(top+sill)*.5,d*.5-.096,.277,top-sill,.266,coat)
        f.box(s*r,(top+sill)*.5,-d*.5+.096,.277,top-sill,.266,coat)
        f.box(s*r,.214,d*.5,.34,.442,.11,STRIPE,tier='join')
        q=f.at(w*.5*s,0,0,-s*PI/2)
        if side:
            shopfront(q,-.71*s,.0,sill,d-1.78,top-sill,max(1,int(d*.39)),NICKEL)
            q.box(s*(d*.5-.886),h*.5,0,1.401,h,.117,mat(coat,5))
        else:
            q.box(0,h*.5,0,d,h,.127,mat(coat,5))
        f.box(s*(r-.491),1.676,-d*.5+.505,.591,2.781,.705,PLATE,tier='furnish')
        f.box(s*(r-.494),1.677,-d*.5+.867,.506,2.593,.089,NICKEL,tier='furnish')
        f.box(s*(r-.488),1.789,-d*.5+.913,.229,.077,.068,INK,tier='bolt')
        f.box(s*w*.235,h-.506,.0,w*.295,.112,.419,COOL,tier='join')
    shopfront(f,0,d*.5-.076,sill,w-.476,top-sill,max(2,int(w/1.53)),NICKEL)
    back=f.at(0,0,-d*.5,PI)
    personnel(back,-.186*w,.067,.05,IRON)
    radiator(back,w*.288,1.974,.086,min(w*.32,1.72),.812)
    drain(back,-w*.5+.232,.086,-.14,h+.188)
    desk(f,0,.298,d*.5-.797,min(2.897,w*.634))
    f.box(.501,.988,-d*.5+.198,1.781,.773,.21,SILL,tier='furnish')
    f.box(0,2.12,-d*.5+.226,1.44,.953,.069,CREAM,tier='furnish')
    for i in range(5):f.box(-.126,2.367-i*.144,-d*.5+.269,1.056,.059,.035,MARINE,tier='bolt')

def curb(f,x,z,w,d,y=0.,coat=CEMENT,solid=False):
    f.box(x,y+.026,z,w,.356,d,coat,solid,tier='join',bev=.081)
    for j in np.arange(-d*.5+.36,d*.5,.816):
        f.box(x,y+.205,z+j,w,.013,.043,IRON,tier='furnish')

def clippings(f,x,z,w,d,n=4,c=LINE):
    for j in range(n):
        k=z+(j-(n-1)*.5)*d/n
        f.ribbon([(x-w*.5,k-.57),(x+w*.5,k+.57)],.181,c,.048)
    for s in SIDES:f.paving(x+w*s*.5,z,.106,d,c,.049)

def parking(f,x,z,n,span=3.42,length=6.4,angle=0.,c=WHITE):
    q=f.at(x,0,z,angle)
    for j in range(n+1):
        u=(j-n*.5)*span
        q.paving(u,0,.124,length,c,.047)
        if j<n:
            q.paving(u+.5*span,-.5*length,span,.132,c,.051)
            q.paving(u+.5*span,-.5*length+1.,1.657,.243,LINE,.049)
    return q

def pipe(f,line,r=.143,c=OXIDE,n=10):
    for a,b in zip(line,line[1:]):
        p,q=np.asarray(a),np.asarray(b)
        v=q-p
        length=np.linalg.norm(v)
        normal=v/length
        f.tube(p-normal*.051,q+normal*.051,r,c,n,'join')
        if length>.6:
            for d in np.arange(.24,length-.24,4.35):
                centre=p+normal*d
                f.tube(centre-.067*normal,centre+.061*normal,r+.032,NICKEL,n,'furnish')
                f.tube(centre-.016*normal,centre+.011*normal,r+.036,IRON,n,'bolt',False)

def rack(f,w=3.42,b=.776,h=2.25,n=4,c=PLATE):
    # Parts shelves with drawers and fixed inventory. Narrow perimeter solid.
    f.collision(0,h*.5,0,w,h,b)
    for s in SIDES:
        for t in SIDES:
            f.box(s*(w*.5-.068),h*.5,t*(b*.5-.068),.109,h,.099,c,tier='join')
        f.span((-s*w*.49,.14,-b*.39),(s*w*.49,h-.09,-b*.39),.063,.052,IRON,'furnish')
    for j in range(n+1):
        y=.095+(h-.137)/n*j
        f.box(0,y,0,w,.093,b,AMBER if j==n else NICKEL,tier='join')
        if j!=n:
            for k in range(3):
                x=w*(k-1)/3.
                m=h/n*(.582+.12*sin(2*j+k))
                f.box(x,y+.042+m*.5,0,w*.278,m,b*.824,[BOARD,MARINE,IRON,FIR][(k+j*2)%4],tier='furnish',bev=.026)
                f.box(x,y+.042+.555*m,b*.412,.241,.097,.022,CREAM,tier='furnish')
                f.box(x,y+.083+.691*m,b*.414,.176,.027,.035,RUBBER,tier='bolt')

def chute(f,x,z,base,height,w,d,throat,colour=OXIDE,lip=.14,bottom=IRON):
    # Four-fold welded hopper taper with a continuous return at the rim.
    h=base+height
    a,b=w/2,d/2
    for s in SIDES:
        f.face([(-throat,base,s*throat),(throat,base,s*throat),(a,h,b*s),(-a,h,b*s)][::s],colour)
        f.face([(s*throat,base,throat),(s*throat,base,-throat),(a*s,h,-b),(a*s,h,b)][::s],dark(colour,.92))
        f.box(0,h,b*s,w+.09,lip,lip,bottom,tier='join')
        f.box(a*s,h,0,lip,lip,d+.13,bottom,tier='join')
        for t in SIDES:
            f.span((s*throat,base,t*throat),(a*s,h,t*b),lip,lip,bottom,'join')
            f.span((s*throat*.53,base,t*throat),(s*a*.53,h,t*b),lip*.64,lip*.96,dark(colour,1.22),'join')
    f.box(x,base-.203,z,throat*2+.081,.448,throat*2+.08,bottom)
    for s in SIDES:f.box(0,base-.134,throat*s,throat*2+.334,.085,.136,ZINC,tier='join')

def ballast(w,d,f,rise=.695,seed=423,n=53):
    # Same beige fractured limestone at the pit and in the receiving skip.
    rng=np.random.default_rng(seed)
    nx,nz=7,5
    def roof(x,z):return rise*(.21+(.965-abs(x/w)*1.872)*(.98-abs(z/d)*1.969))
    mesh=[]
    for j in range(nz+1):
        for i in range(nx+1):
            x=w*(i/nx-.5)
            z=d*(j/nz-.5)
            mesh.append([x,roof(x,z)*(.68+rng.random()*.54)-.132,z])
    for j in range(nz):
        for i in range(nx):
            k=j*(nx+1)+i
            f.face([mesh[u] for u in [k+nx+1,k+nx+2,k+1,k]],dark('ad895f01',.86+rng.random()*.32))
    f.box(0,-.059,0,w,.126,d,'ad895f01',tier='join')
    for j in range(n):
        x,z=rng.uniform(-.476,.476,2)*[w,d]
        r=rng.uniform(.042,.18)
        g=f.at(x,roof(x,z)-.128,z,rng.uniform(0.,3.1),roll(rng.uniform(-.57,.57)))
        g.tube((0,-.196,0),(0,r*.41,0),r,dark('c1a47d01',.65+rng.random()*.51),6,'furnish',True,r*.676)

def conveyor(f,p,q,w=2.7,c=AMBER,cover=True,drive=False):
    a,b=np.array(p),np.array(q)
    diff=b-a
    run=float(np.linalg.norm(diff))
    up=math.atan2(-diff[1],math.hypot(diff[0],diff[2]))
    deck=f.at(*a,math.atan2(-diff[0],diff[2]),pitch(up))
    deck.box(0,-.313,run*.5,w,.226,run,IRON)
    deck.box(0,-.068,run*.5,w-.32,.097,run,RUBBER)
    for s in SIDES:
        fab=deck.at(s*(w-.168)*.5,0,0)
        for y in [-.408,.862]:
            fab.box(.0,y,run*.5,.204,.187,run,c)
        count=round(run/2.146)
        for i in range(count):
            u,v=run*i/count,run*(i+1)/count
            fab.span((0,-.357 if i%2 else .867,u),(0,.867 if i%2 else -.357,v),.135,.119,c,'join')
            fab.box(0,.222,v,.106,1.334,.11,NICKEL,tier='join')
            fab.box(.012,.795,v,.213,.318,.266,c,tier='furnish')
        if cover:fab.box(0,1.219,run*.5,.136,.645,run,SHEET,tier='join')
        else:
            fab.box(s*.114,.145,.5*run,.22,.346,run,IRON,tier='join')
            deck.box(s*w*.34,.098,run*.5,w*.187,.243,run,'9b805701',tier='join')
    if cover:
        deck.box(0,1.598,run*.5,w+.44,.171,run,SHEET)
        for i in range(count+1):deck.box(0,1.714,i*run/count,w+.472,.063,.078,NICKEL,tier='furnish')
    for end in [0,run]:
        deck.tube((-w*.58,-.16,end),(w*.58,-.16,end),.275,IRON,10,'join')
        deck.box(w*.59,-.116,end,.72,.751,1.151,OXIDE,tier='join',bev=.113)
    if drive:
        import forge
        forge.assets.data['works'].append(["belt",*roundv(f.pt(*a)),*roundv(f.pt(*b)),w])


def haul(f,line,w=9.,bed=3,lip=4.2,paint='94785515',crown=.052,wet_ramp=False):
    """Build a cambered link. Control points are local (east, height, south).
    Clear only the drivable width, grade the feathered edges into the bank.
    No extra road object, racing line or checkpoints are created by this."""
    import forge
    p=np.asarray(line,dtype=float)
    points=p[:,[0,2]]
    survey=[roundv(f.pt(*k)) for k in p]
    grade=[w,lip,bed,crown,survey]
    if wet_ramp:
        assert bed==2
        grade.append('slipway')
    forge.assets.data['change'].append(grade)
    for a,b in zip(points[:-1],points[1:]):
        x,z=(a+b)*.5
        v=b-a
        q=f.at(x,0,z,math.atan2(-v[0],v[1]))
        q.clear(.0,.0,w+.57,float(np.linalg.norm(v))+1.142)
    direction=np.gradient(points,axis=0)
    right=direction[:,[1,0]]*[1,-1]/np.linalg.norm(direction,axis=1)[:,None]
    # The unsealed verge is actual local soil. Only the running band is
    # compacted and resurfaced. Feather two irregular edges into road dust.
    for sign in SIDES:
        if bed!=2:
            f.ribbon(points+right*w*.438*sign,.61,SCUFF,.043)
    if paint:
        # Keep the samples close enough over a crown and along the ramp.
        # This geometry samples the same graded field as the wheels.
        for j in range(7):
            f.ribbon(points+right*(j-3)*w*.121,w*.1211,paint,.028,1.31)
    f.track(points,w*.247)
    return points
