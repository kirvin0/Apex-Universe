"""High Alpine watershed around the playable basin.

Store the far elevation and normal field, including concavity in the fourth
component. Inexpensive enough for Compatibility even at a 12 km far plane.
"""
import numpy as np
from scipy import ndimage as ndi
from landform import emit, smooth


def crest(x,z,a,b,c,d):
    # Strike, draw and flank erosion vary along each ridge. Use a smooth
    # union of asymmetric ridges, keeping distinct cols between the peaks.
    mass=np.zeros_like(x)
    ridges=[ # easting, northing, height, widths, bearing
        (-6810,-2380,1510,3640,2440,-1.16),(-5590,-5150,964,2110,3660,.85),
        (-3370,-5690,1540,1540,3560,.81),(-1930,-6230,2420,2560,3230,-.54),
        (-270,-6370,1300,1840,2880,.41),(1350,-6820,1520,1680,3150,-.86),
        (3120,-6420,1140,2790,2270,-.84),(6270,-3640,1440,3100,2230,1.1),
        (6960,-120,1290,3900,3300,.83),(5960,1910,710,2230,2300,-1.34),
        (2890,7310,1470,3520,2770,-.93),(-2120,6290,806,2710,2440,.3),
        (-4910,5880,1100,2710,1950,-.6),(-6110,4000,1480,2560,3150,-.31),
        (-6880,1230,1203,2820,3020,-1.13),(-4470,-2050,893,2040,2360,1.18)]
    for j,(u,v,peak,w,h,ang) in enumerate(ridges):
        i,k=np.cos(ang),np.sin(ang)
        delta=x-u+254.*a+99.*b+57.*c+27.*d
        dz=z-v-138.*a+201.*b+67.*c-39.*d
        across=(delta*i+dz*k)/w
        along=(-delta*k+dz*i)/h
        # The two sides of the crest have unequal runout distances.
        across*=1.+.219*np.sin(j*3.2)*np.sign(across)
        along*=1.+.316*np.cos(j*2.7)*np.sign(along)
        spine=.41*np.abs(across)+.13*np.abs(along)+.69*np.hypot(across,along)
        vein=peak*np.clip(1.-spine,0.,1.)**1.25
        seam=np.maximum(0.,148.-np.abs(mass-vein))
        mass=np.maximum(mass,vein)+seam*seam/592.
    return mass


def tie_in(h,x,z,noise):
    # Continue the one-metre survey past its edge rather than drawing a
    # perfectly straight belt. Blend the adjacent valley flanks over several
    # scales, allowing them to rise on the same captured rocky spur.
    from construction import altitude
    dist=np.maximum(np.abs(z),np.abs(x))
    extent=np.s_[626:1422,626:1422]
    reach=(dist[extent]-2045.).clip(0.,None)
    xyz=np.dstack([x[extent],z[extent]])
    drift=smooth(2.,217.,reach)
    bend=noise[extent][:,:,None]*np.minimum(176.,.51*reach[:,:,None])
    outside=np.maximum(np.abs(xyz)-2045.,0.)
    xyz-=np.sign(xyz)*outside*(1.55-.53*drift[:,:,None])
    xyz[:,:,0]+=bend[:,:,0]*smooth(2045.,1775.,abs(xyz[:,:,0]))
    xyz[:,:,1]-=bend[:,:,0]*smooth(2045.,1775.,abs(xyz[:,:,1]))
    a=altitude(xyz)
    def mix(b,c,r):return b+r*(c-b)
    value=mix(a,ndi.gaussian_filter(a,2.4),smooth(5.,157.,reach))
    value=mix(value,ndi.gaussian_filter(value,9.),smooth(159.,880.,reach))
    flank=h[extent]-ndi.gaussian_filter(h[extent],8.)
    face=value+.61*flank*smooth(4.,62.,reach)
    crease=noise[extent].clip(-1.,1.)
    # This irregular join is outside the physical world and permits a
    # stony ridge, forest floor or open gully to cross it in either direction.
    h[extent]=mix(face,h[extent],smooth(19.,718.+327.*crease,reach))


