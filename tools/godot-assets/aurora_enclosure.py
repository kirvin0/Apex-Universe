"""Continuous inward cabin lining, sharing the body and swept rear tyre envelope."""
from math import sqrt

def ceiling_point(geometry,u,t):
    x,y,z=geometry.roof_point(u,t)
    shoulder=max(0,min(1,(abs(u)-.94)/.06))
    return (x-(1 if u>0 else -1)*.011*shoulder,y-.026+.022*shoulder,z)

def closed_strip(builder,name,sections,material='soft'):
    n=len(sections[0]);vertices=[p for row in sections for p in row]
    faces=[tuple(reversed(range(n))),tuple((len(sections)-1)*n+i for i in range(n))]
    faces +=[(j*n+i,(j+1)*n+i,(j+1)*n+(i+1)%n,j*n+(i+1)%n)for j in range(len(sections)-1)for i in range(n)]
    return builder.mesh(name,vertices,faces,material,smooth=True)

def liner_sections(geometry):
    g=geometry;d=g.dimensions
    floor=.274+d.wheel_radius-.33
    radius=d.wheel_radius+d.suspension_jounce+.035
    axle=-d.wheelbase/2
    inner=d.track/2-d.wheel_width/2-.040
    rear=g.cabin_rear_z+.002*g.sz;front=g.cowl_z-.03
    span=radius
    knots=[rear,front]+[z for z in [axle-span,axle+span]if rear<z<front]
    # Keep uniform strip lengths and snap to the actual arch ends. Near-duplicate
    # stations make offset sidewalls fold; the roof must meet the floor continuously.
    zs=set(knots)
    zs.update(z for z in [rear+(front-rear)*i/192 for i in range(193)]if min(abs(z-k)for k in knots)>.004)
    door=g.window_quad('door',1);quarter=g.window_quad('quarter',1)
    belt=sorted([(p[2],p[1])for p in [quarter[3],quarter[0],door[3],door[0]]])
    def height(z):
        for a,b in zip(belt,belt[1:]):
            if a[0]<=z<=b[0]:return a[1]+(b[1]-a[1])*(z-a[0])/(b[0]-a[0])+.008
        return (belt[0][1]if z<belt[0][0]else belt[-1][1])+.008
    sections=[]
    for z in sorted(zs):
        dz=z-axle
        h=floor+(d.wheel_radius-floor+radius)*sqrt(max(0,1-(dz/span)**2))if abs(dz)<span else floor
        top=height(z);lower=g.side_x(z,h)-.030;upper=g.side_x(z,top)-.030
        sections.append([(-upper,top,z),(-lower,h,z),(-inner,h,z),(-inner,floor,z),(inner,floor,z),(inner,h,z),(lower,h,z),(upper,top,z)])
    return sections

def build_enclosure(builder):
    b=builder;g=b.geometry;sections=liner_sections(g)
    vertices=[];lookup={}
    def index(point):
        key=tuple(round(value,9)for value in point)
        if key not in lookup:lookup[key]=len(vertices);vertices.append(point)
        return lookup[key]
    rows=[[index(point)for point in section]for section in sections]
    faces=[]
    for a,c in zip(rows,rows[1:]):
        for k in range(7):
            # Flat stations have coincident wheelhouse/floor vertices. Merge
            # them topologically rather than emitting collapsed quads.
            face=list(dict.fromkeys([a[k],c[k],c[k+1],a[k+1]]))
            if len(face)>=3:faces.append(tuple(face))
    faces.extend([tuple(dict.fromkeys(rows[0])),tuple(reversed(list(dict.fromkeys(rows[-1]))))])
    obj=b.mesh('Continuous cabin floor sills wheelhouses and bulkheads',vertices,faces,'cloth',role='interior_sheet')
    obj['qa_open_surface']=True;obj['cabin_enclosure']=True
    solid=obj.modifiers.new('Formed interior liner gauge','SOLIDIFY');solid.thickness=.008;solid.offset=-1;solid.use_even_offset=False
    nu=40;nt=36
    roof=[ceiling_point(g,-1+2*i/nu,j/nt)for j in range(nt+1)for i in range(nu+1)]
    faces=[(j*(nu+1)+i,j*(nu+1)+i+1,(j+1)*(nu+1)+i+1,(j+1)*(nu+1)+i)for j in range(nt)for i in range(nu)]
    lining=b.mesh('Inward formed complete headlining',roof,faces,'soft',smooth=True,role='interior_sheet');lining['qa_open_surface']=True
    solid=lining.modifiers.new('Headlining moulded backing','SOLIDIFY');solid.thickness=.003;solid.offset=-1;solid.use_even_offset=False
    for front in [True,False]:
        sections=[];t=1 if front else 0;z=g.roof_front_z+.005 if front else g.roof_rear_z-.01
        width=(.633 if front else .627)*g.sx;edge_y=g.roof_point(1,t)[1]-.008
        for i in range(41):
            u=-1+2*i/40
            glass=(width*u,edge_y+.009*(1-u*u),z)
            inside_glass=(glass[0],glass[1]-.002,glass[2]+(-.003 if front else .003))
            sections.append([ceiling_point(g,u,t),inside_glass,glass,g.roof_point(u,t)])
        closed_strip(b,'Formed front windshield header'if front else'Formed rear glazing header',sections)
    lamp=b.layout.anchors['lamp'];t=(lamp[2]-g.roof_rear_z)/(g.roof_front_z-g.roof_rear_z)
    ceiling_y=ceiling_point(g,0,t)[1];lower=lamp[1]+.008
    b.box('Roof lamp fitted mounting pad',(0,(ceiling_y+lower)/2,lamp[2]),(.178,ceiling_y-lower+.002,.073),'black',bevel=.002)
    # The original body pillars are outward-facing sheets. Their actual inner
    # trims follow the same apertures; opaque metal is retained behind them.
    for side in [-1,1]:
        dq=g.window_quad('door',side);qq=g.window_quad('quarter',side)
        rf=g.roof_point(side,1);rr=g.roof_point(side,0)
        def roof_at(z):return g.roof_point(side,max(0,min(1,(z-g.roof_rear_z)/(g.roof_front_z-g.roof_rear_z))))
        patches=[('A pillar',[(side*.80*g.sx,.949*g.sy,g.cowl_z),rf,dq[1],dq[0]]),
                 ('B pillar',[dq[3],dq[2],qq[1],qq[0]]),
                 ('C pillar',[qq[3],qq[2],rr,(side*.81*g.sx,.967*g.sy,g.cabin_rear_z)])]
        for name,points in patches:
            inner=[(x-side*.011,y-.004,z)for x,y,z in points]
            # These aperture corners are not coplanar. Keep the same explicit
            # diagonal on both faces: independently triangulating opposite
            # quads can choose crossing diagonals across this narrow return.
            faces=[(2,1,0),(3,2,0),(4,5,6),(4,6,7)]+[(i,(i+1)%4,(i+1)%4+4,i+4)for i in range(4)]
            b.mesh('Inner '+name+' return trim '+str(side),inner+points,faces,'soft',smooth=True)
        for label,quad in [('front',dq),('rear',qq)]:
            sections=[]
            for i in range(33):
                q=i/32;p=tuple(quad[1][axis]*(1-q)+quad[2][axis]*q for axis in range(3));roof=roof_at(p[2])
                sections.append([(roof[0]-side*.011,roof[1]-.004,roof[2]),(p[0]-side*.011,p[1]-.004,p[2]),p,roof])
            closed_strip(b,'Sampled inner '+label+' roof rail '+str(side),sections)
