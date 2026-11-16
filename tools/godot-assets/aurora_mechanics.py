"""Deterministic surface meshes for Aurora's manufactured mechanical parts."""
from collections import Counter
from math import sin, cos, pi, atan2, acos, tan, radians
from fractions import Fraction
from math import ceil


def perforated_rotor(inner=.102,outer=.183,thickness=.018,sectors=32,hole_radius=.0036):
    """Closed annular disc with two rows of actual through-holes, axis +X.

    Shared polar cells tile the plate; a drilling replaces each cell's centre.
    Internal cell edges are welded during construction, not left as overlay discs.
    """
    vertices=[];lookup={};top=[]
    def vertex(y,z):
        key=(round(y,10),round(z,10))
        if key not in lookup:lookup[key]=len(vertices);vertices.append((thickness/2,y,z))
        return lookup[key]
    radii=[inner,(inner+outer)/2,outer]
    for low,high in zip(radii,radii[1:]):
        mid=(low+high)/2
        for j in range(sectors):
            a=(j+.5)*2*pi/sectors;half=pi/sectors
            polar=[(low,a-half),(mid,a-half),(high,a-half),(high,a),
                   (high,a+half),(mid,a+half),(low,a+half),(low,a)]
            boundary=[(r*cos(t),r*sin(t))for r,t in polar]
            centre=(mid*cos(a),mid*sin(a))
            outer_ids=[vertex(y,z)for y,z in boundary]
            holes=[]
            for y,z in boundary:
                direction=atan2(z-centre[1],y-centre[0])
                holes.append(vertex(centre[0]+hole_radius*cos(direction),centre[1]+hole_radius*sin(direction)))
            for k in range(8):top.append((outer_ids[k],outer_ids[(k+1)%8],holes[(k+1)%8],holes[k]))
    count=len(vertices)
    vertices += [(-x,y,z)for x,y,z in list(vertices)]
    faces=list(top)+[tuple(i+count for i in reversed(face))for face in top]
    edges=Counter(tuple(sorted((a,b)))for f in top for a,b in zip(f,f[1:]+f[:1]))
    for face in top:
        for a,b in zip(face,face[1:]+face[:1]):
            if edges[tuple(sorted((a,b)))]==1:faces.append((b,a,a+count,b+count))
    return vertices,faces


def gear_pairs(ratios=(3.30,2.22,1.64,1.28,1.04,.86)):
    # Exactly match the existing factory hardware ratios. Each mating pair shares
    # a module and105mm shaft spacing; unlike pairs may use different modules.
    result=[]
    for ratio in ratios:
        fraction=Fraction(str(ratio)).limit_denominator(1000)
        scale=max(1,ceil(18/min(fraction.numerator,fraction.denominator)))
        left,right=fraction.numerator*scale,fraction.denominator*scale
        result.append((left,right,.210/(left+right)))
    return result


def gearbox_layout():
    return {'shaft_axes':[(0,.44),(.105,.44)],'shaft_radius':.0105,'bore_radius':.012,
            'shaft_z_range':[-.08,.80],'input_front_z':.80,'counter_front_z':.69,'output_axis':[0,.44,-.08],
            'case_center':[.0525,.42,.26],'case_width':.29,'case_height':.22,
            'tunnel_center_x':.0525,'tunnel_width':.34}


def mating_helix(left_teeth,right_teeth,left_twist=.035):
    # Equal linear pitch, opposite hand. Equal angular twist is wrong for
    # unlike pitch diameters and causes end-plane tooth penetration.
    return left_twist,-left_twist*left_teeth/right_teeth


def involute_gear(teeth,module,thickness=.020,bore=.012,pressure_angle=20,helix=.035):
    """Closed helical involute tooth profile, axis +Z, with a shaft bore."""
    pressure=radians(pressure_angle)
    pitch=module*teeth/2;base=pitch*cos(pressure)
    root=pitch-1.25*module;tip=pitch+module
    base_half=pi/(2*teeth)+tan(pressure)-pressure
    def inv(radius):
        angle=acos(min(1,base/radius))
        return tan(angle)-angle
    outline=[]
    for tooth in range(teeth):
        centre=tooth*2*pi/teeth
        flank_start=max(root,base)
        root_flank_half=base_half-inv(flank_start)
        root_half=root_flank_half+min(.12/teeth,(pi/teeth-root_flank_half)*.5)
        outline.append((root,centre-root_half))
        for j in range(5):
            r=flank_start+(tip-flank_start)*j/4
            outline.append((r,centre-(base_half-inv(r))))
        for j in range(4,-1,-1):
            r=flank_start+(tip-flank_start)*j/4
            outline.append((r,centre+(base_half-inv(r))))
        outline.append((root,centre+root_half))
    n=len(outline);vertices=[]
    for z,twist in [(-thickness/2,-helix/2),(thickness/2,helix/2)]:
        for radii in (False,True):
            for r,angle in outline:
                radius=bore if radii else r
                vertices.append((radius*cos(angle+twist),radius*sin(angle+twist),z))
    faces=[]
    for i in range(n):
        j=(i+1)%n
        faces.extend([(j,i,i+n,j+n),(i+2*n,j+2*n,j+3*n,i+3*n),
                      (i,j,j+2*n,i+2*n),(j+n,i+n,i+3*n,j+3*n)])
    return vertices,faces