def incision(h, uplift):
    """Catchment area in units of one DEM cell. D8 runoff is accumulated by
    following its binary powers, so the bake has no terrain-dependent loop."""
    size=len(h)
    z,x=np.mgrid[:size,:size].astype('i4')
    ids=z*size+x
    out=ids.copy()
    fall=np.zeros_like(h)
    for dz,dx in [(0,1),(1,0),(0,-1),(-1,0),(1,1),(1,-1),(-1,1),(-1,-1)]:
        other=np.roll(h,(-dz,-dx),axis=(0,1))
        slope=(h-other)*(1. if dz*dx==0 else .707107)
        steep=slope>fall
        out[steep]=(ids[steep]+dz*size+dx)
        np.maximum(fall,slope,out=fall)
    out[[0,-1],:]=-1
    out[:,[0,-1]]=-1
    out[fall==0.]=-1
    jumps=np.append(out.ravel(),np.int32(-1))
    flow=np.ones_like(jumps,'f')
    for _ in range(10):
        incoming=np.bincount(jumps+1,flow,minlength=len(jumps)+1)[1:]
        flow+=incoming
        jumps=jumps[jumps]
        if jumps.max()<0:break
    flow=np.log(flow[:-1].reshape(h.shape))
    water=ndi.gaussian_filter(flow,.71)
    zones=(.38+.62*smooth(.0,.83,ndi.gaussian_filter(fall,2.)*.1))*uplift
    cuts=water*1.52+ndi.gaussian_filter(flow**1.54,1.3)*2.87+flow*.47
    return h-zones*cuts,water


def uplift(h,x,z,noise):
    """Fold and fault the skyline at the scale of a rock rib.
    Keep valley systems intact. Broad glacial valleys, tilted strata
    and hanging shoulders meet at cols instead of soft round caps.
    """
    mountain=smooth(443.,1290.,h)
    active=mountain*(.36+.64*smooth(0.,2.,noise(1917.)+1.))
    along=.616*x-.787*z+74.*noise(967.)+32.*noise(277.)+9.*noise(70.)
    cross=.787*x+.616*z+36.*noise(528.)+12.*noise(139.)
    fold=.83*noise(702.)+.49*noise(354.)+.33*noise(172.)+.26*noise(91.)+.05*noise(36.)
    saw=np.zeros_like(h)
    for k,(space,width,throw,slope) in enumerate([(516.,.31,102.,.57),(255.,.22,57.,-.17),(141.,.18,33.,.47),(83.,.17,17.,-.31)]):
        # Discrete scarps and long bedding planes. Dampen narrow features
        # on the leeside. Offset the faults by the regional strike.
        shear=along+cross*slope+h*(.12-.07*k)+6.283185*space*fold*.109
        a=shear/space+.13*noise(space*.66)
        saw+=(.5-np.abs(a-np.floor(a)-width)*
              np.where((a-np.floor(a))<width,1./width,1./(1.-width)))*throw*smooth(-.62,.29,noise(space*3.1))
    h=h+active*saw+fold*mountain*(33.+23.*smooth(1490.,2168.,h))
    # Narrow aretes separate adjacent basins. Increase prominence only
    # where several directions descend from the current crest.
    near=h-ndi.gaussian_filter(h,6.)
    wide=ndi.maximum_filter(h,15)-h
    back=ndi.gaussian_filter(h,16.)
    h+=active*(np.clip(near*.64,-27.,64.)+np.clip(h-back,-94.,102.)*.43-54.*smooth(2.,132.,wide))
    return h

def range_maps(seed=190819):
    rng=np.random.default_rng(seed)
    size=2048
    v,u=np.mgrid[:size,:size].astype('f')
    z,x=(v-size//2)*10.,(u-size//2)*10.
    def noise(s,wu=u,wv=v):
        k=10./s
        a=rng.standard_normal((int(size*k)+34,)*2,dtype='f')
        return ndi.map_coordinates(a,[wv*k+17.,wu*k+17.],order=3,prefilter=False,mode='mirror')
    # Displace the catchment boundary, then cut couloirs into the range.
    dist=np.maximum(np.abs(z),np.abs(x))
    rad=np.hypot(x,z*.93)
    low=noise(3000.)
    high=noise(1300.)
    vec=u+noise(713.)*22.+noise(264.)*6.+noise(72.)*1.6
    vep=v+noise(1030.)*27.+noise(381.)*12.+noise(148.)*3.
    a,b,c,d,e,f,g=(noise(m,vec,vep) for m in (1711,812,380,174,90,41,20))
    # Use large independent bodies for the skyline and eroded drainage at
    # the ten-metre scale. There is no radial repetition along the horizon.
    ridge=1.-np.abs(a+.445*b+.20*c+.123*d+.067*e+.038*f+.022*g)
    snowfield=crest(x,z,a,b,c,d)
    north=smooth(870.,-3790.,z)*smooth(2300.,-1430.,x)
    fore=smooth(1830.,4790.,rad-390.*low+100.*b)
    flank=smooth(0.,657.,snowfield+114.*a+61.*b)
    bowl=smooth(.16,.71,z/np.maximum(rad,10.))*smooth(.07,.82,x/np.maximum(rad,10.))
    minor=np.abs(b+.57*c+.23*d+.119*e+.075*f+.029*g)
    foot=(.48*ridge+.36*low+.17*high+.293*b+.14*c)*(.53+.47*fore)
    h=101.+174.*north+143.*fore+191.*foot-122.*bowl
    h+=snowfield*(1.-.39*bowl)+.21*flank*snowfield*a
    # Glacial cirques, narrow scree chutes and branching shoulders.
    drainage=.73*np.abs(.90*b+.56*c+.296*d+.11*e+.065*f+.038*g)
    shingle=np.abs(.89*c+.54*d+.48*e+.184*f+.082*g)
    toe=smooth(58.,705.,h)
    h+=toe*(146.*a+142.*b-162.*minor-138.*drainage-92.*shingle+142.*c+61.*d+29.*e+15.*f+7.*g+147.)
    h+=.65*toe*(91.*ridge-74.*np.abs(a+.738*b+.472*c+.148*d))
    h+=.36*(32.*c+29.*d+18.*e+7.*f+5.*g)
    h=np.maximum(h,26.+np.abs(19.*c+13.*d+11.*e+5.*f+4.*g))
    # Recessed cirques, saddles and a nearer transverse spur. Preserve
    # a hierarchy of sizes; high frequency ridges belong on the buttresses
    # rather than on every surface, especially the valley floors.
    h=ndi.gaussian_filter(h,2.1)*.39+h*.61
    def cirque(cx,cz,rx,rz):
        return smooth(1.,.04,((x-cx+65*c)/rx)**2+((z-cz-76*d)/rz)**2)
    h-=400.*cirque(-3540,-3920,1140,1610)+317.*cirque(-320,-4970,1150,1170)
    h-=218.*cirque(-6140,-1230,860,1470)+154.*cirque(3250,4100,1300,2070)
    h+=254.*cirque(-2450,-3540,810,1170)+320.*cirque(-850,-3750,1190,810)
    h+=174.*cirque(580,-3210,1640,890)
    h=np.maximum(h,26.+np.abs(19.*c+13.*d+11.*e+5.*g))
    h=uplift(h,x,z,noise)
    h=ndi.gaussian_filter(h,.43)
    # Cut the ravines first. Later talus softens the valley floors without
    # rounding the exposed ridgeline at the snow line.
    intensity=.34+.66*toe
    h,rain=incision(h,intensity*1.28)
    h,river=incision(h,intensity*.70)
    # Thermal creep on scree below the exposed cliffs. Exchange directly
    # between neighbours so the material removed is also deposited.
    repose=6.9+smooth(520.,1570.,h)*9.1
    for _ in range(5):
        for axis in (0,1):
            slope=np.diff(h,axis=axis)
            flow=np.sign(slope)*np.maximum(abs(slope)-np.take(repose,range(size-1),axis=axis),0.)*.174
            lo,hi=(slice(None,-1),slice(1,None)) if not axis else ((slice(None),slice(None,-1)),(slice(None),slice(1,None)))
            h[lo]+=flow
            h[hi]-=flow
    h=np.maximum(h,11.+np.abs(5.*c+3.*e+1.7*f))
    highpass=h-ndi.gaussian_filter(h,3.8)
    fine=ndi.gaussian_filter(h,.59)
    slope=np.hypot(*np.gradient(ndi.gaussian_filter(fine,2.7),10.))
    h+=smooth(1.13,.53,slope)*smooth(0.,-21.,highpass)*(fine-h)*.68
    h+=smooth(.076,.48,slope)*(.355*highpass+.16*(h-fine))
    h+=smooth(230.,1520.,h)*(6.*g-4.1*np.abs(f+g*.34))
    # Compress the whole massif. A hard altitude cap flattens the north crown.
    high=np.maximum(0.,h-640.)
    h=h-high*.196
    if np.max(h)>=2618.:
        high=np.maximum(0.,h-1550.)
        h=h-high*(1.-1040./np.max(high))
    tie_in(h,x,z,b+.33*c+.158*d)
    # Self-shadow and ambient obscurance at ten-metre resolution.
    shade=np.zeros_like(h)
    loc_y,loc_x=np.mgrid[:size,:size]
    for distance in np.geomspace(18.,2600.,29):
        y=np.minimum(size-1,loc_y+round(.0682*distance))
        x=np.minimum(size-1,loc_x+round(.0731*distance))
        shade=np.maximum(shade,(h[y,x]-h)/distance)
    shade=ndi.gaussian_filter(smooth(.293,.42,shade),.95)
    z,x=np.gradient(ndi.gaussian_filter(h,.61),10.)
    inv_len=1./np.sqrt(1.+x*x+z*z)
    valley=smooth(-4.,31.,ndi.gaussian_filter(h,6.)-h)
    # Quantised height in two bytes (4 cm below 2.62 km); the remaining
    # channels modulate the stone/snow boundary and sky visibility.
    # Fine world-space slope, AO and incoming low light are stable even
    # where a distant clipmap triangle spans many survey pixels.
    light=(-.691*x-.645*z+.328)*inv_len
    drainage=np.clip(.153*rain+.17*river,0.,1.)
    crack=np.clip(ndi.gaussian_filter(h,1.87)-h,-16.,27.)
    face=np.clip(128.-crack*3.1-32.*valley-28.*drainage,0.,255.)
    lum=1.-shade*.84
    micro=np.stack([127.5-127.5*x*inv_len,127.5-127.5*z*inv_len,face,255.*lum],axis=-1)
    micro[dist<1990.]=[128.,128.,128.,255.]
    emit("arete",np.clip(np.rint(micro),0,255).astype('u1'))
    tone=np.clip(119+40*b+25*c+21*d+22*e+14*g-25*valley-27*shade,0,254)
    # Wind-scoured ridges retain a thinner blanket than the lee gullies.
    lee=(.82*x+.57*z)*inv_len
    snow=smooth(1290.,1760.,h+76.*a+55.*c+29.*d+22.*g+240.*drainage-96.*light+146.*lee)
    snow*=smooth(.55,.834,inv_len)*(.81+.19*valley)
    e=np.rint(np.clip(h*25.,0.,65535.)).astype('u2')
    data=np.stack([e%256,e//256,tone,255.*snow],axis=-1).astype('u1')
    data[dist<1990.]=0
    emit('massif',data)


if __name__=='__main__':
    range_maps()
